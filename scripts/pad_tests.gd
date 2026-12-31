extends Node
## Проверка геймпада (--pad-test или --pad-test=имя): экраны и режимы проходятся только
## событиями геймпада, мышь и клавиатура не используются. Код выхода 1, если что-то не сошлось.

var game: Node
var only := ""
var fails := 0
var checks := 0


func ok(name: String, cond: bool, note: String = "") -> void:
	checks += 1
	if not cond:
		fails += 1
	print("[pad] %s %s %s" % ["OK  " if cond else "FAIL", name, note])


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func btn(b: int, hold := 0.0) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame
		if down and hold > 0.0:
			await wait(hold)


func axis(a: int, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = a
	ev.axis_value = v
	Input.parse_input_event(ev)
	await get_tree().process_frame


func nav() -> Node:
	return game.pad_nav


## Дойти подсветкой до элемента крестовиной (поиск в ширину по тем же правилам, что у игрока).
func go(c: Control) -> bool:
	await get_tree().process_frame
	var path := _path(nav().focus, c)
	if path.is_empty() and nav().focus != c:
		return false
	for b in path:
		await btn(b)
	return nav().focus == c


func press(c: Control) -> bool:
	if not await go(c):
		return false
	await btn(JOY_BUTTON_A)
	return true


func _path(from: Control, to: Control) -> Array:
	var prev := {from: null}
	var queue := [from]
	while not queue.is_empty():
		var c: Control = queue.pop_front()
		if c == to:
			var out: Array = []
			while prev[c] != null:
				out.push_front(prev[c][1])
				c = prev[c][0]
			return out
		for b in nav().DIRS:
			var d: Vector2 = nav().DIRS[b]
			if c is Slider and d.x != 0.0:
				continue
			var n: Control = nav().neighbor(c, d)
			if n != null and not prev.has(n):
				prev[n] = [c, b]
				queue.append(n)
	return []


## Каждый элемент экрана достижим с начального, и отовсюду можно вернуться.
func screen(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if OS.get_cmdline_user_args().has("--touch-audit"):   # размеры для телефона, см. touch_audit.gd
		preload("res://scripts/touch_audit.gd").run(name, nav().root if nav().root != null else game.ui, get_viewport())
	var n := nav()
	if n.focus == null:
		ok(name, false, "нет подсветки, экран %s" % n.root)
		return
	var lost: Array = []
	for t in n._targets:
		if t != n.focus and (_path(n.focus, t).is_empty() or _path(t, n.focus).is_empty()):
			lost.append(_name(t))
	ok("экран «%s»" % name, lost.is_empty(), "элементов %d, старт %s %s" % [n._targets.size(), _name(n.focus), "НЕ ДОЙТИ: %s" % [lost] if not lost.is_empty() else ""])
	if OS.get_cmdline_user_args().has("--pad-shots"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/pad/%s.png" % name)


func _name(c: Control) -> String:
	var t: String = str(c.get("text")) if "text" in c else c.get_class()
	if "title" in c:
		t = c.title
	return t if t != "" else c.get_class()


func find_btn(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			return b
	return null


func run() -> void:
	Profile.hints_on = false   # подсказка режима держит отсчёт до 25 с
	await wait(0.6)
	var parts := ["words", "menus", "score", "duel", "arena", "coop", "trek", "poly", "siege", "race", "football", "hill", "cannon", "tour", "roulette", "tutorial"]
	for p in parts:
		if only == "" or only.split(",").has(p):
			await call("test_" + p)
	print("[pad] проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


## В подсказках для геймпада не осталось названий клавиш и мыши (оба языка).
func test_words() -> void:
	var rx := RegEx.create_from_string("ЛКМ|ПКМ|WASD|мыш|клавиш|[Пп]робел|Колёсик|Tab|Shift|Esc|звёздочку|LMB|RMB|[Cc]lick the star|[Mm]ouse|[Kk]ey|[Ww]heel|[Ss]pace\\b|\\bR\\b")
	var texts: Array = game.HINTS.values()
	for s in game.TutorialScript.STEPS:
		texts.append(s[1])
	for c in Cards.CARDS:
		texts.append(c["desc"])
	texts.append_array(["ПКМ / E — %s", "ЛКМ / E — %s", "[ПКМ] %s", "Очки прокачки: %d  (клавиши 1–8)", "Уровень %d! Очко прокачки (клавиши 1–8)", "Продолжить (Esc)",
		"Доступен новый класс танка — нажмите Tab", "Улучшение ждёт выбора — Tab", "Карточек ждёт: %d — выбор после гибели%s (или Tab)",
		"\nНаблюдение: %s · ЛКМ / Пробел — следующий",
		"Монеты: %d   ·   ЛКМ — поставить на своей базе (в кругу), ПКМ или R — повернуть стену, ещё раз на кнопку — отмена",
		"WASD — езда · мышь — прицел · ЛКМ/пробел — огонь · ПКМ/E — способность · R — перезарядка · Shift — ускорение (арена) · Tab — таблица", "Держите Tab — таблица: счёт и карточки всех игроков.",
		"Карточек ждёт выбора: %d — нажмите Tab коротко", "Нажмите на звёздочку на карточке режима, и он встанет сюда"])
	var was: String = TranslationServer.get_locale()
	game.ControlsScript.pad = true
	for loc in ["ru", "en"]:
		TranslationServer.set_locale(loc)
		var bad: Array = texts.map(func(t): return game.ControlsScript.kt(t)).filter(func(t): return rx.search(t) != null)
		ok("подсказки для геймпада (%s)" % loc, bad.is_empty(), str(bad))
	TranslationServer.set_locale(was)
	game.ControlsScript.pad = false


func test_menus() -> void:
	var m: Control = game.menu_panel
	await btn(JOY_BUTTON_DPAD_RIGHT)
	ok("геймпад распознан", game.ControlsScript.pad and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN)
	await screen("меню")
	var home: Dictionary = game.home.btns
	# режимы: карточка выбирает режим и возвращает на «В бой!», «Настроить матч» открывает его окно, B закрывает
	await press(home["mode"])
	ok("страница режимов", game.modes_panel.visible)
	await screen("режимы")
	await btn(JOY_BUTTON_B)
	ok("B закрывает режимы", not game.modes_panel.visible and nav().focus == home["mode"])
	for i in game.MENU_MODES.size():
		await choose(i)
		ok("режим %d выбран, подсветка на «В бой!»" % i, not game.modes_panel.visible and game.home_mode() == i and nav().focus == home["play"])
		await press(home["tune"])
		ok("окно режима %d" % i, game.setup_panel.visible and game.setup_mode == i)
		await screen("режим %d" % i)
		await btn(JOY_BUTTON_B)
		ok("B закрывает режим %d" % i, not game.setup_panel.visible and nav().focus == home["tune"])
	# любимые: Y на карточке, ряд сверху
	Profile.fav_modes = []
	game.refresh_mode_menus()
	await press(home["mode"])
	ok("подсказка про Y", game.menu_modes._hint.text == tr("Нажмите Y на карточке режима, и он встанет сюда"), game.menu_modes._hint.text)
	for i in [8, 10]:
		await go(game.menu_modes.cards[i])
		await btn(JOY_BUTTON_Y)
	ok("Y добавляет в любимые", Profile.fav_modes == [8, 10] and nav().focus == game.menu_modes.cards[10], str(Profile.fav_modes))
	await screen("меню с любимыми")
	await press(game.menu_modes.chips.get_child(1))
	ok("любимый выбран", not game.modes_panel.visible and game.home_mode() == 10)
	await press(home["mode"])
	await go(game.menu_modes.chips.get_child(0))
	await btn(JOY_BUTTON_Y)
	ok("Y на любимом убирает его", Profile.fav_modes == [10] and nav().focus != null)
	await btn(JOY_BUTTON_B)
	# после обрыва связи в меню есть кнопка возврата
	Profile.last_match = {"kind": "ip", "addr": "127.0.0.1", "lobby": 0, "t": Time.get_unix_time_from_system()}
	game._show_menu("")
	await wait(0.2)
	ok("«Вернуться в матч» достижима", game.rejoin_btn.visible and await go(game.rejoin_btn))
	await screen("меню с возвратом")
	game.rejoin.forget()
	game._show_menu("")
	await wait(0.2)
	# настройки
	await press(home["settings"])
	ok("настройки открыты", game.settings_panel != null and game.settings_panel.visible)
	for i in 4:
		await screen("настройки %d" % i)
		if i == 0:
			var sl: Slider = game.settings_panel._sliders["vol_music"]
			var v0 := sl.value
			await go(sl)
			await btn(JOY_BUTTON_DPAD_LEFT)
			ok("громкость меняется", sl.value < v0, "%.2f -> %.2f" % [v0, sl.value])
		if i == 2 and not game.ControlsScript.touch:   # на телефоне клавиш нет
			await press(game.settings_panel._bind_btns["fire"])
			ok("ждём клавишу", game.settings_panel._waiting == "fire")
			await btn(JOY_BUTTON_B)
			ok("B отменяет ожидание, окно открыто", game.settings_panel._waiting == "" and game.settings_panel.visible)
		await btn(JOY_BUTTON_RIGHT_SHOULDER)
	await btn(JOY_BUTTON_B)
	ok("B закрывает настройки", not game.settings_panel.visible)
	# гараж: ник, цвет
	await press(home["garage"])
	await screen("гараж")
	var nick: LineEdit = game.garage_panel.find_children("*", "LineEdit", true, false)[0]
	await press(nick)
	await screen("клавиатура")
	var kb: Control = nav()._keyboard
	for k in 20:
		await btn(JOY_BUTTON_X)
	for ch in ["т", "а", "н", "к"]:
		await press(find_btn(kb, ch))
	await btn(JOY_BUTTON_START)
	ok("ник введён", Profile.nickname == "танк" and not kb.visible, Profile.nickname)
	var before := Profile.color
	var sw: Control = game.garage_rows.get_child(0).get_child(1).get_child(3)
	await press(sw)
	await get_tree().process_frame
	await get_tree().process_frame
	ok("цвет сменился, подсветка осталась рядом", Profile.color != before and nav().focus == game.garage_rows.get_child(0).get_child(1).get_child(3))
	await btn(JOY_BUTTON_B)
	ok("B из гаража", m.visible and not game.garage_panel.visible)
	# магазин: примерить, купить, выйти
	Profile.tokens = 1000
	await press(home["shop"])
	await screen("магазин")
	await press(game.shop._tiles["skin/web"])
	await press(game.shop._buy)
	ok("куплено и надето с геймпада", Profile.owned.has("skin/web") and Profile.skin == "web" and Profile.tokens == 900)
	await btn(JOY_BUTTON_B)
	ok("B из магазина", m.visible and not game.shop.panel.visible)
	# задания, друзья, рынок, отчёт, IP, редактор
	await press(home["quests"])
	await screen("задания")
	await press(find_btn(game.progress.panel, "Рейтинг друзей"))
	await screen("рейтинг друзей")
	await btn(JOY_BUTTON_B)
	await btn(JOY_BUTTON_B)
	ok("B из заданий", not game.progress.panel.visible)
	game.market._offline_test = "res://maps/catalog.json"
	await more("Рынок карт")
	await wait(0.2)
	await screen("рынок карт")
	await btn(JOY_BUTTON_B)
	ok("B из рынка", not game.market.visible)
	await more("Сообщить о баге")
	await wait(0.4)
	await screen("отчёт о баге")
	await btn(JOY_BUTTON_B)
	ok("B из отчёта", not game.bugreport.visible)
	await press(home["friends"])
	await screen("с друзьями")
	await press(find_btn(m, "Игра по IP"))
	await screen("игра по IP")
	await press(game.ip_edit)
	for ch in ["1", "0", ".", "0"]:
		await press(find_btn(nav()._keyboard, ch))
	await press(find_btn(nav()._keyboard, "Готово"))
	ok("IP введён", game.ip_edit.text == "10.0", game.ip_edit.text)
	await press(find_btn(game.ip_panel, "Создать игру (я хост)"))
	await wait(0.4)
	ok("лобби открыто", game.lobby_panel.visible)
	await screen("лобби")
	await press(game.lobby_modes.cards[3])
	ok("режим в лобби", game.lobby_mode == 3)
	await screen("лобби дуэль")
	await press(game.lobby_modes.roulette_btn)
	ok("рулетка в лобби", game.tour._setup.visible and game.tour._setup_roul)
	await btn(JOY_BUTTON_B)
	# правила лобби: победы, здоровье, выключенные карточки
	var rb: Dictionary = game.lobby_opts["rules"]["btns"]
	var w0: int = game.rules.limit_for("duel", "wins")
	await press(rb["wins"])
	ok("победы меняются", game.rules.limit_for("duel", "wins") != w0)
	await press(rb["hp"])
	await press(rb["cards"])
	await screen("какие карточки")
	var chips: Dictionary = game.rules._section_ui["effect"]["chips"]
	await press(chips["poison"])
	ok("карточка выключена", Profile.rules["off"].has("poison") and game.rules._info.text.contains("Яд"), game.rules._info.text)
	await btn(JOY_BUTTON_B)
	ok("B закрывает карточки", not game.rules._win.visible and game.lobby_panel.visible)
	await screen("лобби с правилами")
	await btn(JOY_BUTTON_B)
	ok("B в лобби только переводит на «Выйти»", game.lobby_panel.visible and _name(nav().focus) == "Выйти из лобби")
	await btn(JOY_BUTTON_A)
	await wait(0.2)
	ok("вышли из лобби", m.visible)
	await more("Редактор")
	await screen("редактор")
	await btn(JOY_BUTTON_B)
	ok("B из редактора", m.visible and not game.editor.visible)
	game._offer_tutorial()
	await screen("предложение обучения")
	await press(find_btn(nav().root, "В меню"))
	ok("предложение закрыто", nav().root == m or nav().root == null)
	# выбор дизайна
	var look: String = Profile.gfx_style
	game.open_design()
	await screen("выбор дизайна")
	await press(game.design_pick._cards["comic"])
	ok("дизайн сменился", Profile.gfx_style == "comic" and game.design_pick.visible)
	await screen("выбор дизайна, комикс")
	await btn(JOY_BUTTON_B)
	ok("B закрывает выбор дизайна", not game.design_pick.visible)
	await screen("меню, комикс")
	game.set_gfx_style("table")
	await screen("меню, настольная")
	game.set_gfx_style(look)
	game.updater.visible = true
	await screen("обновление")
	await btn(JOY_BUTTON_B)
	ok("B откладывает обновление", not game.updater.visible)
	# движение мыши возвращает обычный курсор
	var mm := InputEventMouseMotion.new()
	mm.position = Vector2(300, 300)
	mm.relative = Vector2(20, 0)
	Input.parse_input_event(mm)
	await get_tree().process_frame
	await get_tree().process_frame
	ok("мышь возвращает курсор", not game.ControlsScript.pad and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)


## Главный экран → режимы → карточка.
func choose(i: int) -> void:
	await press(game.home.btns["mode"])
	await press(game.menu_modes.cards[i])


## Кнопка из окна «Ещё».
func more(text: String) -> void:
	await press(game.home.btns["more"])
	await press(find_btn(game.more_panel, text))


## Меню → карточка режима → «В бой!».
func start(i: int) -> void:
	await btn(JOY_BUTTON_DPAD_RIGHT)
	await choose(i)
	ok("старт режима %d: A сразу на «В бой!»" % i, nav().focus == game.home.btns["play"])
	await btn(JOY_BUTTON_A)
	await wait(0.3)


func me() -> Node2D:
	return game.tanks.get(multiplayer.get_unique_id())


func until(cond: Callable, limit: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > limit * 1000.0:
			return false
		await get_tree().process_frame
	return true


func fight(limit := 12.0) -> bool:
	return await until(func(): return game.phase == game.Phase.FIGHT and me() != null and not me().dead, limit)


## Езда, прицел, огонь, способность, перезарядка, пауза.
func drive(name: String, shoots := true) -> void:
	game.debug_god = true
	ok(name + ": бой начался", await fight())
	await wait(0.2)
	ok(name + ": ввод не занят интерфейсом", not nav().blocks_tank(), str(nav().root))
	var p0: Vector2 = me().position
	var r0: float = me().rotation
	await axis(JOY_AXIS_LEFT_Y, -1.0)
	await axis(JOY_AXIS_LEFT_X, 0.8)
	await wait(0.6)
	await axis(JOY_AXIS_LEFT_X, 0.0)
	await axis(JOY_AXIS_LEFT_Y, 0.0)
	ok(name + ": едет и поворачивает", me().position.distance_to(p0) > 20.0 and absf(angle_difference(me().rotation, r0)) > 0.2, "%.0f px" % me().position.distance_to(p0))
	await axis(JOY_AXIS_RIGHT_X, 0.0)
	await axis(JOY_AXIS_RIGHT_Y, -1.0)
	await wait(0.3)
	ok(name + ": прицел стиком", absf(angle_difference(me().turret_angle, -PI / 2)) < 0.15, "%.2f" % me().turret_angle)
	await axis(JOY_AXIS_RIGHT_Y, 0.0)
	if shoots:
		var a0: int = me().ammo
		await axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		await wait(0.4)
		await axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		ok(name + ": огонь RT", me().ammo < a0 or me().reload_left > 0.0)
		await btn(JOY_BUTTON_X, 0.1)
		ok(name + ": перезарядка X", me().reload_left > 0.0 or me().ammo == int(me().st["ammo"]))
		if me().ability_cd <= 0.0:
			await axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
			await wait(0.15)
			await axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
			ok(name + ": способность LT", me().ability_cd > 0.0)
	await btn(JOY_BUTTON_START)
	ok(name + ": Start — пауза", game.pause_open)
	await screen(name + " пауза")
	await press(find_btn(game.pause_panel, "Настройки"))
	ok(name + ": настройки над паузой", nav().root == game.settings_panel)
	await btn(JOY_BUTTON_START)
	ok(name + ": Start не снимает паузу под настройками", game.pause_open and game.settings_panel.visible)
	await btn(JOY_BUTTON_B)
	await btn(JOY_BUTTON_B)
	ok(name + ": B закрывает всё", not game.pause_open)


func quit_to_menu(name: String) -> void:
	if not game.pause_open:
		await btn(JOY_BUTTON_START)
	await press(find_btn(game.pause_panel, "Выйти в меню"))
	await wait(0.3)
	if game.phase != game.Phase.MENU:
		print("[pad] застряли: пауза=%s фаза=%d экран=%s подсветка=%s" % [game.pause_open, game.phase, nav().root, nav().focus])
	ok(name + ": выход в меню", game.phase == game.Phase.MENU and game.menu_panel.visible)
	game.debug_god = false


## Взять карточку на открывшемся экране.
func take_card(name: String) -> void:
	ok(name + ": экран карточек", await until(func(): return game.card_screen_open() and game._cs_ready, 15.0))
	if not game.card_screen_open():
		return
	var n0: int = game.cards_taken.get(multiplayer.get_unique_id(), []).size()
	await screen(name + " карточки")
	await btn(JOY_BUTTON_DPAD_RIGHT)
	ok(name + ": крестовина выделяет", game._cs_sel >= 0)
	await btn(JOY_BUTTON_START)
	ok(name + ": пауза над карточками", nav().root == game.pause_panel)
	await btn(JOY_BUTTON_B)
	if not game.card_screen_open():
		return
	await btn(JOY_BUTTON_DPAD_LEFT)
	var gen: int = game._cs_gen
	await btn(JOY_BUTTON_A)
	await wait(0.4)
	ok(name + ": A берёт", game.cards_taken.get(multiplayer.get_unique_id(), []).size() > n0 or not game.card_screen_open() or game._cs_gen != gen)


func test_duel() -> void:
	Profile.rules["fights"]["duel"] = 1   # карточка после первого же боя
	await start(3)
	await wait(0.3)
	await drive("дуэль")
	game.debug_god = false
	game.host_damage(multiplayer.get_unique_id(), 9999.0, game.BOT_ID)
	await wait(0.3)
	await take_card("дуэль")
	# конец матча
	ok("дуэль: второй раунд", await fight(15.0))
	game.wins[int(game.teams.get(1, 1))] = 99
	game.rpc_match_over(1)
	await wait(1.5)
	ok("дуэль: конец матча", game.over_panel.visible)
	await screen("конец матча")
	await press(find_btn(game.over_panel, "Итоги матча"))
	await screen("итоги матча")
	await btn(JOY_BUTTON_B)
	ok("дуэль: B из итогов", not game.recap_panel.visible)
	await press(game.continue_btn)
	ok("дуэль: «Продолжить»", await fight(15.0) and int(game.wins[int(game.teams.get(1, 1))]) == 99)
	await btn(JOY_BUTTON_START)
	await screen("пауза с «Закончить матч»")
	await press(game.pause_finish_btn)
	await wait(1.5)
	ok("дуэль: закончена из паузы", game.over_panel.visible and not game.pause_open)
	await btn(JOY_BUTTON_B)
	await press(game.rematch_btn)
	ok("дуэль: реванш", await fight(15.0))
	await quit_to_menu("дуэль")


## Таблица на Tab / Y: удержание показывает, отпускание прячет; накопленные карточки — коротким нажатием.
func test_score() -> void:
	var sb: Control = game.scoreboard
	await start(0)
	await key(KEY_TAB, true)
	ok("таблица: Tab открывает", sb.visible)
	await screen_shot("таблица")
	await key(KEY_TAB, false)
	ok("таблица: отпустили — закрылась", not sb.visible)
	await btn(JOY_BUTTON_Y, 0.4)
	ok("таблица: Y отпустили — закрылась", not sb.visible)
	# в выборе карточки между раундами — поверх, выбор не сбивается
	game.rpc_show_pick({1: ["twin", "ab_dash", "ab_mine"]})
	await wait(1.3)
	await key(KEY_TAB, true)
	ok("таблица: видна поверх выбора карточки", sb.visible and sb.get_index() > game.pick_panel.get_index() and game.card_screen_open())
	# пауза прячет таблицу, и она не возвращается сама
	game._set_pause(true)
	await wait(0.1)
	ok("таблица: пауза прячет", not sb.visible)
	game._set_pause(false)
	await wait(0.1)
	ok("таблица: после паузы не вернулась", not sb.visible)
	await key(KEY_TAB, false)
	await quit_to_menu("таблица")
	await key(KEY_TAB, true)
	ok("таблица: в меню не открывается", not sb.visible)
	await key(KEY_TAB, false)
	await start(1)
	await drive("таблица, арена")
	await key(KEY_TAB, true)
	ok("арена: без карточек таблица сразу", sb.visible)
	await key(KEY_TAB, false)
	ok("арена: нечего выбирать — нажатие ничего не запомнило", not game.arena_tab_open)
	game.arena.my_offers.append(["twin", "ab_dash", "ab_mine"])
	await key(KEY_TAB, true)
	ok("арена: с карточками таблица ждёт удержания", not sb.visible)
	await wait(0.4)
	ok("арена: удержание — таблица, не карточки", sb.visible and not game.card_screen_open())
	await key(KEY_TAB, false)
	await wait(0.1)
	ok("арена: после удержания карточки не открылись", not sb.visible and not game.card_screen_open())
	await tap(KEY_TAB)
	ok("арена: короткий Tab открывает карточки", game.card_screen_open() and not sb.visible)
	await tap(KEY_TAB)
	ok("арена: короткий Tab закрывает карточки", not game.card_screen_open())
	game.arena.my_offers.clear()
	await quit_to_menu("таблица, арена")


## Короткое нажатие: оба события в соседних кадрах, чтобы медленный кадр не превратил его в удержание.
func tap(k: int) -> void:
	key(k, true)
	await get_tree().process_frame
	await key(k, false)
	await wait(0.1)


func key(k: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	for i in 3:
		await get_tree().process_frame


func test_arena() -> void:
	await start(1)
	await drive("арена")
	var id := multiplayer.get_unique_id()
	game.arena.my_offers.append(["twin", "ab_dash", "ab_mine"])
	await btn(JOY_BUTTON_Y)
	await take_card("арена Y")
	game.arena.my_offers.append(["cls_ram", "cls_sniper", "cls_mortar", "cls_hive", "cls_buckshot", "cls_phantom"])
	game.arena_tab_open = false
	await btn(JOY_BUTTON_Y)
	await until(func(): return game._cs_ready and game.card_screen_open(), 5.0)
	await screen("выбор класса")
	await btn(JOY_BUTTON_Y)
	await wait(0.1)
	ok("арена: Y закрывает карточки", not game.card_screen_open())
	game.arena.my_offers.clear()
	# между раундами
	game.arena.my_perm_offer = []
	game.show_round_over(id, 1)
	await wait(0.2)
	await screen("итоги раунда")
	await press(find_btn(game.round_panel, "Выйти в меню"))
	await wait(0.3)
	ok("арена: из итогов раунда в меню", game.menu_panel.visible and game.phase == game.Phase.MENU)
	game.debug_god = false


func test_coop() -> void:
	await start(2)
	await drive("оборона")
	await btn(JOY_BUTTON_RIGHT_STICK)
	ok("оборона: метка R3", game.pings.marks.size() > 0)
	await quit_to_menu("оборона")


func test_trek() -> void:
	var t: Node = game.arena.trek
	await start(11)
	await until(func(): return not game.arena.my_offers.is_empty(), 5.0)
	await wait(0.8)
	await btn(JOY_BUTTON_A)
	await wait(0.2)
	if t.stage == "pick":   # первое нажатие выбирает карточку, второе берёт
		await btn(JOY_BUTTON_A)
	ok("поход: танк взят", await until(func(): return t.stage == "map", 5.0))
	await wait(0.3)
	await screen("карта похода")
	var last: Button = t.view._nodes["0/%d" % t.options()[-1]]
	ok("поход: до остановки дошли", await go(last))
	ok("поход: подсветка рассказывает про остановку", t.view._sel == t.options()[-1])
	t.rows[0][t.options()[-1]]["k"] = "shop"
	t.parts[multiplayer.get_unique_id()] = 30
	await btn(JOY_BUTTON_A)
	ok("поход: поехали в магазин", await until(func(): return t.stage == "shop", 3.0))
	await wait(0.3)
	await screen("магазин похода")
	var n: int = t.parts[multiplayer.get_unique_id()]
	await btn(JOY_BUTTON_A)
	ok("поход: куплено", t.parts[multiplayer.get_unique_id()] < n)
	await wait(0.2)
	ok("поход: «Готово»", await press(t.view._go) and await until(func(): return t.stage == "map", 3.0))
	t.vote(t.options()[0])
	await until(func(): return t.stage != "map", 3.0)
	await quit_to_menu("поход")


func test_poly() -> void:
	await start(5)
	await drive("полигон")
	var id := multiplayer.get_unique_id()
	game.arena.poly.host_add_xp(id, 200) if game.arena.poly.has_method("host_add_xp") else null
	if game.arena.poly.points_left(id) <= 0:
		game.arena.level[id] = 6
	var lv0: Array = game.arena.poly.stat_lv[id].duplicate()
	game.refresh_arena_hud()
	await btn(JOY_BUTTON_DPAD_DOWN)
	await btn(JOY_BUTTON_DPAD_DOWN)
	await screen_shot("полигон прокачка")
	await btn(JOY_BUTTON_DPAD_RIGHT)
	await wait(0.2)
	ok("полигон: очко вложено", int(game.arena.poly.stat_lv[id][2]) == int(lv0[2]) + 1, str(game.arena.poly.stat_lv[id]))
	await quit_to_menu("полигон")


func screen_shot(name: String) -> void:
	if OS.get_cmdline_user_args().has("--pad-shots"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/pad/%s.png" % name)


func test_siege() -> void:
	await start(6)
	var sg: Node = game.arena.siege
	var id := multiplayer.get_unique_id()
	ok("штурм: стройка", await until(func(): return game.siege_panel.visible, 8.0))
	await wait(0.3)
	await screen("штурм стройка")
	var n0: int = sg.structs.size()
	await press(game.siege_btns["wall"])
	ok("штурм: выбрана стена", sg.tool == "wall")
	var c0: Vector2 = sg.pad_cursor
	await axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait(0.3)
	await axis(JOY_AXIS_LEFT_Y, 0.0)
	ok("штурм: стик двигает курсор", sg.pad_cursor.distance_to(c0) > 40.0 and sg.pad_cursor.distance_to(sg.BASES[sg.team_of(id)]) <= sg.BASE_R + 1.0)
	var on_screen: Vector2 = get_viewport().get_canvas_transform() * sg.pad_cursor
	ok("штурм: курсор на экране", get_viewport().get_visible_rect().has_point(on_screen), str(on_screen))
	await btn(JOY_BUTTON_X)
	ok("штурм: X поворачивает", sg.tool_vertical)
	# боты тоже строят: сдвигаемся, пока место не освободится
	for k in 12:
		if sg.can_place(sg.team_of(id), "wall", sg.snap("wall", sg.pad_cursor, sg.tool_vertical), sg.tool_vertical) == "":
			break
		await axis(JOY_AXIS_LEFT_X, 1.0 if k < 4 else -1.0)
		await wait(0.12)
		await axis(JOY_AXIS_LEFT_X, 0.0)
	await screen_shot("штурм установка")
	await btn(JOY_BUTTON_A)
	await wait(0.3)
	ok("штурм: стена стоит", sg.structs.size() > n0, "%d -> %d" % [n0, sg.structs.size()])
	await btn(JOY_BUTTON_B)
	if sg.tool != "":  # первое B закрыло подсказку режима
		await btn(JOY_BUTTON_B)
	ok("штурм: B отменяет постройку", sg.tool == "")
	await press(game.siege_btns["upgrade"])
	await take_card("штурм улучшение")
	await wait(0.5)
	# поставить подряд, пока не кончатся монеты: «Готов» случайно не нажимается
	await press(game.siege_btns["wall"])
	for k in 14:
		await axis(JOY_AXIS_LEFT_X, 1.0 if k % 2 == 0 else -1.0)
		await wait(0.1)
		await axis(JOY_AXIS_LEFT_X, 0.0)
		await btn(JOY_BUTTON_A)
	ok("штурм: «Готов» не нажалась сама", not sg.ready_ids.has(id))
	if sg.tool != "":
		await btn(JOY_BUTTON_B)
	await wait(0.6)
	# та же стройка мышью: клик ставит стену туда, куда показывает курсор
	sg.coins[id] = 50
	game.refresh_siege_panel()
	var spot := Vector2.INF
	for a in 24:
		var p: Vector2 = sg.BASES[sg.team_of(id)] + Vector2(150 + 20 * (a % 6), 0).rotated(TAU * a / 24.0)
		var sp: Vector2 = get_viewport().get_canvas_transform() * p
		if sp.x > 100 and sp.y > 280 and sp.y < 640 and sg.can_place(sg.team_of(id), "wall", sg.snap("wall", p, false), false) == "":
			spot = p
	if spot != Vector2.INF:
		sg.tool_vertical = false
		sg.tool = "wall"
		var n1: int = sg.structs.size()
		await game._click_at(get_viewport().get_screen_transform() * (get_viewport().get_canvas_transform() * spot))
		await wait(0.3)
		ok("штурм: мышью стена тоже ставится", sg.structs.size() == n1 + 1 and not game.ControlsScript.pad, "%d -> %d" % [n1, sg.structs.size()])
		sg.tool = ""
		await btn(JOY_BUTTON_DPAD_LEFT)
	else:
		print("[pad] штурм: нет места для проверки мышью")
	await press(game.siege_btns["ready"])
	await wait(0.4)
	ok("штурм: готов", sg.ready_ids.has(id) or not sg.building)
	await until(func(): return game.phase == game.Phase.FIGHT, 40.0)
	await drive("штурм")
	# привезённый флаг — в таблице, и счёт переживает начало следующего раунда
	var mid := multiplayer.get_unique_id()
	game.recap.kills[mid] = 5
	sg._host_capture(sg.team_of(mid), mid)
	ok("штурм: флаг в таблице", game.scoreboard.value(mid, "obj") == "1")
	ok("штурм: второй раунд", await until(func(): return sg.round_no == 2 and game.phase == game.Phase.COUNTDOWN, 10.0))
	ok("штурм: таблица за весь матч", game.scoreboard.value(mid, "obj") == "1" and int(game.recap.kills.get(mid, 0)) >= 5)
	await quit_to_menu("штурм")


func test_race() -> void:
	await start(7)
	await drive("гонки", false)
	var id := multiplayer.get_unique_id()
	game.stats[id]["item_slots"] = 1
	for pair in [[JOY_AXIS_TRIGGER_RIGHT, "RT"], [JOY_AXIS_TRIGGER_LEFT, "LT"]]:
		game.race.rpc_held(id, ["shield", "storm"])
		await wait(0.1)
		await screen_shot("гонки предметы " + pair[1])
		await axis(pair[0], 1.0)
		await wait(0.2)
		await axis(pair[0], 0.0)
		ok("гонки: предмет %s" % pair[1], game.race.held[id] == ["storm"], str(game.race.held[id]))
	await rematch("гонки", func(): return game.race.on)
	await quit_to_menu("гонки")


## Режим со счётом: свои правила лобби действуют, реванш запускает тот же режим.
func score_match(i: int, name: String, group: String, m: Node2D) -> void:
	Profile.rules["wins"][group] = 2
	Profile.rules["hp"][group] = 200
	await start(i)
	if group == "cannon":
		await until(func(): return m.on and m.stage == "aim", 15.0)    # езда и огонь у неё свои, проверены отдельно
	else:
		await drive(name)
	ok(name + ": правила лобби", game.wins_to_win() == 2 and is_equal_approx(me().st["max_hp"], 200.0), "%d, %s" % [game.wins_to_win(), me().st["max_hp"]])
	ok(name + ": счёт в шапке", game.score_label.text.contains(tr("(до %d голов)") % 2) or game.score_label.text.contains(tr("(до %d)") % 2) or game.cards_right.text.contains(tr("Раунды (до %d):") % 2), game.score_label.text)
	await screen_shot(name)
	var foe: int = game.players.filter(func(id): return game.teams[id] != game.teams[1])[0]
	game._host_finish_round(int(game.teams[foe]))
	await take_card(name)
	ok(name + ": второй раунд", await fight(15.0) and m.on)
	game._host_finish_round(int(game.teams[foe]))
	ok(name + ": матч до двух побед", await until(func(): return game.over_panel.visible, 8.0))
	await rematch(name, func(): return m.on)
	await quit_to_menu(name)
	ok(name + ": режим выключен в меню", not m.on)


func test_football() -> void:
	await score_match(8, "футбол", "football", game.football)


func test_hill() -> void:
	await score_match(9, "царь горы", "hill", game.hill)


## Турнир: окно настройки, старт, таблица после матча, досрочный конец и «Ещё 3 матча» — всё с геймпада.
## «Канонада»: прицел, сила, езда, снаряды и выстрел только с геймпада, потом матч как в других режимах.
func test_cannon() -> void:
	var m: Node2D = game.cannon
	await start(10)
	ok("канонада: мой ход", await until(func(): return m.my_turn(), 40.0))
	var d: Dictionary = m.aim[1]
	await axis(JOY_AXIS_RIGHT_X, 0.0)
	await axis(JOY_AXIS_RIGHT_Y, -1.0)
	await wait(0.8)
	await axis(JOY_AXIS_RIGHT_Y, 0.0)
	ok("канонада: правый стик — угол", absf(d["a"] + PI / 2.0) < 0.15, "%.2f" % d["a"])
	var p: float = d["p"]
	await axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait(0.6)
	await axis(JOY_AXIS_LEFT_Y, 0.0)
	ok("канонада: левый стик вверх — сила", d["p"] > p + 1.0, "%.1f → %.1f" % [p, d["p"]])
	var x: float = m.my_tank().position.x
	var dir := 1.0 if x < 800.0 else -1.0
	await axis(JOY_AXIS_LEFT_X, dir)
	await wait(0.6)
	await axis(JOY_AXIS_LEFT_X, 0.0)
	ok("канонада: левый стик вбок — езда", absf(m.my_tank().position.x - x) > 4.0, "%.0f → %.0f" % [x, m.my_tank().position.x])
	await btn(JOY_BUTTON_RIGHT_SHOULDER)
	ok("канонада: RB — снаряд", d["k"] == m.ammo[1].keys()[1], d["k"])
	await btn(JOY_BUTTON_LEFT_SHOULDER)
	ok("канонада: LB — снаряд", d["k"] == "ball", d["k"])
	await screen_shot("канонада прицел")
	await axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	ok("канонада: RT — огонь", await until(func(): return m.stage == "fly", 2.0))
	await axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await quit_to_menu("канонада")
	await score_match(10, "канонада", "cannon", m)


func test_tour() -> void:
	var tour: Node = game.tour
	Profile.tour = tour.clean_cfg({"modes": [0, 8], "count": 3, "shuffle": false})
	for g in ["duel", "football"]:
		Profile.rules["wins"][g] = 0   # правила хоста «без конца» турниру не мешают
	await btn(JOY_BUTTON_DPAD_RIGHT)
	await choose(game.ModeMenuScript.TOUR)
	ok("турнир: окно", tour._setup.visible)
	await screen("турнир настройка")
	await press(tour._cards[9])
	ok("турнир: режим добавлен", tour.cfg()["modes"] == [0, 8, 9], str(tour.cfg()["modes"]))
	await press(tour._cards[9])
	await press(tour._tiles["count"])
	ok("турнир: число матчей", tour.cfg()["count"] == 5)
	await press(find_btn(tour._setup, "Начать турнир"))
	await wait(0.3)
	ok("турнир: заставка", tour._panel.visible and tour.plan == [0, 8, 0, 8, 0], str(tour.plan))
	await screen("турнир начало")
	await press(tour._btns["pause"])
	await wait(0.2)
	ok("турнир: пауза", tour.paused)
	await press(tour._btns["next"])
	ok("турнир: первый матч", await fight(15.0) and game.is_ffa() and game.wins_to_win() == tour.LIMITS[tour.FFA][0 if tour.cfg()["short"] else 1]["wins"] and not tour._panel.visible, str(game.wins_to_win()))
	game.wins[0] = 3
	game.rpc_match_over(0)
	await wait(0.5)
	ok("турнир: таблица вместо конца матча", tour._panel.visible and not game.over_panel.visible and not game.recap_panel.visible and tour.points[1] == 6, str(tour.points))
	await screen("турнир таблица")
	await press(tour._btns["recap"])
	ok("турнир: итоги матча", game.recap_panel.visible)
	await btn(JOY_BUTTON_B)
	ok("турнир: назад к таблице", tour._panel.visible and not game.recap_panel.visible)
	await key(KEY_TAB, true)
	ok("турнир: Tab не закрывает таблицу очков", not game.scoreboard.visible and tour.showing())
	await key(KEY_TAB, false)
	await btn(JOY_BUTTON_DPAD_RIGHT)
	await press(tour._btns["next"])
	ok("турнир: второй матч — футбол", await fight(15.0) and game.football.on and game.cards_taken[1].is_empty())
	var sb: Control = game.scoreboard
	await key(KEY_TAB, true)
	ok("турнир: очки в таблице матча", sb.visible and sb.value(1, "tour") == "6" and sb.goal_text().begins_with("Турнир: матч 2 из 5"), sb.goal_text())
	await screen_shot("турнир таб")
	await key(KEY_TAB, false)
	await btn(JOY_BUTTON_START)
	ok("турнир: из паузы матч не закончить", game.pause_open and not game.pause_finish_btn.visible)
	await btn(JOY_BUTTON_B)
	game.rpc_match_over(1)
	await wait(0.5)
	await btn(JOY_BUTTON_DPAD_RIGHT)   # после клавиши подсветка возвращается с первым нажатием на геймпаде
	await press(tour._btns["finish"])
	await wait(0.3)
	ok("турнир: закончен раньше", tour.finished() and tour.plan.size() == 2)
	await screen("турнир финал")
	game.debug_god = true   # иначе стоящий танк успевают уничтожить
	await press(tour._btns["more"])
	ok("турнир: продолжен с тем же счётом", await fight(15.0) and tour.plan.size() == 5 and tour.idx == 2 and tour.points[1] >= 6)
	await quit_to_menu("турнир")
	ok("турнир: выключен в меню", not tour.on and game.rules.forced_limits.is_empty())


func test_roulette() -> void:
	var tour: Node = game.tour
	var t: Dictionary = tour._btns
	Profile.fav_modes = [8, 9]
	Profile.roulette = tour.clean_cfg({}, true)
	game.refresh_mode_menus()
	await btn(JOY_BUTTON_DPAD_RIGHT)
	await press(game.home.btns["mode"])
	await press(game.menu_modes.roulette_btn)
	ok("рулетка: окно", tour._setup.visible and tour._tiles["count"].text == "без конца")
	await screen("рулетка настройка")
	await press(tour._setup_favs)
	ok("рулетка: только любимые", Profile.roulette["modes"] == [8, 9])
	await press(tour._setup_go)
	await wait(0.5)
	ok("рулетка: крутится", tour.state == "spin" and tour._spin.visible and tour.plan.size() == 1 and not t["spin_next"].visible)
	await screen_shot("рулетка крутится")
	ok("рулетка: встала", await until(func(): return tour._reel.landed(), 8.0) and t["spin_next"].visible)
	await wait(0.4)
	var won: Control = tour._reel._cards[tour._reel.STOP]
	ok("рулетка: карточка под указателем", won.title == game.MENU_MODES[tour.plan[0]][0] and absf(won.get_global_rect().get_center().x - tour._spin.size.x / 2.0) < 2.0, str(won.get_global_rect()))
	await screen("рулетка выпало")
	await press(t["spin_pause"])
	ok("рулетка: пауза", tour.paused and tour.state == "spin")
	await press(t["spin_next"])
	var first: int = tour.plan[0]
	ok("рулетка: выпавший режим", await fight(15.0) and (game.football.on if first == 8 else game.hill.on) and not tour.showing())
	await key(KEY_TAB, true)
	ok("рулетка: таблица матча", game.scoreboard.goal_text().begins_with("Рулетка: матч 1 · "), game.scoreboard.goal_text())
	await key(KEY_TAB, false)
	game.rpc_match_over(int(game.teams[1]))
	await wait(0.5)
	await btn(JOY_BUTTON_DPAD_RIGHT)
	ok("рулетка: таблица очков", tour._panel.visible and tour.idx == 1 and not game.over_panel.visible)
	await screen("рулетка таблица")
	await press(t["next"])
	ok("рулетка: второй раз другой режим", tour.state == "spin" and tour.plan.size() == 2 and tour.plan[1] == 17 - first and not tour._panel.visible)
	ok("рулетка: второй матч сам", await fight(30.0) and tour.state == "play")
	game.rpc_match_over(int(game.teams[1]))
	await wait(0.5)
	await press(t["finish"])
	await wait(0.3)
	ok("рулетка: закончена", tour.finished() and tour.idx == 2)
	await screen("рулетка финал")
	await press(t["more"])
	ok("рулетка: крутим дальше", tour.state == "spin" and tour.idx == 2 and tour.count == 0)
	await until(func(): return tour._reel.landed(), 8.0)
	await press(t["spin_menu"])
	await wait(0.3)
	ok("рулетка: выход в меню", game.menu_panel.visible and not tour.on and not tour._spin.visible and game.rules.forced_limits.is_empty())


## Итоги матча → «Реванш» → снова тот же режим.
func rematch(name: String, same: Callable) -> void:
	if not game.over_panel.visible:
		game.rpc_match_over(int(game.teams[1]))
	await wait(1.0)
	if game.recap_panel != null and game.recap_panel.visible:
		await screen(name + " разбор")
		await btn(JOY_BUTTON_B)
	await screen_shot(name + " итог")
	ok(name + ": реванш нажат", await press(game.rematch_btn))
	ok(name + ": реванш того же режима", await fight(15.0) and same.call() and game.round_num == 1, "раунд %d" % game.round_num)


func test_tutorial() -> void:
	await btn(JOY_BUTTON_DPAD_RIGHT)
	await more("Обучение")
	ok("обучение: бой", await fight())
	await screen_shot("обучение")
	ok("обучение: текст про стики", game.tutorial.text_lbl.text.contains("стик"), game.tutorial.text_lbl.text)
	await axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait(1.6)
	await axis(JOY_AXIS_LEFT_Y, 1.0)
	await wait(1.6)
	await axis(JOY_AXIS_LEFT_Y, 0.0)
	await wait(0.6)
	ok("обучение: шаг езды пройден", game.tutorial.step >= 1)
	await btn(JOY_BUTTON_START)
	await screen("обучение пауза")
	await press(game.tutorial.skip_btn)
	await wait(0.3)
	ok("обучение: пропуск с геймпада", game.menu_panel.visible and not game.tutorial.on)
