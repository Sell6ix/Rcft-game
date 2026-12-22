extends Node
## Отладка живых карт: `--live-test` проверяет правила порталов, движущихся стен и лент.
## `--live-net-test` (вместе с --test-host / --test-join) печатает положение стен и снарядов со временем компьютера.

const N := 5   # номера живых карт идут после обычных
var game: Node
var fails := 0
var b := 0
var c := 0
var _n := 0


func check(what: String, ok: bool, info: Variant = "") -> void:
	print("[live] %s %s %s" % ["OK  " if ok else "FAIL", what, info])
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Раунд на живой карте name; танки без ИИ. Без clean остаются кирпичи и ящики.
func prep(map: String, cards: Array = [], clean := true) -> void:
	for i in game.LiveMapScript.MAPS.size():
		if game.LiveMapScript.MAPS[i]["name"] == map:
			game.debug_layouts = [N + i]
	game._host_next_round()
	Cards.mutator = ""
	game.countdown = 0.02
	while game.phase != game.Phase.FIGHT:
		await get_tree().process_frame
	if clean:
		for id in game.props.keys():
			game.props[id].free()
		game.props.clear()
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		game.stats[id] = Cards.base_stats()
		t.st = game.stats[id]
		t.use_ai = false
		t.shield_left = 0
		t.rotation = 0.0
		t.turret_angle = 0.0
	put({1: Vector2(60, 60), b: Vector2(1220, 60), c: Vector2(1220, 660)})
	for x in cards:
		Cards.apply(game.stats[1], x)
	await frames(3)


func put(at: Dictionary) -> void:
	for id in at:
		game.tanks[id].snap_to(at[id])
		game.tanks[id].gate_from = at[id]
		game.tanks[id].gate_lock = false


func shoot(from: Vector2, ang: float) -> Node2D:
	_n += 1
	game.rpc_spawn_shot(1, from, ang, 90000 + _n, -1)
	return game.bullet_layer.get_child(-1)


func depth(t: Node2D) -> float:
	var worst := 0.0
	for m in game.live.movers:
		var r: Rect2 = game.live._rect_of(m)
		worst = maxf(worst, t.radius - t.position.distance_to(t.position.clamp(r.position, r.end)))
	return worst


## part: maps | walls | chaos | shots | gates | belts; пусто — всё подряд.
func run(part: String) -> void:
	b = game.BOT_ID
	c = game.BOT_ID - 1
	for p in ["maps", "walls", "chaos", "shots", "gates", "belts"]:
		if part == "" or part == p:
			if p != "maps":
				game.names = {1: "A", b: "B", c: "C"}
				game._start_duel([1, b, c], {1: 0, b: 1, c: 2})
			await call("_test_" + p)
	print("[live] DONE %s fails=%d" % [part, fails])
	get_tree().quit()


