extends Node
## Отладка: `--pick-test` — что происходит между раундами: кто уничтожил, чужой выбор карточек,
## ленточки на карточках и защита после оглушения в «Гонках». `--pick-test=shots` — ещё и снимки в /tmp/pick.
## `godot --headless --fixed-fps 60 -- --pick-test`

var game: Node
var fails := 0
var shots := false


func ok(what: String, cond: bool, note: Variant = "") -> void:
	print("[pick] %s %s %s" % ["OK  " if cond else "FAIL", what, note])
	if not cond:
		fails += 1


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func until(f: Callable, sec: float) -> bool:
	var left := sec
	while left > 0.0:
		if f.call():
			return true
		left -= get_process_delta_time()
		await get_tree().process_frame
	return false


func shot(file: String) -> void:
	if not shots:
		return
	await wait(0.2)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("/tmp/pick")
	get_viewport().get_texture().get_image().save_png("/tmp/pick/%s.png" % file)


## Раунды с ботами, которые не стреляют и не выбирают карточки сами.
func start(bots: int) -> void:
	game.bot_setting = bots
	game._start_bot_ffa()
	for id in game.tanks:
		game.tanks[id].use_ai = false
	await until(func(): return game.phase == game.Phase.FIGHT, 6.0)
	for id in game.tanks:
		game.tanks[id].use_ai = false
	await wait(0.3)


