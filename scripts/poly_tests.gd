extends Node
## Проверка прокачки «Полигона»: `--headless --fixed-fps 60 -- --poly-test --time-scale=1`.
## Со снимками (нужен экран): `--poly-test=папка`. Код выхода 1, если что-то не сошлось.

var game: Node
var dir := ""
var fails := 0


func ok(name: String, cond: bool, note: String = "") -> void:
	if not cond:
		fails += 1
	print("[poly] %s %s %s" % ["OK  " if cond else "FAIL", name, note])


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func shot(name: String) -> void:
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])


func sum(a: Array) -> int:
	return a.reduce(func(x, y): return int(x) + int(y), 0)


func run() -> void:
	var p: Node = game.arena.poly
	ok("очков к 45 уровню — 26", p.points_for(45) == 26 and p.points_for(1) == 0 and p.points_for(10) == 9 and p.points_for(12) == 10)
	for b in p.BUILDS:
		ok("сборка %s: классы по ветке" % b, Cards.POLY_TREE[""].has(p.BUILDS[b][1][0]) and Cards.POLY_TREE[p.BUILDS[b][1][0]].has(p.BUILDS[b][1][1]) and Cards.POLY_FINAL.has(p.BUILDS[b][1][2]))
		ok("сборка %s: очков хватает" % b, sum(p.fit_build(p.BUILDS[b][0], 45)) == 26)
	game._start_bot_poly()
	while game.phase != game.Phase.FIGHT:
		await wait(0.1)
	var me := multiplayer.get_unique_id()
	var t: Node2D = game.tanks[me]
	for id in game.tanks:
		game.tanks[id].use_ai = false   # чтобы никто не мешал
	var need := 0
	for l in range(1, 45):
		need += p.xp_need(l)
	print("[poly] опыта до 45 уровня: ", need)
	p.host_add_xp(me, need)
	await wait(0.3)
	ok("45 уровень", int(game.arena.level[me]) == 45)
	await shot("1_points")
	for i in 40:
		p.request_stat([2, 7, 1, 0][mini(3, i / 8)])
	await wait(0.2)
	ok("очки потрачены, больше семи не вложить", p.points_left(me) == 0 and p.stat_lv[me] == [5, 7, 7, 0, 0, 0, 0, 7], str(p.stat_lv[me]))
	await shot("2_spent")
	for step in 3:
		ok("предложен класс %d" % (step + 1), game.arena.my_offers.size() == 1, str(game.arena.my_offers))
		var pick: String = ["pc_ram", "pc_mirage", "pc_comet"][step]
		if step == 2:
			var ev := InputEventKey.new()
			ev.keycode = KEY_TAB
			ev.physical_keycode = KEY_TAB
			ev.pressed = true
			Input.parse_input_event(ev)
			await wait(1.0)
			await shot("3_final_class")
		game.arena.rpc_arena_pick(pick)
		await wait(0.4)
	ok("три класса", p.classes[me].size() == 3, str(p.classes[me]))
	ok("Shift-ускорение от хода", int(t.st.get("boost_cheap", 0)) == 1)
	await wait(1.0)
	await shot("4_built")
	# таран ломает фигуры
	var xp0: int = p.total[me]
	var sh: Node2D = p.nearest_shape(t.position, 5000.0)
	t.position = sh.position + Vector2(t.radius + sh.shape_r + 2.0, 0)
	await wait(1.5)
	ok("таран ломает фигуры", int(p.total[me]) > xp0)
	# гибель, сборка заново
	ok("живому собрать заново нельзя", not p.can_rebuild(me))
	t.protect_left = 0.0
	game.host_damage(me, 1e6, me)
	await wait(0.3)
	var lv: int = game.arena.level[me]
	ok("после гибели очков не больше положенных", sum(p.stat_lv[me]) == p.points_for(lv) and p.points_left(me) == 0, "%d ур. %s" % [lv, p.stat_lv[me]])
	ok("кнопка «Собрать заново» видна", game.poly_rows[9].visible)
	await shot("5_dead")
	p.request_rebuild()
	await wait(0.3)
	ok("очки вернулись", p.points_left(me) == p.points_for(lv) and p.classes[me].is_empty(), str(p.stat_lv[me]))
	ok("снова выбор класса", game.arena.my_offers.size() == 1 and str(game.arena.my_offers[0][0]) == "pc_twin", str(game.arena.my_offers))
	await shot("6_rebuild")
	await wait(16.0)
	ok("возродился", not t.dead and absf(t.hp - float(t.st["max_hp"])) < 1.0)
	ok("кнопка спрятана", not game.poly_rows[9].visible)
	print("[poly] ", "ВСЁ ХОРОШО" if fails == 0 else "ОШИБОК: %d" % fails)
	get_tree().quit(1 if fails > 0 else 0)