func _test_maps() -> void:
	var L: Node2D = game.live
	# --- Карты: симметрия, места появления, проезды у крайних точек
	for i in game.LiveMapScript.MAPS.size():
		var m: Dictionary = game.LiveMapScript.MAPS[i]
		var ids: Array = [1, b, c, c - 1, c - 2, c - 3]
		game.names = {1: "A"}
		var tm := {}
		for k in ids.size():
			tm[ids[k]] = k
		game._start_duel(ids, tm)
		await prep(m["name"], [], false)
		var asym := 0
		var rects: Array = (m["walls"] as Array) + (m.get("belts", []) as Array).map(func(x): return x[0])
		for r in rects:
			var q := Rect2(L.twin(r.position), Vector2.ZERO).expand(L.twin(r.end))
			if not rects.any(func(x): return x.is_equal_approx(q)):
				asym += 1
		for g in L.gates:
			if not L.gates.any(func(x): return x.is_equal_approx(L.twin(g))):
				asym += 1
		for bl in L.belts:
			if L.belt_at(L.twin((bl[0] as Rect2).get_center())) != (Vector2(-1, -1) if m["sym"] == "rot" else Vector2(-1, 1)) * (bl[1] as Vector2) * L.BELT_SPEED:
				asym += 1
		for k in 50:
			for mv in L.movers:
				var p2: Vector2 = L.twin(L.mover_pos(mv, k * 0.37))
				if not L.movers.any(func(x): return L.mover_pos(x, k * 0.37).distance_to(p2) < 0.1):
					asym += 1
		for p in game.props.values():
			if p.kind != "brick" and not game.props.values().any(func(x): return x.kind == p.kind and x.position.distance_to(L.twin(p.position)) < 0.1):
				asym += 1
		check("%s: стороны равны" % m["name"], asym == 0, asym)
		game._host_next_round()
		var sp: Array = game.tanks.values().map(func(t): return t.position)
		var near := INF
		var busy := 0
		for x in sp.size():
			for y in x:
				near = minf(near, (sp[x] as Vector2).distance_to(sp[y]))
			for r in rects + L.reserved():
				if (r as Rect2).grow(20).has_point(sp[x]):
					busy += 1
		check("%s: шестерым есть где появиться" % m["name"], near > 200.0 and busy == 0, "%.0f %d" % [near, busy])
		var tight := INF
		for mv in L.movers:
			var ends: Array = [mv["r"], Rect2((mv["r"] as Rect2).position + mv["to"], (mv["r"] as Rect2).size)]
			for e in ends:
				var inner: Rect2 = game.world_rect.grow(-game.WALL)
				tight = minf(tight, minf(minf(e.position.x - inner.position.x, inner.end.x - e.end.x), minf(e.position.y - inner.position.y, inner.end.y - e.end.y)))
			var sweep: Rect2 = (ends[0] as Rect2).merge(ends[1])
			for w in m["walls"]:
				var gap := Vector2(maxf(maxf(w.position.x - sweep.end.x, sweep.position.x - w.end.x), 0), maxf(maxf(w.position.y - sweep.end.y, sweep.position.y - w.end.y), 0))
				tight = minf(tight, gap.length())
		check("%s: стена не зажимает у препятствий" % m["name"], tight >= 38.0, tight)
		var stuck_prop := 0
		for p in game.props.values():
			for r in L.reserved():
				if p.kind != "brick" and (r as Rect2).has_point(p.position):
					stuck_prop += 1
		check("%s: ящиков хватает и они не на механизмах" % m["name"], stuck_prop == 0 and game.props.values().filter(func(x): return x.kind != "brick").size() >= 8)


func _test_walls() -> void:
	var L: Node2D = game.live
	# --- Движущаяся стена и танк
	await prep("Поршни")
	put({1: Vector2(430, 400)})
	L.clock = 0.0
	var worst := 0.0
	var moved := 0.0
	for i in 60 * 13:
		await get_tree().physics_frame
		worst = maxf(worst, depth(game.tanks[1]))
		moved = maxf(moved, game.tanks[1].position.y)
	check("стена толкает танк, но не въезжает в него", worst < 1.0 and moved > 600.0, "%.2f, y=%.0f" % [worst, moved])
	await prep("Поршни")
	put({1: Vector2(430, 610)})
	game._add_brick_wall(Rect2(400, 640, 60, 40), 20000)
	L.clock = 0.0
	worst = 0.0
	var under := 0
	for i in 60 * 13:
		await get_tree().physics_frame
		if depth(game.tanks[1]) > 1.0:
			under += 1
	check("зажатый танк выскальзывает", under <= 1 and game.world_rect.has_point(game.tanks[1].position), "%d %s" % [under, game.tanks[1].position])


func _test_chaos() -> void:
	# --- Хаос: танки ездят, прыгают и рвутся во все стороны
	for map in ["Поршни", "Цех", "Завод", "Карусель"]:
		await prep(map, [], false)
		var bad := 0
		var inwall := 0
		var deep := 0   # столкнули под стену: допустим миг, пока его не вынесет
		for id in game.tanks:
			game.tanks[id].protect_left = 999.0
		for i in 60 * 25:
			await get_tree().physics_frame
			for id in game.tanks:
				var t: Node2D = game.tanks[id]
				if i % 40 == 0:
					t.push = Vector2.RIGHT.rotated(randf() * TAU) * 1100.0
				if i % 150 == 0:
					t.turret_angle = randf() * TAU
					t._blink()
				if depth(t) > 1.5:
					deep += 1
				if not game.world_rect.grow(-game.WALL - 15).has_point(t.position):
					bad += 1
				var q := PhysicsPointQueryParameters2D.new()
				q.position = t.position
				q.collision_mask = 1
				if not t.get_world_2d().direct_space_state.intersect_point(q, 1).is_empty():
					inwall += 1
		check("%s: 25 с хаоса — не в стене и не за картой" % map, bad == 0 and inwall == 0 and deep <= 3, "%d %d %d" % [bad, inwall, deep])


