extends Node
## Отладка «Канонады»: `--cannon-test[=часть,часть]` (sim, kinds, bots, turn, cards) — проверки без экрана;
## `--cannon-test=shots` — снимки каждого снаряда в /tmp/cannon/ (нужен экран, xvfb-run).

const Sim := preload("res://scripts/cannon_sim.gd")
const Mode := preload("res://scripts/cannon.gd")
const ALL := ["sim", "kinds", "turn", "cards", "bots"]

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
		if e[1] in ["boom", "fire"]:
			sum += int(e[5].get(id, 0))
		elif e[1] == "fall" and e[2] == id:
			sum += int(e[3])
	return sum


## Сила, при которой снаряд долетает до x.
func power_to(h: PackedInt32Array, s: Dictionary, x: float) -> float:
	var best := 50.0
	var bd := INF
	for i in 190:
		var p := 5.0 + i * 0.5
		var d := absf(Sim.trace(h, Sim.muzzle(s["x"], s["y"], s["a"]), s["a"], p, s["k"], 0.0, 1.0).x - x)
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
			if e[1] == "boom":
				Sim.carve(b, Vector2i(e[2]), e[4])
			elif e[1] == "pile":
				Sim.pile(b, Vector2i(e[2]), e[3])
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
		ok("%s: точный выстрел" % Sim.KINDS[k]["name"], (hit > 8 or k in ["dirt", "needle", "mole"]) and own == 0 and t < 11.0, "урон %d, себе %d, %.1f с, снарядов %d, взрывов %d" % [hit, own, t, r["shells"].size(), r["events"].filter(func(e): return e[1] == "boom").size()])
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
	var a := Mode.full_ammo(st)
	ok("запас от карточек", a["rain"] == 2 and a["triple"] == 3 and a["ball"] == -1 and not a.has("pit"), a)
	ok("обычный запас", Mode.full_ammo(Cards.base_stats()).size() == 8)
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
	ok("боты: чем сложнее, тем точнее; пристреливаются", res[0][0] < res[1][0] and res[1][0] < res[2][0] and res[0][1] > res[0][0], "урон за выстрел [первый, третий]: %s" % [res])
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
		m.wind = 0
		var s := {"x": t.position.x, "y": t.ground_y(), "a": a, "k": k}
		m._set_aim(1, t.position.x, a, power_to(m.h, s, o.position.x), k)
		await wait(0.4)
		if e == list[0]:
			await snap("aim")
		m.fire()
		await until(func(): return m.stage == "fly")
		await until(func(): return m.play_t >= float(m.script_now["len"]) * part or m.stage != "fly")
		await snap(k + ("_" + str(part) if e.contains(":") else ""))
		game._show_menu("")
