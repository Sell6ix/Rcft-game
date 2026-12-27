extends Node
## Отладка «Канонады»: `--cannon-test[=часть,часть]` (sim, kinds, bots, turn, cards) — проверки без экрана;
## `--cannon-test=shots` — снимки каждого снаряда в /tmp/cannon/ (нужен экран, xvfb-run).

const Sim := preload("res://scripts/cannon_sim.gd")
const Mode := preload("res://scripts/cannon.gd")
const ALL := ["sim", "kinds", "odd", "new", "turn", "mouse", "cards", "bots"]

var game: Node
var fails := 0
var checks := 0


func ok(what: String, good: bool, info: Variant = "") -> void:
	checks += 1
	if not good:
		fails += 1
	print("[cannon-test] %s %s %s" % ["OK  " if good else "FAIL", what, info])


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func until(f: Callable, limit := 20.0) -> bool:
	var t := 0.0
	while not f.call():
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if t > limit:
			return false
	return true


func run(spec: String) -> void:
	if spec.begins_with("shots"):
		await shots(spec.substr(6))
		get_tree().quit()
		return
	for p in ALL:
		if spec == "" or spec.split(",").has(p):
			await call("test_" + p)
	print("[cannon-test] проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func flat(y: int) -> PackedInt32Array:
	var h := PackedInt32Array()
	h.resize(Sim.N)
	h.fill(y)
	return h


func foe(a: int, b: int) -> bool:
	return a != b


func shot(k: String, a: float, p: float, x := 300.0, y := 600.0, st := {}) -> Dictionary:
	return {"id": 1, "x": x, "y": y, "a": a, "p": p, "k": k, "st": st}


func fire(h: PackedInt32Array, s: Dictionary, foe_x := 900.0, wind := 0.0) -> Dictionary:
	var y2: float = Sim.rest_y(h, foe_x)
	return Sim.new().simulate(h, {1: {"x": s["x"], "y": s["y"]}, 2: {"x": foe_x, "y": y2}}, [s], wind, 5, 1.0, foe)


static func total(r: Dictionary, id: int) -> int:
	var sum := 0
	for e in r["events"]:
		sum += int(Sim.hurt_of(e).get(id, 0))
	return sum


## Сила, при которой снаряд долетает до x.
func power_to(h: PackedInt32Array, s: Dictionary, x: float, wind := 0.0) -> float:
	var best := 50.0
	var bd := INF
	for i in 190:
		var p := 5.0 + i * 0.5
		var d := absf(Sim.trace(h, Sim.muzzle(s["x"], s["y"], s["a"]), s["a"], p, s["k"], wind, 1.0).x - x)
		if d < bd:
			bd = d
			best = p
	return best


# ---------- Расчёт ----------

func test_sim() -> void:
	var h := flat(600)
	Sim.carve(h, Vector2i(800, 600), 50)
	ok("воронка: в центре на радиус глубже", h[400] == 650 and h[400 + 26] == 600 and h[374] == 600, h[400])
	Sim.carve(h, Vector2i(800, 790), 60)
	ok("скалу не пробить", h[400] <= Sim.BED, h[400])
	var g := flat(500)
	Sim.carve(g, Vector2i(800, 600), 40)
	ok("взрыв под землёй: сверху осыпается ровно столько, сколько вырвано", g[400] == 580, g[400])
	Sim.pile(g, Vector2i(800, 580), 70)
	ok("насыпь поднимает землю", g[400] == 510, g[400])
	for i in 200:
		Sim.pile(g, Vector2i(800, 500), 72)
	ok("насыпь не выше предела", g[400] == Sim.TOP, g[400])
	var good := true
	var same := true
	for sd in 300:
		var a := Sim.generate(sd, [200.0, 1400.0])
		same = same and a == Sim.generate(sd, [200.0, 1400.0])
		for v in a:
			good = good and v >= 300 and v <= Sim.BED - 20
	ok("300 карт: высоты в пределах, при одном seed одинаковы", good and same)
	# сценарий, проигранный по событиям, даёт ту же землю, что и расчёт
	var diff := 0
	for i in 60:
		var a := Sim.generate(i, [300.0, 1300.0])
		var k: String = Sim.KINDS.keys()[i % Sim.KINDS.size()]
		var sim := Sim.new()
		var y1 := Sim.rest_y(a, 300.0)
		var r := sim.simulate(a, {1: {"x": 300.0, "y": y1}, 2: {"x": 1300.0, "y": Sim.rest_y(a, 1300.0)}}, [shot(k, -0.9, 80.0, 300.0, y1)], 3, i, 1.0, foe)
		var b := a.duplicate()
		var packed: Dictionary = bytes_to_var(var_to_bytes(r))
		for e in packed["events"]:
			Sim.reshape(b, e)
		if b != sim.h:
			diff += 1
	ok("земля после показа совпадает с расчётом, 60 выстрелов", diff == 0, diff)
	var t0 := Sim.trace(flat(600), Sim.muzzle(300, 600, -0.8), -0.8, 60.0, "ball", 0.0, 1.0)
	ok("ветер сносит", Sim.trace(flat(600), Sim.muzzle(300, 600, -0.8), -0.8, 60.0, "ball", 8.0, 1.0).x > t0.x + 60.0)
	ok("флюгер: сносит вдвое слабее", Sim.trace(flat(600), Sim.muzzle(300, 600, -0.8), -0.8, 60.0, "ball", 8.0, 0.5).x < t0.x + 0.6 * (Sim.trace(flat(600), Sim.muzzle(300, 600, -0.8), -0.8, 60.0, "ball", 8.0, 1.0).x - t0.x))
	ok("угол ограничен", Mode.fix_angle(1.2) <= 0.4 and Mode.fix_angle(PI - 0.1) >= -PI - 0.4 and is_equal_approx(Mode.fix_angle(-1.0), -1.0), "%s %s" % [Mode.fix_angle(1.2), Mode.fix_angle(PI - 0.1)])


func test_kinds() -> void:
	for k in Sim.KINDS:
		var s := shot(k, -0.85, 60.0)
		s["p"] = power_to(flat(600), s, 900.0)
		var r := fire(flat(600), s)
		var hit := total(r, 2)
		var own := total(r, 1)
		var t: float = r["len"] / 60.0
		ok("%s: точный выстрел" % Sim.KINDS[k]["name"], (hit > 8 or k in ["dirt", "needle", "mole", "beam", "clock", "jump", "dome", "swap", "chute"]) and own == 0 and t < 11.0, "урон %d, себе %d, %.1f с, снарядов %d, взрывов %d" % [hit, own, t, r["shells"].size(), r["events"].filter(func(e): return e[1] == "boom").size()])
		ok("%s: снаряды закончились" % Sim.KINDS[k]["name"], r["shells"].all(func(x): return x.has("end")))
	var m := fire(flat(600), shot("mole", -0.85, power_to(flat(600), shot("mole", -0.85, 1.0), 840.0)))
	ok("Крот: достаёт из-под земли", total(m, 2) > 15, total(m, 2))
	var n := shot("needle", -0.02, 100.0)
	n["a"] = -0.03
	ok("Гвоздь: прямое попадание", total(fire(flat(600), n, 700.0), 2) == 54, total(fire(flat(600), n, 700.0), 2))
	var pit := shot("pit", -0.85, 60.0)
	pit["p"] = power_to(flat(500), {"x": 300.0, "y": 500.0, "a": -0.85, "k": "pit"}, 900.0)
	pit["y"] = 500.0
	var pr := fire(flat(500), pit)
	ok("Провал: ранит падение", pr["events"].any(func(e): return e[1] == "fall" and e[2] == 2), pr["events"].filter(func(e): return e[1] == "fall"))
	var up := shot("ball", -PI / 2.0, 30.0)
	ok("выстрел вверх бьёт себя вполсилы", total(fire(flat(600), up), 1) == 18, total(fire(flat(600), up), 1))
	ok("за край карты — без взрыва", fire(flat(600), shot("ball", -PI + 0.8, 95.0))["events"].is_empty())


## Оружие с необычным действием: каждое делает именно то, что обещает.
func test_odd() -> void:
	var seen := {}
	var good := true
	for i in 200:
		var kit := Sim.kit(i)
		good = good and kit.size() == 9 and kit == Sim.kit(i)
		for k in kit:
			good = good and kit.count(k) == 1
			seen[k] = true
	ok("набор раунда: девять разных, одинаков при одном seed, выпадает всё", good and seen.size() == 24, seen.size())
	# «Бумеранг»: за стеной, попадает сзади
	var wall := flat(600)
	for i in range(350, 400):
		wall[i] = 300
	var s := shot("boomer", -1.0, 60.0, 300.0)
	s["p"] = power_to(wall, s, 830.0)
	var r := fire(wall, s, 830.0)
	var pts: PackedVector2Array = r["shells"][0]["pts"]
	ok("Бумеранг: летит назад и попадает", total(r, 2) > 15 and pts[-1].x < pts[-8].x, total(r, 2))
	s = shot("beam", -0.02, 100.0, 300.0)
	r = fire(wall, s, 900.0)
	ok("Луч: сквозь холм", total(r, 2) == 27 and r["events"].size() == 1, r["events"])
	s["p"] = 20.0
	ok("Луч: сила — дальность", total(fire(wall, s, 900.0), 2) == 0)
	var cliff := flat(400)
	for i in range(470, Sim.N):
		cliff[i] = 700
	s = shot("push", -0.85, 60.0, 300.0, 400.0)
	s["p"] = power_to(cliff, s, 860.0)
	r = fire(cliff, s, 900.0)
	ok("Пинок: сбрасывает с обрыва", r["events"].any(func(e): return e[1] == "fall" and e[2] == 2) and total(r, 2) == 59, total(r, 2))
	s = shot("magnet", -0.85, 60.0)
	s["p"] = power_to(flat(600), s, 1050.0)
	var sim := Sim.new()
	sim.simulate(flat(600), {1: {"x": 300.0, "y": 600.0}, 2: {"x": 900.0, "y": 600.0}}, [s], 0.0, 5, 1.0, foe)
	ok("Магнит: притягивает", absf(sim.tanks[2]["x"] - 1050.0) < 60.0, sim.tanks[2]["x"])
	s = shot("clock", -0.85, 60.0)
	s["p"] = power_to(flat(600), s, 900.0)
	r = fire(flat(600), s)
	var bomb: Array = r["events"].filter(func(e): return e[1] == "plant")
	ok("Будильник: сразу не взрывается", bomb.size() == 1 and total(r, 2) == 0)
	r = Sim.new().simulate(flat(600), {1: {"x": 300.0, "y": 600.0}, 2: {"x": 900.0, "y": 600.0}}, [], 0.0, 5, 1.0, foe, [bomb[0][2]])
	ok("Будильник: взрыв через ход", total(r, 2) > 40, total(r, 2))
	r = Sim.new().simulate(flat(600), {1: {"x": 300.0, "y": 600.0}, 2: {"x": 1030.0, "y": 600.0}}, [], 0.0, 5, 1.0, foe, [bomb[0][2]])
	ok("Будильник: кто отъехал, цел", total(r, 2) == 0, total(r, 2))
	# в игре: прыжок, кисель, пиявка, бомба
	var m := await start(1)
	await until(func(): return m.my_turn(), 40.0)
	var b: int = game.BOT_ID
	var me: Node2D = game.tanks[1]
	var foe_t: Node2D = game.tanks[b]
	m.stage = "fly"
	m.rpc_script({"shells": [], "events": [[1, "jump", 1, 800.0]], "len": 5}, {})
	await wait(0.3)
	ok("Прыжок: танк на новом месте", absf(me.position.x - 800.0) < 1.0 and absf(me.ground_y() - Sim.rest_y(m.h, 800.0)) < 1.0, me.position)
	m.rpc_script({"shells": [], "events": [[1, "glue", foe_t.position, 1, 85.0, {b: 12}, "glue", {}]], "len": 5}, {})
	await wait(0.1)
	ok("Кисель: танк не едет", m.stuck.has(b) and m.reach_of(b) == 0.0 and not m.drive(b, 1.0, 0.1))
	me.hp = 40.0
	var hp0: float = foe_t.hp
	m.rpc_script({"shells": [], "events": [[1, "boom", foe_t.position, 1, 30, {b: 20}, "leech"]], "len": 5}, {})
	await wait(0.1)
	ok("Пиявка: здоровье перешло", is_equal_approx(me.hp - 40.0, 20.0) and foe_t.hp < hp0, "%s" % me.hp)
	m.rpc_script({"shells": [], "events": [[1, "plant", {"x": 800.0, "o": 1, "dmg": 60.0, "r": 90.0, "left": 1}]], "len": 3}, {})
	ok("Будильник: лежит на карте", await until(func(): return m.bombs.size() == 1, 2.0))
	ok("Будильник: взорвался и убран", await until(func(): return m.bombs.is_empty(), 60.0))
	game._show_menu("")


## Оружие второй партии: «Дальнобой», «Парашют», «Бур», «Утюг», «Паучок», «Зонт», «Рокировка», «Громовержец».
func test_new() -> void:
	var low := shot("far", -0.6, 60.0)
	low["p"] = power_to(flat(600), low, 900.0)
	var high := shot("far", -1.25, 60.0)
	high["p"] = power_to(flat(600), high, 900.0)
	var dl := total(fire(flat(600), low), 2)
	var dh := total(fire(flat(600), high), 2)
	ok("Дальнобой: навесом больнее", dh > 45 and dl < 32, "%d и %d" % [dl, dh])
	var s := shot("chute", -1.0, 60.0)
	s["p"] = power_to(flat(600), s, 900.0, 5.0)
	var r := fire(flat(600), s, 900.0, 5.0)
	ok("Парашют: прицел учитывает ветер, взрыв большой", total(r, 2) > 35 and r["shells"].size() == 2, total(r, 2))
	var x5: float = r["shells"][1]["pts"][-1].x
	r = fire(flat(600), s, 900.0, -5.0)
	ok("Парашют: ветер уносит далеко", x5 - r["shells"][1]["pts"][-1].x > 250.0, x5 - r["shells"][1]["pts"][-1].x)
	# «Бур»: холм между танками, выстрел почти прямой
	var hill := flat(600)
	for i in range(300, 390):
		hill[i] = 480
	s = shot("drill", -0.06, 95.0)
	r = fire(hill, s, 880.0)
	ok("Бур: насквозь через холм", total(r, 2) > 30 and total(fire(hill, shot("ball", -0.06, 95.0), 880.0), 2) == 0, total(r, 2))
	ok("Бур: проход остаётся", r["events"].filter(func(e): return e[1] == "bore").size() > 8)
	# «Утюг»: танк на столбе падает вместе с ним
	var peak := flat(700)
	for i in range(430, 471):
		peak[i] = 480
	var sim := Sim.new()
	s = shot("iron", -1.0, 60.0, 300.0, 700.0)
	s["p"] = power_to(peak, s, 900.0)
	r = sim.simulate(peak, {1: {"x": 300.0, "y": 700.0}, 2: {"x": 900.0, "y": 480.0}}, [s], 0.0, 5, 1.0, foe)
	ok("Утюг: вершина срезана, танк упал", sim.h[450] > 600 and r["events"].any(func(e): return e[1] == "fall" and e[2] == 2), "%d, урон %d" % [sim.h[450], total(r, 2)])
	var pit := flat(500)
	for i in range(430, 471):
		pit[i] = 700
	Sim.flatten(pit, Vector2i(900, 700), 170)
	ok("Утюг: яма засыпана", pit[450] < 580 and pit[300] == 500, pit[450])
	# «Паучок»: недолёт и холм на пути
	var up := flat(600)
	for i in range(330, 460):
		up[i] = 600 - (i - 330)
	s = shot("spider", -0.9, 60.0)
	s["p"] = power_to(up, s, 700.0)
	r = fire(up, s, 880.0)
	ok("Паучок: добежал в гору", total(r, 2) > 20, total(r, 2))
	ok("Паучок: далеко не бегает", total(fire(flat(600), s, 1250.0), 2) == 0)
	# «Громовержец»: рядом с танком столб — бьёт в столб; нет столба — в танк
	s = shot("bolt", -0.85, 60.0)
	s["p"] = power_to(flat(600), s, 830.0)
	ok("Громовержец: бьёт того, кто выше", total(fire(flat(600), s), 2) > 30, total(fire(flat(600), s), 2))
	var pole := flat(600)
	for i in range(385, 392):
		pole[i] = 500
	ok("Громовержец: громоотвод спасает", total(fire(pole, s), 2) == 0)
	# «Рокировка»
	sim = Sim.new()
	s = shot("swap", -0.85, 60.0)
	s["p"] = power_to(flat(600), s, 960.0)
	r = sim.simulate(flat(600), {1: {"x": 300.0, "y": 600.0}, 2: {"x": 900.0, "y": 600.0}}, [s], 0.0, 5, 1.0, foe)
	ok("Рокировка: поменялись местами", sim.tanks[1]["x"] == 900.0 and sim.tanks[2]["x"] == 300.0 and total(r, 2) == 0)
	s["p"] = power_to(flat(600), s, 1150.0)
	ok("Рокировка: промах ничего не меняет", not fire(flat(600), s)["events"].any(func(e): return e[1] == "jump"))
	# «Зонт»
	var dome := [{"x": 900.0, "o": 2, "r": 78, "left": 2}]
	var body := {1: {"x": 300.0, "y": 600.0}, 2: {"x": 900.0, "y": 600.0}}
	s = shot("ball", -0.85, 60.0)
	s["p"] = power_to(flat(600), s, 900.0)
	r = Sim.new().simulate(flat(600), body, [s], 0.0, 5, 1.0, foe, [], dome)
	ok("Зонт: снаряд пойман", total(r, 2) == 0 and r["events"].size() == 1 and dome[0]["left"] == 2, r["events"])
	s["k"] = "triple"
	r = Sim.new().simulate(flat(600), body, [s], 0.0, 5, 1.0, foe, [], [{"x": 900.0, "o": 2, "r": 78, "left": 2}])
	ok("Зонт: третий снаряд проходит", r["events"].filter(func(e): return e[1] == "block").size() == 2 and r["events"].any(func(e): return e[1] == "boom"))
	var own := shot("ball", -0.85, 60.0, 900.0)
	own["id"] = 2
	r = Sim.new().simulate(flat(600), body, [own], 0.0, 5, 1.0, foe, [], dome)
	ok("Зонт: свои снаряды вылетают", not r["events"].any(func(e): return e[1] == "block"))
	r = fire(flat(600), shot("dome", -PI / 2.0, 14.0))
	ok("Зонт: выстрел вверх накрывает себя", r["events"].size() == 1 and absf(r["events"][0][2]["x"] - 300.0) < 5.0)
	# то же в игре
	var m := await start(1)
	await until(func(): return m.my_turn(), 40.0)
	m.stage = "fly"
	m.rpc_script({"shells": [], "events": [[1, "dome", {"x": 800.0, "o": 1, "r": 78, "left": 2}], [2, "block", Vector2(800, 400), 800.0]], "len": 4}, {})
	await wait(0.15)
	ok("Зонт: стоит и считает снаряды", m.domes.size() == 1 and m.domes[0]["left"] == 1, m.domes)
	m._apply([3, "block", Vector2(800, 400), 800.0])
	ok("Зонт: второй снаряд его снимает", m.domes.is_empty())
	ok("на раунд десять клеток", m.ammo[1].size() == 10, m.ammo[1].keys())
	await key(KEY_0)
	ok("клавиша 0 — десятая клетка", m.aim[1]["k"] == m.ammo[1].keys()[9] or not m.can_prepare(), m.aim[1]["k"])
	game._show_menu("")


# ---------- Матч ----------

func start(bots := 1, salvo := false) -> Node2D:
	game.autopilot = false
	game.bot_setting = bots
	game.cannon_salvo = salvo
	game._start_bot_cannon()
	await until(func(): return game.cannon.stage == "aim")
	return game.cannon


func test_turn() -> void:
	var m := await start()
	ok("вдвоём с ботом", game.players.size() == 2 and game.tanks.size() == 2)
	await until(func(): return m.my_turn(), 30.0)
	ok("мой ход наступил", m.my_turn())
	var x0: float = m.my_tank().position.x
	for i in 400:
		m.drive(m.me(), 1.0 if x0 < 800.0 else -1.0, 1.0 / 60.0)
	ok("топливо кончается", absf(m.my_tank().position.x - x0) <= m.FUEL + 0.5, absf(m.my_tank().position.x - x0))
	m._set_aim(1, x0 + 900.0, -1.0, 500.0, "rain")
	ok("хост не верит чужим числам", absf(m.my_tank().position.x - x0) <= m.FUEL + 7.0 and m.aim[1]["p"] == 100.0 and m.aim[1]["k"] == "ball")
	m._set_aim(1, NAN, 0.0, 50.0, "ball")
	ok("NaN отброшен", is_finite(m.my_tank().position.x))
	m.ammo[1]["triple"] = 2
	m.aim[1]["k"] = "triple"
	var no: int = m.turn_no
	m.fire()
	await until(func(): return m.stage == "fly")
	ok("выстрел: снаряд списан", m.ammo[1]["triple"] == 1 and m.stage == "fly")
	m.fire()
	await until(func(): return m.turn_no > no)
	ok("ход перешёл", not m.active.has(1))
	await until(func(): return m.my_turn(), 40.0)
	m.left = 0.05
	no = m.turn_no
	await until(func(): return m.stage == "fly" or m.turn_no > no, 3.0)
	ok("время вышло — выстрел сам", m.stage == "fly")
	game._show_menu("")
	ok("в меню режим выключен", not m.on and not m.view.visible)
	m = await start(3, true)
	ok("залпом: ходят все четверо", m.active.size() == 4 and game.players.size() == 4)
	m.fire()
	ok("выстрел ждёт остальных", m.stage == "aim" and m.ready_ids.has(1) and not m.my_turn())
	ok("полетели все вместе", await until(func(): return m.stage == "fly", 20.0) and m.script_now["shells"].size() >= 4, m.script_now["shells"].size())
	# гибель всех сразу — ничья, матч идёт дальше
	await until(func(): return m.stage == "aim", 20.0)
	for id in game.tanks:
		game.tanks[id].hp = 1.0
	var d := {}
	for id in game.tanks:
		d[id] = 50
	m.rpc_script({"shells": [], "events": [[1, "boom", Vector2(800, 700), 1, 30, d, "ball"]], "len": 5}, {})
	ok("все погибли — ничья и новый раунд", await until(func(): return game.round_num == 2, 10.0) and game.wins.values().max() == 0, game.wins)
	game._show_menu("")


## Настоящие события мыши и клавиш: прицел, выбор снаряда на панели, огонь.
func test_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var m := await start()
	await until(func(): return m.my_turn(), 40.0)
	var t: Node2D = m.my_tank()
	var vp := get_viewport()
	var at: Vector2 = vp.get_canvas_transform() * (m.pivot(t) + Vector2.from_angle(-1.2) * 130.0)
	await mouse(vp, at, true)
	await wait(0.1)
	await mouse(vp, at, false)
	var d: Dictionary = m.aim[1]
	ok("мышь: угол и сила", absf(d["a"] + 1.2) < 0.03 and absf(d["p"] - 50.0) < 1.5, "%.2f %.0f" % [d["a"], d["p"]])
	var k: String = m.ammo[1].keys()[3]
	var ui: Transform2D = m.hud.get_global_transform_with_canvas()
	await mouse(vp, ui * m.hud._cells[k].get_center(), true)
	await mouse(vp, ui * m.hud._cells[k].get_center(), false)
	ok("мышь: снаряд с панели, прицел не сбит", d["k"] == k and absf(d["a"] + 1.2) < 0.03, d["k"])
	await key(KEY_1)
	ok("клавиша 1 — «Болванка»", d["k"] == "ball")
	await key(KEY_SPACE)
	ok("пробел — огонь", await until(func(): return m.stage == "fly", 2.0))
	await until(func(): return m.my_turn(), 40.0)
	await mouse(vp, ui * m.hud._fire.get_center(), true)
	await mouse(vp, ui * m.hud._fire.get_center(), false)
	ok("кнопка «Огонь»", await until(func(): return m.stage == "fly", 2.0))
	game._show_menu("")


func mouse(vp: Viewport, p: Vector2, down: bool) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	Input.warp_mouse(p)          # прицел берёт место курсора у окна, поэтому нужен экран (xvfb-run)
	vp.push_input(mv, true)
	await get_tree().process_frame
	await get_tree().process_frame
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = p
	ev.global_position = p
	ev.pressed = down
	vp.push_input(ev, true)
	await get_tree().physics_frame
	await get_tree().physics_frame


func key(k: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		get_viewport().push_input(ev, true)
		await get_tree().physics_frame


func test_cards() -> void:
	Cards.cannon_cards = true
	var rng := RandomNumberGenerator.new()
	var good := true
	for i in 200:
		var o: Array = Cards.random_options(3, rng, [], [])
		good = good and o.size() == 3 and o.all(func(x): return x.begins_with("cn_"))
	Cards.cannon_cards = false
	ok("выпадают только карточки «Канонады»", good)
	good = true
	for i in 200:
		good = good and Cards.random_options(3, rng, [], []).all(func(x): return not x.begins_with("cn_"))
	ok("в других режимах их нет", good)
	for c in Cards.CARDS:
		if c.get("cannon", false):
			var s := Cards.base_stats()
			ok("«%s» что-то меняет" % c["name"], Cards._changes(s, c["id"]))
	var st := Cards.base_stats()
	for id in ["cn_rain", "cn_crate", "cn_twice"]:
		Cards.apply(st, id)
	var kit := ["triple", "mole"]
	var a := Mode.full_ammo(st, kit)
	ok("запас от карточек", a["rain"] == 2 and a["triple"] == 3 and a["ball"] == -1 and not a.has("pit"), a)
	ok("обычный запас", Mode.full_ammo(Cards.base_stats(), kit).keys() == ["ball", "triple", "mole"])
	var s2 := shot("ball", -0.85, 60.0, 300.0, 600.0, st)
	s2["p"] = power_to(flat(600), s2, 900.0)
	ok("Дуплет: два снаряда", fire(flat(600), s2)["shells"].size() == 2)
	var m := await start(1)
	game.stats[1]["cn_last"] = 45.0
	game.tanks[1].put(game.tanks[game.BOT_ID].position.x + 60.0, Sim.rest_y(m.h, game.tanks[game.BOT_ID].position.x + 60.0))
	var hp: float = game.tanks[game.BOT_ID].hp
	m.stage = "fly"
	m.script_now = {"shells": [], "events": [], "len": 1}
	game.host_damage(1, 999.0, game.BOT_ID)
	await until(func(): return game.phase == game.Phase.ROUND_END, 6.0)
	ok("Последнее слово: взрыв при гибели, раунд за выжившим", game.tanks[game.BOT_ID].hp < hp and game.wins[1] == 1, "%s → %s" % [hp, game.tanks[game.BOT_ID].hp])
	game._show_menu("")


## Меткость ботов по сложности: сколько урона за выстрел с первого и с третьего раза.
func test_bots() -> void:
	var res: Array = []
	for sk in 3:
		game.bot_skill = sk
		var first := 0.0
		var third := 0.0
		var n := 24
		var m := await start(1)
		var b: int = game.BOT_ID
		for i in n:
			seed(i * 77 + sk)
			m.build_round(i + 1, i * 31 + 5)
			m.wind = randi_range(-8, 8)
			m.stage = "test"
			for r in 3:
				m.turn_no += 1
				var bot: RefCounted = Mode.BotScript.new(m, b)
				while not bot.done:
					bot.step(1.0 / 60.0)
				var d: Dictionary = m.aim[b]
				var t: Node2D = game.tanks[b]
				var s := {"id": b, "x": t.position.x, "y": t.ground_y(), "a": d["a"], "p": d["p"], "k": d["k"], "st": t.st}
				var sum := float(total(Sim.new().simulate(m.h, m._bodies(), [s], m.wind, 1, 1.0, foe), 1))
				if r == 0:
					first += sum / n
				elif r == 2:
					third += sum / n
			await get_tree().process_frame
		res.append([first, third])
		game._show_menu("")
	# побитый бот накрывается «Зонтом», бот в яме отбирает гору «Рокировкой»
	game.bot_skill = 2
	for k in ["dome", "swap"]:
		var m := await start(1)
		var b: int = game.BOT_ID
		var used := 0
		for i in 12:
			seed(i)
			m.build_round(i + 1, i * 17 + 3)
			m.stage = "test"
			m.wind = 3
			m.ammo[b] = {"ball": -1, k: 1}
			var me: Node2D = game.tanks[1]
			var bot_t: Node2D = game.tanks[b]
			if k == "dome":
				bot_t.hp = 25.0
			else:
				var hh: PackedInt32Array = m.h.duplicate()
				for q in Sim.N:
					hh[q] = 480 if absf(q * Sim.STEP - me.position.x) < 60.0 else 720
				m.h = hh
				for t in [me, bot_t]:
					t.put(t.position.x, Sim.rest_y(hh, t.position.x))
			var bot: RefCounted = Mode.BotScript.new(m, b)
			while not bot.done:
				bot.step(1.0 / 60.0)
			used += int(m.aim[b]["k"] == k)
		ok("боты применяют «%s»" % Sim.KINDS[k]["name"], used >= 3, "%d из 12" % used)
		game._show_menu("")
	ok("боты: чем сложнее, тем точнее; пристреливаются", res[0][0] < res[1][0] and res[1][0] < res[2][0] and res[1][1] > res[1][0], "урон за выстрел [первый, третий]: %s" % [res])
	game.bot_skill = 1


# ---------- Снимки ----------

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/cannon/%s_%s.png" % [Art.style, name])


## shots=ball,rain:0.5 — снаряд и доля пути, на которой снимать.
func shots(spec: String) -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/cannon")
	var list: Array = Array(spec.split(",")) if spec != "" else Sim.KINDS.keys()
	for e in list:
		var k: String = e.split(":")[0]
		var part := float(e.split(":")[1]) if e.contains(":") else 0.5
		var m := await start(1)
		await until(func(): return m.my_turn(), 40.0)
		var t: Node2D = m.my_tank()
		var o: Node2D = game.tanks[game.BOT_ID]
		m.ammo[1][k] = 2
		var right: bool = o.position.x > t.position.x
		var a := -0.95 if right else -PI + 0.95
		m.wind = [7, -4, 9, -8][m.view.theme]
		var s := {"x": t.position.x, "y": t.ground_y(), "a": a, "k": k}
		m._set_aim(1, t.position.x, a, power_to(m.h, s, o.position.x, m.wind), k)
		await wait(0.4)
		if e == list[0]:
			await snap("aim")
		m.fire()
		await until(func(): return m.stage == "fly")
		await until(func(): return m.play_t >= float(m.script_now["len"]) * part or m.stage != "fly")
		await snap(k + ("_" + str(part) if e.contains(":") else ""))
		game._show_menu("")