func _test_shots() -> void:
	var L: Node2D = game.live
	# --- Снаряды и стена
	await prep("Шлюз")
	L.clock = 5.5 / 2.0
	var bl := shoot(Vector2(500, 360), 0.0)
	await frames(30)
	check("снаряд отскакивает от движущейся стены", is_instance_valid(bl) and bl.dir.x < 0.0 and bl.bounces_done == 1)
	var ins := 0
	var outside := 0
	for id in game.tanks:
		game.tanks[id].block_left = 999.0
	for k in 40:
		for j in 10:
			var x := shoot(Vector2(randf_range(450, 610), randf_range(60, 660)), randf() * TAU)
			x.bounces_left = 6
			x.owner_immune = true
		for f in 6:
			await get_tree().physics_frame
			for x in game.bullet_layer.get_children():
				if not x.dead and L.mover_at(x.position, -3.0) >= 0:
					ins += 1
				if not game.world_rect.has_point(x.position):
					outside += 1
	check("400 снарядов: сквозь стену и за карту не проходят", ins == 0 and outside == 0, "%d %d" % [ins, outside])
	await prep("Шлюз", ["phase"])
	L.clock = 5.5 / 2.0
	put({b: Vector2(780, 360)})
	shoot(Vector2(500, 360), 0.0)
	await frames(50)
	check("фазовый снаряд проходит с половиной урона", absf(100.0 - game.tanks[b].hp - 18.5) < 0.1, game.tanks[b].hp)
	await prep("Шлюз", ["sticky"])
	L.clock = 5.5 / 2.0
	shoot(Vector2(500, 360), 0.0)
	await frames(18)
	var bomb: Node2D = game.bombs.values()[0] if game.bombs.size() > 0 else null
	var y0 := bomb.position.y if bomb else 0.0
	var my0: float = L.movers[0]["pos"].y
	await frames(30)
	check("бомба едет вместе со стеной", bomb != null and is_instance_valid(bomb) and absf((bomb.position.y - y0) - (L.movers[0]["pos"].y - my0)) < 2.5 and absf(bomb.position.y - y0) > 20.0)
	await prep("Шлюз", ["ab_wall"])
	L.clock = 0.0
	put({1: Vector2(590, 420)})
	game.tanks[1]._use_ability()
	await frames(4)
	var had: bool = game.temp_walls.size() == 1
	await frames(180)
	check("движущаяся стена ломает «Стену» на пути", had and game.temp_walls.is_empty())


