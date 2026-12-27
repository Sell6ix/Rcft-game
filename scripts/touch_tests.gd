extends Node
## Проверка управления пальцами (--touch --touch-test или --touch-test=имя,имя): играем только касаниями,
## мышь и клавиатура не используются. Код выхода 1, если что-то не сошлось. --touch-shots — снимки в /tmp/touch.

const PARTS := {"menus": -1, "online": -1, "duel": 3, "arena": 1, "poly": 5, "siege": 6, "race": 7, "gp": 7, "tt": 7, "trek": 11, "football": 8, "cannon": 10, "coop": 2, "teams": 4}

var game: Node
var only := ""
var fails := 0
var checks := 0
var shots := false


func ok(name: String, cond: bool, note := "") -> void:
	checks += 1
	if not cond:
		fails += 1
	print("[touch] %s %s %s" % ["OK  " if cond else "FAIL", name, note])


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func until(cond: Callable, limit := 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _win(p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * p


func finger(i: int, p: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = i
	ev.position = _win(p)
	ev.pressed = down
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func slide(i: int, p: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = i
	ev.position = _win(p)
	Input.parse_input_event(ev)
	await get_tree().process_frame


func tap(p: Vector2, i := 0) -> void:
	await finger(i, p, true)
	await wait(0.05)
	await finger(i, p, false)


func center(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size / 2.0)


func tap_on(c: Control, i := 0) -> void:
	await tap(center(c), i)


func T() -> Control:
	return game.touch


func at(k: String) -> Vector2:
	return T().get_global_transform_with_canvas() * (T()._btns[k][0] as Vector2)


func home(aim: bool) -> Vector2:
	return T().get_global_transform_with_canvas() * (T()._aim_home() if aim else T()._move_home())


func me() -> Node2D:
	return game.tanks.get(1)


func shot(name: String) -> void:
	if not shots:
		return
	DirAccess.make_dir_recursive_absolute("/tmp/touch")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/touch/%s.png" % name)


func run() -> void:
	Profile.persist = false
	Profile.tutorial_done = true
	Profile.hints_seen = []
	Profile.hints_on = true
	await wait(0.6)
	for part in PARTS:
		if only != "" and not part in only.split(","):
			continue
		print("[touch] --- %s" % part)
		if part == "menus":
			await _menus()
		elif part == "online":
			await _online()
		else:
			await _mode(part, PARTS[part])
		game._back_to_menu("")
		await wait(0.3)
	print("[touch] итог: проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _menus() -> void:
	var keyed: Array = []
	for c in Cards.CARDS + Cards.TREK_ITEMS + Cards.SYNERGIES + Cards.CLASSES + Cards.POLY_CLASSES:
		if _has_keys(game.ControlsScript.kt(Cards.desc(c["id"]))):
			keyed.append(c["id"])
	ok("карточки: описания без клавиш", keyed.is_empty(), str(keyed))
	ok("меню: касание — мышь", Input.emulate_mouse_from_touch)
	await tap_on(game.ip_panel.get_parent().find_children("*", "Button", true, false).filter(func(b): return b.text == "Настройки" and b.is_visible_in_tree())[0])
	ok("настройки открылись касанием", game.settings_panel.visible)
	await shot("settings")
	T().go_back()
	await wait(0.1)
	ok("«Назад» телефона закрыл настройки", not game.settings_panel.visible)
	game._show_garage()
	await wait(0.2)
	await shot("garage")
	T().go_back()
	await wait(0.1)
	ok("«Назад» закрыл гараж", not game.garage_panel.visible and game.menu_panel.visible)
	game._open_mode_setup(1)
	await wait(0.2)
	await shot("setup")
	T().go_back()
	await wait(0.1)
	ok("«Назад» закрыл окно режима", not game.setup_panel.visible)
	game._open_editor()
	await wait(0.3)
	await tap_on(game.editor._tool_btns["wall"])
	await finger(0, center(game.editor), true)
	await slide(0, center(game.editor) + Vector2(60, 40))
	await slide(0, center(game.editor) + Vector2(120, 80))
	await finger(0, center(game.editor) + Vector2(120, 80), false)
	ok("редактор: стена рисуется пальцем", game.editor.map["walls"].size() > 0, str(game.editor.map["walls"]))
	await shot("editor")
	T().go_back()
	await wait(0.2)
	ok("«Назад» закрыл редактор", not game.editor.visible)
	T().go_back()
	ok("«Назад» в меню просит подтвердить", game.status_label.text.contains("ещё раз"))
	await shot("menu")


## Нужен запущенный посредник: --relay=ws://127.0.0.1:8787 (server/, wrangler dev).
func _online() -> void:
	if not Net.relay_test:
		print("[touch] online: посредник не задан (--relay=), пропуск")
		return
	var btn: Button = game.menu_panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "Играть онлайн" and b.is_visible_in_tree())[0]
	await tap_on(btn)
	var v: Control = game.online_view
	ok("online: окно открылось", v.visible)
	await wait(1.0)
	await shot("online_empty")
	ok("online: без кода «Войти» не нажать", v.join_btn.disabled)
	await tap_on(v.create_btn)
	ok("online: комната создана", await until(func(): return game.lobby_panel.visible and Net.room_code != "", 5.0), Net.room_code)
	await wait(1.6)
	await shot("online_lobby")
	ok("online: код виден в лобби", game.invite_btn.visible and game.invite_btn.text.contains(Net.room_code.left(3)), game.invite_btn.text)
	var rooms := [null]
	Net.rooms_loaded.connect(func(r: Array, _ok: bool) -> void: rooms[0] = r, CONNECT_ONE_SHOT)
	Net.load_rooms()
	await until(func(): return rooms[0] != null, 3.0)
	ok("online: комната в общем списке", rooms[0] != null and rooms[0].any(func(r): return r["code"] == Net.room_code), str(rooms[0]))
	v._shown = -1
	v.visible = true
	v._on_rooms([{"code": "123456", "name": "Танкист 12", "mode": "Арена", "n": 2, "max": 3}, {"code": "654321", "name": "Orbit", "mode": "Поход", "n": 1, "max": 3}], true)
	game._back_to_menu("")
	await wait(0.3)
	await shot("online_list")
	v.code_edit.text = "000 001"
	v._refresh()
	await tap_on(v.join_btn)
	ok("online: неверный код объяснён", await until(func(): return game.menu_panel.visible and game.status_label.text.contains("Комнаты с таким кодом нет"), 5.0), game.status_label.text)
	await shot("online_wrong")


func _mode(part: String, mi: int) -> void:
	if mi == 7:
		game.race_kind = {"gp": 0, "race": 1, "tt": 2}[part]
	game._open_mode_setup(mi)
	await wait(0.2)
	await shot(part + "_setup")
	await tap_on(game.setup_play_btn)
	ok(part + ": «Играть» касанием", await until(func(): return game.phase != game.Phase.MENU))
	await wait(0.4)
	await shot(part + "_hint")
	if is_instance_valid(game.hint_panel):
		var t: String = game.hint_panel.get_meta("label").text
		ok(part + ": подсказка без клавиш", not _has_keys(t), t)
		if part != "siege":
			await tap_on(game.hint_panel.get_meta("btn"))
			ok(part + ": подсказка закрылась", await until(func(): return not is_instance_valid(game.hint_panel) or game.hint_panel.is_queued_for_deletion(), 1.0))
	if part == "siege":
		await _siege_build()
	if part == "trek":
		await _trek_road()
	ok(part + ": бой начался", await until(func(): return game.phase == game.Phase.FIGHT, 60.0))
	await wait(0.2)
	ok(part + ": касание больше не мышь", not Input.emulate_mouse_from_touch)
	match part:
		"cannon": await _cannon()
		"race", "gp", "tt": await _race()
		_: await _drive_and_fire(part)
	if part == "poly":
		await _poly()
	await _pause(part)
	match part:
		"gp": await _gp_end()
		"tt": await _tt_end()
		"trek": await _trek_boss()


func _has_keys(t: String) -> bool:
	for w in ["Tab", "Shift", "ЛКМ", "ПКМ", "WASD", "мыш", "Колёсико", "клавиш", "Пробел", "Esc", "Держите T "]:
		if t.contains(w):
			return true
	return false


func _drive_and_fire(part: String) -> void:
	if me() == null or me().dead:
		ok(part + ": танк жив", false)
		return
	# в сторону, где свободно: просто в центр поля
	var p0: Vector2 = me().position
	var dir: Vector2 = ((game.arena.WORLD.get_center() if game.mode == "arena" else Vector2(640, 360)) - p0).normalized()
	await finger(0, home(false), true)
	await slide(0, home(false) + dir * 90.0)
	# второй палец одновременно: прицел внутри круга — не стреляем, до края — стреляем
	await finger(1, home(true), true)
	await slide(1, home(true) + Vector2(0, -45))
	await wait(0.25)
	var ammo0: int = me().ammo
	ok(part + ": прицел по стику", absf(wrapf(me().turret_angle + PI / 2.0, -PI, PI)) < 0.15, "%.2f" % me().turret_angle)
	ok(part + ": внутри круга не стреляет", not Input.is_action_pressed("fire"))
	await slide(1, home(true) + Vector2(0, -85))
	await wait(0.15)
	ok(part + ": у края стреляет", Input.is_action_pressed("fire") and (me().ammo < ammo0 or me().reload_left > 0.0 or me().cooldown_left > 0.0), "%d → %d" % [ammo0, me().ammo])
	await wait(0.6)
	await shot(part)
	var moved: Vector2 = me().position - p0
	ok(part + ": едет, куда показывает стик", me().dead or moved.dot(dir) > 25.0, "%s за 1 с" % moved)
	# третий палец — способность
	if T()._btns.has("ability") and not me().dead and me().ability_cd <= 0.0:
		await tap(at("ability"), 2)
		ok(part + ": способность", await until(func(): return me().dead or me().ability_cd > 0.0, 1.0))
	await finger(0, home(false), false)
	await finger(1, home(true), false)
	await wait(0.1)
	ok(part + ": отпустили — стоит и не стреляет", not Input.is_action_pressed("fire") and Input.get_action_strength("move_fwd") == 0.0)


func _race() -> void:
	# ведём пальцем к следующим точкам трассы; занос держим в поворотах
	var p0: Vector2 = me().position
	await finger(0, home(false), true)
	var drift := false
	var drifted := false
	var end := Time.get_ticks_msec() + 14000
	while Time.get_ticks_msec() < end and not me().dead:
		var to: Vector2 = game.race.ai_target(1, me().position) - me().position
		var turn := wrapf(to.angle() - me().rotation, -PI, PI)
		await slide(0, home(false) + to.normalized() * 85.0)
		var want: bool = absf(turn) > 0.45
		if want != drift:
			drift = want
			await finger(1, at("drift"), drift)
		drifted = drifted or me().drifting
	await shot("race")
	ok("race: проехал", (me().position - p0).length() > 300.0, "%s" % (me().position - p0))
	ok("race: занос с кнопки", drifted)
	if drift:
		await finger(1, at("drift"), false)
	await finger(0, home(false), false)
	var held: Array = game.race.held.get(1, [])
	game.race.held[1] = ["nitro"]
	await tap(at("item"), 1)
	ok("race: предмет с кнопки", await until(func(): return game.race.held.get(1, []).is_empty(), 1.0), str(held))


## Взять первую карточку: касание выбирает, кнопка «Взять» берёт.
func _take_card() -> bool:
	if not await until(func(): return game.card_screen_open() and game._cs_ready, 6.0):
		return false
	await tap_on(game.pick_row.get_child(0))
	await until(func(): return game.pick_confirm.visible, 1.0)
	await tap_on(game.pick_confirm)
	return true


func _gp_end() -> void:
	var r: Node = game.race
	game.round_num = r.gp_tracks() - 1
	for id in game.tanks:
		r._gp_finish(id)
	ok("gp: таблица после заезда", await until(func(): return r._gp_panel != null and r._gp_panel.visible, 4.0))
	await wait(0.4)
	await shot("gp_table")
	if await until(func(): return game.card_screen_open() and game._cs_ready, 12.0):
		await shot("gp_cards")
		ok("gp: подсказка к карточкам без клавиш", not _has_keys(game.pick_hint.text), game.pick_hint.text)
		await _take_card()
	ok("gp: следующая трасса", await until(func(): return game.phase == game.Phase.FIGHT, 40.0))
	for id in game.tanks:
		r._gp_finish(id)
	ok("gp: кубок", await until(func(): return game.over_panel.visible, 12.0))
	await wait(0.6)
	ok("gp: на итогах касание — мышь", Input.emulate_mouse_from_touch)
	await shot("gp_cup")
	T().go_back()


func _tt_end() -> void:
	ok("tt: подпись без клавиш", not _has_keys(game.race.item_text()), game.race.item_text())
	game.race._host_finish(1)
	await wait(0.5)
	await shot("tt_end")
	ok("tt: новая попытка", await until(func(): return game.phase == game.Phase.FIGHT, 20.0))


## Поход до первого боя: карточки, карта, чтение дальней остановки — всё касаниями.
func _trek_road() -> void:
	var t: Node = game.arena.trek
	var v: Control = t.view
	await shot("trek_kit")
	var end := Time.get_ticks_msec() + 25000
	while t.stage == "pick" and Time.get_ticks_msec() < end:
		await _take_card()
		await wait(0.2)
	ok("trek: карточки взяты, открылась карта", t.stage == "map")
	await wait(0.3)
	ok("trek: на карте касание — мышь", Input.emulate_mouse_from_touch)
	v._sel = -1
	v._refresh_info()
	ok("trek: подсказка без клавиш", not _has_keys(v._hint.text) and not v._hint.text.contains("Наведите"), v._hint.text)
	await tap_on(v._nodes["2/0"])
	await wait(0.1)
	var far: String = v._info.text
	ok("trek: дальняя остановка рассказывает о себе", far == v.describe(t.rows[2][0])[0] and v._go.disabled, far)
	await shot("trek_far")
	t.rows[0][t.options()[0]] = {"k": "shop", "v": "", "to": t.rows[0][t.options()[0]]["to"]}
	var c: int = t.options()[0]
	await tap_on(v._nodes["0/%d" % c])
	await wait(0.1)
	ok("trek: остановка выбрана", v._sel == c and not v._go.disabled and t.stage == "map")
	await shot("trek_map")
	await tap_on(v._go)
	ok("trek: «В путь» — магазин", await until(func(): return t.stage == "shop", 3.0))
	t.parts[1] = 60
	t._send()
	await wait(0.3)
	await shot("trek_shop")
	var b: Button = v._shop.get_children().filter(func(x): return x is Button and x.has_meta("item") and not x.disabled)[0]
	await tap_on(b)
	ok("trek: покупка касанием", await until(func(): return t.parts[1] < 60, 1.0), str(t.parts[1]))
	await tap_on(v._go)
	ok("trek: «Готово» — снова карта", await until(func(): return t.stage == "map", 3.0))
	c = t.options()[0]
	t.rows[1][c]["k"] = "fight"
	t.rows[1][c]["v"] = "nests"
	await tap_on(v._nodes["1/%d" % c])
	await wait(0.1)
	await tap_on(v._nodes["1/%d" % c])
	ok("trek: второе касание — в бой", await until(func(): return t.stage == "fight", 3.0))


func _trek_boss() -> void:
	var t: Node = game.arena.trek
	t.stage = "map"
	t.row = t.rows.size() - 2
	t.col = 0
	t._send()
	await wait(0.4)
	await shot("trek_mapend")
	await tap_on(t.view._nodes["%d/0" % (t.rows.size() - 1)])
	await wait(0.1)
	await tap_on(t.view._go)
	ok("trek: бой с боссом", await until(func(): return t.stage == "fight" and game.phase == game.Phase.FIGHT, 12.0))
	me().protect_left = 999.0
	await finger(0, home(false), true)
	await slide(0, home(false) + Vector2(60, 40))
	await wait(4.0)
	await shot("trek_boss")
	await finger(0, home(false), false)
	t.spares = 0
	me().protect_left = 0.0
	me().block_left = 0.0
	me().shield_left = 0
	game.host_damage(1, 99999.0, 1, true)
	ok("trek: итоги похода", await until(func(): return game.over_panel.visible, 15.0))
	await wait(0.6)
	await shot("trek_over")
	ok("trek: на итогах касание — мышь", Input.emulate_mouse_from_touch)
	T().go_back()
	await wait(0.2)
	ok("trek: «Назад» закрывает таблицу итогов", not game.recap_panel.visible)


func _poly() -> void:
	game.arena.poly.host_add_xp(1, 120)
	game._refresh_poly_panel()
	await wait(0.3)
	if not game.poly_panel.visible:
		print("[touch] poly: очков прокачки нет, панель скрыта")
		return
	var n0: int = int(game.arena.poly.stat_lv[1][5])
	# левый палец занят стиком — прокачиваем вторым
	await finger(0, home(false), true)
	await shot("poly_points")
	await tap_on(game.poly_rows[6], 1)
	ok("poly: прокачка вторым пальцем", await until(func(): return int(game.arena.poly.stat_lv[1][5]) > n0, 1.0))
	await finger(0, home(false), false)


func _siege_build() -> void:
	var sg: Node = game.arena.siege
	await wait(0.3)
	if is_instance_valid(game.hint_panel):
		await tap_on(game.hint_panel.get_meta("btn"))
	sg.coins[1] = 100
	game.refresh_siege_panel()
	await wait(0.2)
	await tap_on(game.siege_btns["wall"])
	ok("siege: выбрали стену", sg.tool == "wall")
	await wait(0.1)
	var rot: bool = sg.tool_vertical
	await tap(at("rotate"))
	ok("siege: повернули стену", sg.tool_vertical != rot)
	var c0: int = int(sg.coins[1])
	var spot: Vector2 = get_viewport().get_canvas_transform() * (sg.BASES[sg.team_of(1)] + sg.dir_in(sg.team_of(1)) * 230.0 + Vector2(0, 130))
	await finger(0, spot - Vector2(60, 0), true)
	await slide(0, spot)
	await wait(0.1)
	await shot("siege_build")
	await finger(0, spot, false)
	ok("siege: стена построена", await until(func(): return int(sg.coins[1]) < c0, 1.0), "монеты %d → %d %s" % [c0, sg.coins[1], sg.last_deny])
	await tap_on(game.siege_btns["wall"])
	await tap_on(game.siege_btns["ready"])


func _cannon() -> void:
	var cn: Node = game.cannon
	ok("cannon: мой ход", await until(func(): return cn.my_turn() and cn.can_prepare(), 40.0))
	await wait(0.2)
	var t := me()
	var tp: Vector2 = get_viewport().get_canvas_transform() * cn.pivot(t)
	await finger(0, tp + Vector2(20, -40), true)
	await slide(0, tp + Vector2(100, -100))
	await wait(0.1)
	ok("cannon: угол пальцем", absf(wrapf(float(cn.aim[1]["a"]) + PI / 4.0, -PI, PI)) < 0.1, "%.2f сила %.0f" % [cn.aim[1]["a"], cn.aim[1]["p"]])
	await finger(0, tp + Vector2(100, -100), false)
	var a0: float = cn.aim[1]["a"]
	await finger(0, at("ccw"), true)
	await wait(0.4)
	await finger(0, at("ccw"), false)
	ok("cannon: точная наводка", cn.aim[1]["a"] < a0)
	var p0: float = cn.aim[1]["p"]
	await finger(0, at("more"), true)
	await wait(0.4)
	await finger(0, at("more"), false)
	ok("cannon: сила кнопкой", cn.aim[1]["p"] > p0)
	if cn.my_turn():
		var f0: float = cn.fuel
		await finger(0, at("right"), true)
		await wait(0.3)
		await finger(0, at("right"), false)
		await finger(0, at("left"), true)
		await wait(0.3)
		await finger(0, at("left"), false)
		ok("cannon: проехал", cn.fuel < f0)
	await shot("cannon")
	var hud: Control = cn.hud
	var xf := hud.get_global_transform_with_canvas()
	var second: String = hud._cells.keys()[1]
	await tap(xf * (hud._cells[second] as Rect2).get_center())
	ok("cannon: снаряд выбран", cn.aim[1]["k"] == second)
	await tap(xf * hud._fire.get_center())
	ok("cannon: выстрел", await until(func(): return cn.stage != "aim" or not cn.my_turn(), 1.5))


func _pause(part: String) -> void:
	if not T()._btns.has("pause"):
		return
	await tap(at("pause"))
	ok(part + ": пауза", game.pause_open)
	await wait(0.2)
	ok(part + ": на паузе касание — мышь", Input.emulate_mouse_from_touch)
	await shot(part + "_pause")
	await tap_on(game.pause_resume_btn)
	ok(part + ": «Продолжить»", not game.pause_open)
	await wait(0.2)
	T().go_back()
	ok(part + ": «Назад» телефона ставит паузу", game.pause_open)
	game._set_pause(false)
