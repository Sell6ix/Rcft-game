extends Node
## Проверка фраз и смайликов: --emote-test (нужен экран: xvfb), код выхода 1 при ошибке.
## Части: --emote-test=rules,keyboard,gamepad,modes
## --emote-test=shots — снимки в /tmp/emotes; --emote-test=net — сетевой прогон: каждая копия
## говорит по очереди (запускать вместе с --test-host / --test-join).

var game: Node
var fails := 0
var checks := 0


func ok(name: String, cond: bool, note: String = "") -> void:
	checks += 1
	fails += 0 if cond else 1
	print("[emote-test] %s %s %s" % ["OK  " if cond else "FAIL", name, note])


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func until(f: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000)
	while Time.get_ticks_msec() < end:
		if f.call():
			return true
		await get_tree().process_frame
	return f.call()


func key(k: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	for i in 3:
		await get_tree().process_frame


func mouse(p: Vector2) -> void:
	get_viewport().warp_mouse(p)
	var ev := InputEventMouseMotion.new()
	ev.position = get_viewport().get_screen_transform() * p
	ev.global_position = ev.position
	ev.relative = Vector2(5, 5)
	Input.parse_input_event(ev)
	for i in 3:
		await get_tree().process_frame


func click(b: int) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = b
		ev.pressed = down
		ev.position = get_viewport().get_screen_transform() * get_viewport().get_mouse_position()
		ev.global_position = ev.position
		Input.parse_input_event(ev)
		for i in 3:
			await get_tree().process_frame


func pad(b: int) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func stick(v: Vector2) -> void:
	for a in [[JOY_AXIS_RIGHT_X, v.x], [JOY_AXIS_RIGHT_Y, v.y]]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = a[0]
		ev.axis_value = a[1]
		Input.parse_input_event(ev)
	for i in 3:
		await get_tree().process_frame


func start(mi: int) -> bool:
	game._show_menu("")
	await wait(0.2)
	game.debug_god = true
	game.call(game.MENU_MODES[mi][4])
	var t: Node = game.arena.trek
	return await until(func():
		if t.on and not game.arena.my_offers.is_empty():
			game.arena.choose(0)
		if t.on and t.stage == "map" and t.votes.is_empty():   # «Поход» ждёт, пока игрок выберет путь: едем в бой
			var c: int = t.options()[0]
			t.rows[t.row + 1][c]["k"] = "fight"
			t.vote(c)
		return game.phase == game.Phase.FIGHT, 60.0)


func said() -> String:
	return str(em().bubbles.get(1, {}).get("key", ""))


func clean() -> void:
	em()._sent.clear()
	em()._heard.clear()
	em().bubbles.clear()
	em().feed.clear()


func em() -> Node:
	return game.emotes


func run(what: String) -> void:
	await wait(0.6)
	if what == "net":
		await net()
		return
	if what == "shots":
		await shots()
	else:
		for part in ["rules", "keyboard", "gamepad", "modes"]:
			if what == "" or what.split(",").has(part):
				await call(part)
		print("[emote-test] проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


## Список фраз цел, у всех есть рисунок в обоих стилях и перевод; клавиша не спорит с занятой.
func rules() -> void:
	var all: Array = []
	for p in em().PAGES:
		all.append_array(p)
	ok("в колесе все фразы по разу", all.size() == em().PHRASES.size() and all.all(func(k): return em().PHRASES.has(k) and all.count(k) == 1))
	var bad: Array = []
	for k in all:
		for st in ["cartoon", "pixel"]:
			if not Art.manifest[st].has("emote_" + k) or not ResourceLoader.exists("res://art/sprites/%s/emote_%s.png" % [st, k]):
				bad.append(st + "/" + k)
		if not em().REPLIES.has(k) or em().REPLIES[k].any(func(r): return not em().PHRASES.has(r)):
			bad.append("ответ " + k)
	ok("рисунки и ответы на месте", bad.is_empty(), str(bad))
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/en.json"))
	ok("перевод фраз", em().PHRASES.values().all(func(t): return t == "" or en.has(t)))
	Profile.binds = {"ping": KEY_T}
	game.ControlsScript.apply_binds()
	ok("клавиша T уже занята игроком — берём другую", game.ControlsScript.primary("emote") == KEY_Y and game.ControlsScript.primary("ping") == KEY_T)
	Profile.binds = {}
	game.ControlsScript.apply_binds()
	ok("обычная клавиша — T", game.ControlsScript.primary("emote") == KEY_T)


func keyboard() -> void:
	await key(KEY_T, true)
	ok("в меню колесо не открывается", not em().open)
	await key(KEY_T, false)
	await start(3)
	var me: Node2D = game.tanks[1]
	await mouse(Vector2(640, 360))
	await key(KEY_T, true)
	await wait(0.3)
	ok("держать T — колесо", em().open and not em()._sticky)
	await mouse(Vector2(640, 270))
	await key(KEY_T, false)
	ok("вверх и отпустить — «Ха-ха!»", said() == "laugh" and not em().open, said())
	clean()
	await mouse(Vector2(640, 360))
	await key(KEY_T, true)
	await wait(0.3)
	await key(KEY_T, false)
	ok("отпустить в центре — передумал", said() == "" and not em().open)
	# короткое нажатие: выбор кликом, танк при этом не стреляет
	await key(KEY_T, true)
	await key(KEY_T, false)
	ok("короткое T — колесо осталось", em().open and em()._sticky)
	await click(MOUSE_BUTTON_WHEEL_DOWN)
	ok("колёсико — смайлики", em().page == 1)
	var ammo: int = me.ammo
	me.reload_left = 0.0
	await mouse(Vector2(740, 360))
	await click(MOUSE_BUTTON_LEFT)
	ok("клик вправо — курица", said() == "chicken" and not em().open, said())
	ok("клик по колесу не стреляет", me.ammo == ammo and not em().eats_fire(), "%d → %d" % [ammo, me.ammo])
	await click(MOUSE_BUTTON_LEFT)
	ok("следующий клик стреляет", me.ammo < ammo, "%d → %d" % [ammo, me.ammo])
	em().page = 0
	# колесо у края экрана целиком на экране
	await mouse(Vector2(5, 5))
	await key(KEY_T, true)
	await wait(0.3)
	ok("у края колесо отодвинулось", em()._center.x >= 250.0 and em()._center.y >= 175.0)
	ok("пока мышь не двигали, ничего не выбрано", em()._hot == -1)
	await key(KEY_ESCAPE, true)
	await key(KEY_ESCAPE, false)
	ok("Esc закрывает колесо, а не ставит паузу", not em().open and not game.pause_open)
	await key(KEY_T, false)
	# частота
	clean()
	ok("первая фраза проходит", em().say("nice"))
	ok("вторая сразу — нет", not em().say("nice"))
	clean()
	for i in 4:
		em()._sent.append(Time.get_ticks_msec() - 5000 + i)
	ok("пятая за 10 секунд — нет", not em().say("nice") and em().wait_left() > 3000)
	clean()
	var bot: int = game.players.filter(func(i): return game.is_bot(i))[0]
	var shown := 0
	for i in 12:
		em().bubbles.clear()
		em().rpc_say(bot, "laugh")
		shown += em().bubbles.size()
	ok("поток фраз от одного обрезается", shown == em().HEAR, str(shown))
	# заглушить
	clean()
	em().rpc_say(bot, "nope")
	em().rpc_say(777, "laugh")
	ok("чужой id и неизвестная фраза не проходят", em().bubbles.is_empty())
	em().set_muted(em().BOTS, true)
	em().rpc_say(bot, "laugh")
	ok("заглушённых ботов не слышно", em().bubbles.is_empty())
	em().set_muted(em().BOTS, false)
	Profile.emotes_on = false
	em().rpc_say(bot, "laugh")
	em().rpc_say(1, "laugh")
	ok("«не показывать» прячет чужих, но не своё", em().bubbles.keys() == [1])
	Profile.emotes_on = true
	# пауза и выбор карточки
	game._set_pause(true)
	await key(KEY_T, true)
	ok("на паузе колеса нет", not em().open)
	await key(KEY_T, false)
	game._set_pause(false)
	clean()
	game.rpc_show_pick({bot: ["twin", "armor", "nano"], 1: ["twin", "armor", "nano"]})
	await wait(0.3)
	await mouse(Vector2(640, 360))
	await key(KEY_T, true)
	await wait(0.3)
	await mouse(Vector2(640, 450))
	await key(KEY_T, false)
	ok("при выборе карточек фраза уходит, карточка не берётся", said() == "again" and game.card_screen_open(), said())
	ok("на экране карточек она в строке сбоку", em()._tank_on_screen(1) == null and em().feed.size() >= 1)   # бот мог успеть ответить
	# бот отвечает, но не на всё
	await start(3)
	em()._rng.seed = 5
	var replies := 0
	for i in 40:
		em()._bot_next = 0
		em()._bot_due = {}
		em()._bot_reply("laugh")
		replies += 0 if em()._bot_due.is_empty() else 1
	ok("бот отвечает примерно на треть фраз", replies > 5 and replies < 25, "%d из 40" % replies)
	em()._bot_due = {}
	em()._bot_next = 0
	em()._bot_plan(bot, "clown", 8000)
	ok("ответ бота слышен", await until(func(): return em().bubbles.has(bot), 3.0) and em()._bot_next > Time.get_ticks_msec() + 5000)
	game._show_menu("")
	await wait(0.1)
	ok("в меню всё убрано", em().bubbles.is_empty() and em().feed.is_empty() and not em().open)


func gamepad() -> void:
	await start(3)
	clean()
	var me: Node2D = game.tanks[1]
	await stick(Vector2(1, 0))
	await wait(0.1)
	await stick(Vector2.ZERO)
	if is_instance_valid(game.hint_panel):
		game.hint_panel.queue_free()
		await get_tree().process_frame
	await pad(JOY_BUTTON_B)
	ok("геймпад: B — колесо", em().open and em()._by_pad)
	var aim: float = me.turret_angle
	await stick(Vector2(0, -1))
	ok("геймпад: башня стоит, пока выбирают", absf(angle_difference(me.turret_angle, aim)) < 0.01)
	await stick(Vector2.ZERO)
	ok("геймпад: отпустили стик — «Ха-ха!»", said() == "laugh" and not em().open, said())
	clean()
	await pad(JOY_BUTTON_B)
	await pad(JOY_BUTTON_B)
	ok("геймпад: B ещё раз — закрыть", not em().open and said() == "")
	await pad(JOY_BUTTON_B)
	var ammo: int = me.ammo
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok("геймпад: RB — смайлики, а не огонь", em().page == 1 and me.ammo == ammo)
	await stick(Vector2(1, 0))
	await pad(JOY_BUTTON_A)
	ok("геймпад: A говорит сразу", said() == "chicken", said())
	await stick(Vector2.ZERO)
	em().page = 0
	clean()
	game.rpc_show_pick({1: ["twin", "armor", "nano"]})
	await wait(1.4)
	await pad(JOY_BUTTON_X)
	ok("геймпад: X на экране карточек", em().open)
	await stick(Vector2(0, 1))
	await stick(Vector2.ZERO)
	ok("геймпад: фраза с экрана карточек", said() == "again" and game.card_screen_open(), said())
	await mouse(Vector2(300, 300))


## Во всех режимах: облачко или строка появляется, живой и погибший говорят одинаково.
func modes() -> void:
	for mi in game.MENU_MODES.size():
		var nm: String = game.MENU_MODES[mi][0]
		if not await start(mi):
			ok(nm, false, "бой не начался")
			continue
		clean()
		var a: bool = em().say("laugh")
		await wait(0.2)
		var seen: bool = em()._tank_on_screen(1) != null
		clean()
		game.debug_god = false
		game.tanks[1].dead = true
		var b: bool = em().say("cry")
		await wait(0.2)
		ok(nm, a and b and seen and said() == "cry", "живой %s, погибший %s, облачко видно %s" % [a, b, seen])
	game._show_menu("")


func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/emotes/%s_%s.png" % [Art.style, name])


func shots() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/emotes")
	for mi in [0, 1, 6, 7, 8, 9, 10]:
		await start(mi)
		await wait(1.0)
		clean()
		var n := 0
		for id in game.recap.ids:
			em().rpc_say(id, ["laugh", "chicken", "revenge", "oops", "clown", "nice"][n % 6])
			n += 1
		await wait(0.4)
		await snap("mode%d" % mi)
	# погибший у верхнего края и вид с геймпада
	await start(0)
	game.debug_god = false
	game.tanks[1].position = Vector2(640, 60)
	game.tanks[1].dead = true
	clean()
	em().say("cry")
	await pad(JOY_BUTTON_B)
	if not em().open:
		await pad(JOY_BUTTON_B)        # первое B закрыло подсказку режима
	await stick(Vector2(1, 1))
	await wait(0.2)
	await snap("pad")
	em().close()
	await stick(Vector2.ZERO)
	await start(0)
	for p in 2:
		await mouse(Vector2(700, 330))
		em().page = p
		await key(KEY_T, true)
		await wait(0.3)
		await mouse(Vector2(790, 330))
		await wait(0.1)
		await snap("wheel%d" % p)
		await key(KEY_T, false)
		await wait(1.1)
	em().page = 0
	clean()
	var bots: Array = game.players.filter(func(i): return game.is_bot(i))
	game.rpc_show_pick({1: ["twin", "armor", "nano"]})
	em().rpc_say(bots[0], "gotcha")
	em().rpc_say(bots[1], "clown")
	await wait(0.5)
	await snap("pick")
	game._show_menu("")
	game.names = {1: "Ivan", 5: "Лёха", 6: "Dimon"}
	game.profiles = {5: {"color": "3dd6ff", "rt": 1040}, 6: {"color": "a3ff6b", "rt": 980}, 1: {"color": "ff8a3d", "rt": 1012}}
	game._show_lobby(true)
	await wait(0.3)
	em().rpc_say(1, "again")
	em().bubbles.clear()
	for f in [["again", 1], ["revenge", 5], ["chicken", 6]]:
		em().feed = em().feed.filter(func(x): return x["id"] != f[1])
		em().feed.append({"id": f[1], "key": f[0], "t": 0.0})
	await wait(0.4)
	await snap("lobby")
	game.open_settings("Фразы")
	await wait(0.3)
	await snap("settings")


## Сеть: в лобби и в бою каждый говорит свою фразу; что услышали остальные, видно в журнале «[emote]».
func net() -> void:
	var me := func() -> int: return multiplayer.get_unique_id()
	await until(func(): return game.phase == game.Phase.WAITING and game.names.size() >= 2 and game.names.has(me.call()), 20.0)
	em().say("laugh")
	await until(func(): return game.phase == game.Phase.FIGHT, 40.0)
	await wait(1.0)
	em().say("nice")
	await wait(1.5)
	if not multiplayer.is_server():
		# подделка: сказать от имени хоста и залить фразами
		em().rpc_say.rpc(1, "skull")
		for i in 20:
			em().rpc_say.rpc(me.call(), "fire")
	await wait(3.0)
	print("[emote-test] конец")
	get_tree().quit()