func _test_gates() -> void:
	var L: Node2D = game.live
	# --- Порталы: снаряды
	await prep("Порталы")
	var g: Array = L.gates
	var bl := shoot(g[0] + Vector2(-100, 6), 0.0)
	await frames(16)
	check("снаряд вылетает из парного портала туда же", is_instance_valid(bl) and bl.warps == 1 and bl.dir.x > 0.99 and absf(bl.position.y - g[1].y - 6.0) < 0.5 and bl.position.x > g[1].x, bl.position if is_instance_valid(bl) else "")
	await prep("Порталы")
	put({b: g[1] + Vector2(120, 0)})
	shoot(g[0] + Vector2(-100, 0), 0.0)
	await frames(40)
	check("и попадает во врага за ним", game.tanks[b].hp < 100.0)
	await prep("Порталы")
	game.tanks[b].snap_to(g[0])   # встал в портал «Телепортом»
	await frames(2)
	check("прыжок в портал не уносит дальше", game.tanks[b].position.distance_to(g[0]) < 1.0)
	for a in 8:
		game.tanks[b].hp = 100.0
		shoot(g[0] + Vector2.RIGHT.rotated(TAU * a / 8.0) * 90.0, TAU * a / 8.0 + PI)
		await frames(15)
		if game.tanks[b].hp >= 100.0:
			check("стоящий в портале не прячется от выстрела", false, a)
	check("стоящий в портале не прячется от выстрелов", true)
	put({b: Vector2(1220, 60)})
	bl = shoot(g[0] + Vector2(12, 0), 0.0)
	await frames(6)
	check("выстрел из портала летит наружу", bl.warps == 0 and bl.position.x > g[0].x + 30.0)
	await prep("Порталы", ["homing", "homing"])
	put({b: g[1] + Vector2(150, 90)})
	bl = shoot(g[0] + Vector2(-32, 0), 0.0)
	bl.homing = 6.0
	await frames(60)
	check("самонаведение работает и после портала", game.tanks[b].hp < 100.0)

	# --- Порталы: танки
	await prep("Порталы")
	var t1: Node2D = game.tanks[1]
	put({1: g[0] + Vector2(-60, 0)})
	Input.action_press("move_fwd")
	await frames(40)
	var at: Vector2 = t1.position
	await frames(60)
	Input.action_release("move_fwd")
	check("танк проезжает и едет дальше в ту же сторону", at.distance_to(g[1]) < 100.0 and t1.position.x > at.x + 100.0, "%s → %s" % [at, t1.position])
	put({1: g[0] + Vector2(-130, 0)})
	t1.push = Vector2(1500, 0)
	await frames(30)
	check("на рывке портал не проскочить", t1.position.distance_to(g[1]) < 420.0 and t1.position.x > g[1].x - 25.0, t1.position)
	await prep("Порталы")
	t1 = game.tanks[1]
	game.tanks[b].snap_to(g[1])
	await frames(3)   # физика видит новое место танка со следующего кадра
	put({1: g[0] + Vector2(-19, 0)})
	await frames(3)
	check("выход занят — танк встаёт рядом", t1.position.distance_to(g[1]) < 95.0 and t1.position.distance_to(game.tanks[b].position) >= 35.0, "%s, там %s" % [t1.position, game.tanks[b].position])
	await frames(60)
	check("стоя на месте, назад не проваливается", t1.position.distance_to(g[1]) < 95.0, t1.position)
	await prep("Порталы")
	put({1: g[0] + Vector2(-15, 0), b: g[1] + Vector2(15, 0)})
	await frames(4)
	var d1: float = game.tanks[1].position.distance_to(g[1])
	var d2: float = game.tanks[b].position.distance_to(g[0])
	check("двое навстречу меняются местами", minf(d1, d2) < 95.0 and game.tanks[1].position.distance_to(game.tanks[b].position) >= 35.0, "%.0f %.0f" % [d1, d2])


func _test_belts() -> void:
	var L: Node2D = game.live
	# --- Лента
	await prep("Конвейеры", ["firetrail"])
	var t1: Node2D = game.tanks[1]
	put({1: Vector2(300, 160)})
	await frames(60)
	check("лента везёт танк", absf(t1.position.x - 300.0 - L.BELT_SPEED) < 6.0, t1.position.x)
	await frames(60)
	check("стоя на ленте, огненный след не разжечь", game.clouds.is_empty())
	put({1: Vector2(900, 160)})
	t1.rotation = PI
	Input.action_press("move_fwd")
	await frames(60)
	Input.action_release("move_fwd")
	check("против ленты можно ехать", t1.position.x < 860.0, t1.position.x)
	game.phase = game.Phase.ROUND_END
	var at := t1.position
	await frames(20)
	check("вне боя лента не везёт", t1.position.distance_to(at) < 0.5)
	game.phase = game.Phase.FIGHT
	game.set_world(game.DUEL_RECT, [])
	check("set_world убирает живую карту", not L.on and L.movers.is_empty() and L.belts.is_empty())


func net() -> void:
	while true:
		await get_tree().physics_frame
		if game.live.on and Engine.get_physics_frames() % 3 == 0:
			var s := "[livenet] %.4f r%d" % [Time.get_unix_time_from_system(), game.round_num]
			for m in game.live.movers:
				s += " %.2f,%.2f" % [m["pos"].x, m["pos"].y]
			for x in game.bullet_layer.get_children():
				s += " %s=%.1f,%.1f" % [x.name, x.position.x, x.position.y]
			print(s)
