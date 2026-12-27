extends Node
## Проверка управления пальцами (--touch --touch-test или --touch-test=имя,имя): играем только касаниями,
## мышь и клавиатура не используются. Код выхода 1, если что-то не сошлось. --touch-shots — снимки в /tmp/touch.

const PARTS := {"menus": -1, "duel": 3, "arena": 1, "poly": 5, "siege": 6, "race": 7, "football": 8, "cannon": 10, "coop": 2, "teams": 4}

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
		else:
			await _mode(part, PARTS[part])
		game._back_to_menu("")
		await wait(0.3)
	print("[touch] итог: проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _menus() -> void:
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


func _mode(part: String, mi: int) -> void:
	game._open_mode_setup(mi)
	await wait(0.2)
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
	ok(part + ": бой начался", await until(func(): return game.phase == game.Phase.FIGHT, 60.0))
	await wait(0.2)
	ok(part + ": касание больше не мышь", not Input.emulate_mouse_from_touch)
	match part:
		"cannon": await _cannon()
		"race": await _race()
		_: await _drive_and_fire(part)
	if part == "poly":
		await _poly()
	await _pause(part)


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