func run() -> void:
	Profile.persist = false
	Profile.rules["fights"]["duel"] = 1   # карточка после первого же боя
	Profile.hints_on = false   # открытая подсказка держит отсчёт
	game.autopilot = false
	await wait(1.0)
	var me := multiplayer.get_unique_id()
	var a: int = game.BOT_ID
	var b: int = game.BOT_ID + 1

	# --- ленточки ---
	ok("шаг к синергии", Cards.synergy_step("boom", ["frost"]) == ["syn_blizzard", "frost"])
	ok("нет пары — нет ленточки", Cards.synergy_step("boom", ["mag"]).is_empty())
	ok("синергия уже взята", Cards.synergy_step("boom", ["frost", "boom", "syn_blizzard"]).is_empty())

	# --- последняя гибель раунда: видно, кто уничтожил, и без задержки выбор ---
	await start(1)
	await shot("start")
	game.host_damage(me, 9999.0, a)
	await wait(0.3)
	ok("видно, кто уничтожил", game.death_label.text.contains(game._spec_name(a)), game.death_label.text)
	await shot("killer")
	var t := 0.0
	while not game.card_screen_open() and t < 10.0:
		t += get_process_delta_time()
		await get_tree().process_frame
	ok("выбор не позже 1,6 с после гибели", t + 0.3 < 1.6, "%.2f с" % (t + 0.3))
	await wait(0.1)
	ok("на экране карточек надписи о гибели нет", game.death_label.text == "")
	await wait(1.2)
	var opts: Array = game._cs_opts.duplicate()
	game._card_screen_choose(0)
	ok("карточка взята", game.cards_taken.get(me, []) == [opts[0]])
	ok("следующий раунд", await until(func(): return game.phase == game.Phase.COUNTDOWN, 3.0))
	await wait(0.6)
	await shot("arrow")

	# --- гибель в середине раунда: бой идёт дальше, надпись на месте, в новом раунде её нет ---
	await start(2)
	game.host_damage(me, 9999.0, a)
	await wait(1.0)
	ok("бой идёт, видно, кто уничтожил", game.phase == game.Phase.FIGHT and game.death_label.text.contains(game._spec_name(a)), game.death_label.text)
	game.host_damage(b, 9999.0, a)
	await until(func(): return game.card_screen_open(), 3.0)
	game._card_screen_choose(0)
	await until(func(): return game.phase == game.Phase.COUNTDOWN, 4.0)
	await wait(0.1)
	ok("в новом раунде надписи нет", game.death_label.text == "" and game.killer_id == 0)

	# --- победитель видит чужой выбор ---
	await start(2)
	game.host_damage(a, 9999.0, me)
	game.host_damage(b, 9999.0, me)
	await until(func(): return game.phase == game.Phase.PICK, 3.0)
	await get_tree().process_frame
	var boxes: Array = game._others_boxes()
	ok("видно карточки обоих соперников", game.pick_panel.visible and boxes.size() == 2 and boxes[0].get_child(1).get_child_count() == 5)
	ok("чужие карточки не нажать", not game.card_screen_open())
	await shot("others")
	await until(func(): return game.pending_picks.is_empty(), 3.0)
	var marked := 0
	for bx in game._others_boxes():
		for c in bx.get_child(1).get_children():
			if c.selected and game.cards_taken[bx.get_meta("picker")].has(c.card_id):
				marked += 1
	ok("взятые карточки отмечены", marked == 2, marked)
	ok("взятое не пропадает сразу", game.pick_panel.visible)
	await shot("taken")
	ok("следующий раунд после чужого выбора", await until(func(): return game.phase == game.Phase.COUNTDOWN and not game.pick_panel.visible, 3.0))

	# --- выбирают трое ---
	await start(3)
	for i in 3:
		game.host_damage(game.BOT_ID + i, 9999.0, me)
	await until(func(): return game.phase == game.Phase.PICK, 3.0)
	await get_tree().process_frame
	ok("трое: названия столбиками", game._others_boxes().size() == 3 and game._others_boxes()[0].get_child(1).get_child_count() == 5)
	await until(func(): return game.pending_picks.is_empty(), 3.0)
	ok("трое: видно, что делает взятая карточка", game._others_boxes().all(func(x): return x.get_child(2).text != ""))
	await shot("three")
	await until(func(): return game.phase == game.Phase.COUNTDOWN, 3.0)

	# --- я выбрал, другой ещё думает ---
	game.cards_taken[me] = ["frost"]
	game.takeover = {}
	game.phase = game.Phase.PICK
	game.rpc_show_pick({me: ["boom", "ab_dash", "mag"], a: ["twin", "rail", "syn_rail"]})
	await wait(1.2)
	var rb: Array = game.pick_row.get_children().map(func(x): return x.ribbon)
	ok("ленточки: синергия, замена способности, пусто", rb[0].contains(tr("★ Вьюга")) and rb[1].contains(tr("Щит")) and rb[2] == "", rb)
	await shot("ribbons")
	game._card_screen_choose(2)
	ok("после своего выбора видно чужой", game.pick_panel.visible and game.pick_row.get_child_count() == 1 and game.pick_row.get_child(0).get_meta("picker") == a)
	game._host_apply_pick(a, 1)
	await until(func(): return game.phase == game.Phase.COUNTDOWN, 3.0)

	# --- пять вариантов с редкой ---
	game.rpc_show_pick({me: ["rr_aegis", "boom", "ab_dash", "mag", "rail"]})
	await wait(1.2)
	await shot("five")
	game._host_apply_pick(me, 0)
	ok("редкая карточка применилась", int(game.stats[me]["shield"]) == 1)
	await until(func(): return game.phase == game.Phase.COUNTDOWN, 3.0)

	# --- зона в раунде ---
	await start(1)
	var z: Node2D = game.zone
	ok("зона включена, но ещё не началась", z.on and not z.active() and is_equal_approx(z.start_at, 60.0))
	game.tanks[me].position = Vector2(60, 60)
	game.tanks[a].position = z.center
	z.clock = 59.9
	await wait(0.5)
	ok("зона началась, углы ещё целы", z.active() and is_equal_approx(game.tanks[me].hp, 100.0))
	z.clock = 78.0
	await wait(1.2)
	ok("снаружи зоны танк теряет здоровье, внутри — нет", game.tanks[me].hp < 95.0 and is_equal_approx(game.tanks[a].hp, 100.0), game.tanks[me].hp)
	await shot("zone")
	game.tanks[me].position = z.center + Vector2(40, 0)
	z.clock = 104.0
	ok("закрывшаяся зона заканчивает раунд", await until(func(): return game.round_over_sent, 9.0))
	Profile.rules["zone"]["duel"] = 0
	Profile.rules["picks"]["duel"] = 3
	await start(1)
	ok("хост может выключить зону и вернуть 3 карточки", not game.zone.on and game.pick_count() == 3)
	game._start_bot_football()
	await wait(0.3)
	ok("в футболе зоны нет", not game.zone.on and game.pick_count() == 5)

	# --- «Гонки»: два оглушения подряд ---
	game._start_bot_race()
	await until(func(): return game.phase == game.Phase.FIGHT, 6.0)
	var tk: Node2D = game.tanks[me]
	game.race._host_stun(me, 1.3, game.BOT_ID)
	ok("гонки: оглушён", tk.spin_left > 1.2)
	await wait(1.0)
	game.race._host_stun(me, 1.3, game.BOT_ID)
	ok("гонки: второе оглушение подряд не продлевает", tk.spin_left < 0.4, "%.2f" % tk.spin_left)
	await wait(2.0)
	game.race._host_stun(me, 1.3, game.BOT_ID)
	ok("гонки: потом снова можно", tk.spin_left > 1.2)

	print("[pick] ГОТОВО, ошибок: %d" % fails)
	get_tree().quit(1 if fails > 0 else 0)
