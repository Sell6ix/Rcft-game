extends Node
## Отладка: `--cards-test` — проверяет правила карточек 22.12 (снаряды, способности, Феникс, след, синергии).

const BASE := 37.0
var game: Node
var fails := 0
var _n := 0
var b := 0   # противник
var c := 0   # третий танк


func check(what: String, ok: bool, info: Variant = "") -> void:
	print("[cards] %s %s %s" % ["OK  " if ok else "FAIL", what, info])
	if not ok:
		fails += 1


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Чистый раунд без стен и ящиков, танки стоят по углам, карточки — у танка 1.
func prep(cards: Array, bcards: Array = []) -> void:
	game._host_next_round()
	Cards.mutator = ""
	game.countdown = 0.05
	while game.phase != game.Phase.FIGHT:
		await get_tree().process_frame
	game.set_world(game.DUEL_RECT, [])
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
		t.position = {1: Vector2(200, 360), b: Vector2(700, 360), c: Vector2(1180, 80)}[id]
	for x in cards:
		Cards.apply(game.stats[1], x)
	for x in bcards:
		Cards.apply(game.stats[b], x)
	for id in game.tanks:
		game.tanks[id].hp = float(game.stats[id]["max_hp"])
	await get_tree().physics_frame
	await get_tree().physics_frame


func shoot(from: Vector2, ang: float, owner: int = 1) -> Node2D:
	_n += 1
	game.rpc_spawn_shot(owner, from, ang, 90000 + _n, -1) if owner == 1 else _bot_shot(owner, from, ang)
	return game.bullet_layer.get_child(-1)


func _bot_shot(owner: int, from: Vector2, ang: float) -> void:
	game.rpc_spawn_shot(owner, from, ang, 90000 + _n, -1)


func brick(r: Rect2) -> void:
	game._add_brick_wall(r, game.BRICK_BASE + game.props.size())


func run() -> void:
	game.live_maps = false
	b = game.BOT_ID
	c = game.BOT_ID - 1
	game.names = {1: "A", b: "B", c: "C"}
	game._start_duel([1, b, c], {1: 0, b: 1, c: 2})
	var t1: Node2D

	# --- Тексты помещаются на карточке и не мельчают до нечитаемых
	var small: Array = []
	var cb := preload("res://scripts/card_button.gd")
	for lang in ["ru", "en"]:
		TranslationServer.set_locale(lang)
		for card in Cards.CARDS + Cards.SYNERGIES + Cards.CLASSES + Cards.POLY_CLASSES:
			var title := tr(str(card["name"]))
			if cb.fit_size([title], 200.0, 16) < 14 or cb.fit_size(tr(str(card["desc"])).split("\n"), 196.0, 14) < 12:
				small.append(title)
	TranslationServer.set_locale("ru")
	check("тексты карточек помещаются", small.is_empty(), small)

	# --- Фазовый снаряд
	await prep(["phase"])
	brick(Rect2(400, 300, 40, 120))
	await get_tree().physics_frame
	shoot(Vector2(250, 360), 0.0)
	await wait(1.2)
	check("фазовый снаряд бьёт сквозь стену", game.tanks[b].hp < 100.0, game.tanks[b].hp)
	await prep(["phase"])
	brick(Rect2(400, 300, 40, 120))
	brick(Rect2(520, 300, 40, 120))
	await get_tree().physics_frame
	shoot(Vector2(250, 360), 0.0)
	await wait(1.2)
	check("вторая стена его останавливает", game.tanks[b].hp == 100.0)
	await prep(["phase"])
	var out := false
	for i in 12:
		shoot(Vector2(640, 200), TAU * i / 12.0 + 0.1)
	for k in 100:
		await get_tree().physics_frame
		for bl in game.bullet_layer.get_children():
			if bl.get_script() == game.BulletScript and not game.world_rect.has_point(bl.position):
				out = true
	check("за край карты не вылетает", not out)

	# --- Липкая бомба
	await prep(["sticky"])
	shoot(Vector2(600, 360), 0.0)
	await wait(0.4)
	check("бомба прилипла, сразу 30%", game.bombs.size() == 1 and absf(100.0 - game.tanks[b].hp - BASE * 0.3) < 0.1)
	game.tanks[b].position += Vector2(0, 120)
	await wait(1.2)
	check("едет с танком и взрывается, всего ×1.4", game.bombs.is_empty() and absf(100.0 - game.tanks[b].hp - BASE * 1.4) < 0.1, 100.0 - game.tanks[b].hp)
	await prep(["sticky"])
	game.tanks[b].shield_left = 1
	shoot(Vector2(600, 360), 0.0)
	await wait(1.6)
	check("щит не даёт бомбе прилипнуть", game.tanks[b].hp == 100.0 and game.tanks[b].shield_left == 0)
	await prep(["sticky"])
	brick(Rect2(645, 300, 20, 120))
	await get_tree().physics_frame
	shoot(Vector2(560, 360), 0.0)
	await wait(1.6)
	check("бомба на стене бьёт рядом", absf(100.0 - game.tanks[b].hp - BASE * 1.1) < 0.1, 100.0 - game.tanks[b].hp)

	# --- Последний патрон и Заряд (через настоящую кнопку огня)
	await prep(["lastshot"])
	t1 = game.tanks[1]
	game.pad_aiming = true
	var seen := {}
	Input.action_press("fire")
	for k in 90:
		await get_tree().physics_frame
		for bl in game.bullet_layer.get_children():
			if String(bl.name).begins_with("B_1_"):
				seen[String(bl.name)] = bl.damage
	Input.action_release("fire")
	var dm: Array = seen.values()
	check("последний патрон ×2.5", dm.size() >= 3 and dm[0] == BASE and dm[1] == BASE and absf(dm[2] - BASE * 2.5) < 0.1, dm)
	await prep(["charge"])
	seen = {}
	Input.action_press("fire")
	for k in 70:
		await get_tree().physics_frame
		for bl in game.bullet_layer.get_children():
			if String(bl.name).begins_with("B_1_"):
				seen[String(bl.name)] = bl.damage
	Input.action_release("fire")
	await get_tree().physics_frame
	check("удержание стреляет полным зарядом", seen.size() == 1 and absf(seen.values()[0] - BASE * 2.5) < 0.1, seen.values())
	await prep(["charge"])
	seen = {}
	Input.action_press("fire")
	for k in 3:
		await get_tree().physics_frame
	Input.action_release("fire")
	for k in 4:
		await get_tree().physics_frame
	for bl in game.bullet_layer.get_children():
		if String(bl.name).begins_with("B_1_"):
			seen[String(bl.name)] = bl.damage
	check("клик стреляет обычным", seen.size() == 1 and seen.values()[0] < BASE * 1.25, seen.values())

	# --- Отражатель
	await prep([], ["ab_mirror"])
	game.tanks[b]._use_ability()
	shoot(Vector2(560, 360), 0.0)
	await wait(1.6)
	check("отражатель возвращает снаряд стрелку", game.tanks[b].hp == 100.0 and absf(100.0 - game.tanks[1].hp - BASE) < 0.1, game.tanks[1].hp)

	# --- Мина
	await prep(["ab_mine"])
	t1 = game.tanks[1]
	t1.position = Vector2(500, 360)
	t1._use_ability()
	check("за кормой ряд из трёх мин", game.mines.size() == 3 and game.mines.values().all(func(m): return m.position.x < t1.position.x), game.mines.size())
	t1.position = Vector2(200, 600)
	var enemy_mine: Node2D = game.mines.values()[1]
	enemy_mine.owner_id = b   # для этого экрана ряд как бы чужой
	enemy_mine.set_process(false)
	enemy_mine.age = 5.0
	var far_a: float = enemy_mine._visibility()
	t1.position = enemy_mine.position + Vector2(80, 0)
	check("чужая мина: издали едва видна, вблизи ясно", far_a < 0.3 and enemy_mine._visibility() == 1.0, far_a)
	enemy_mine.owner_id = 1
	enemy_mine.set_process(true)
	t1.position = Vector2(200, 600)
	await wait(0.8)
	game.tanks[b].position = Vector2(540, 400)
	for k in 60:
		game.tanks[b].position.x -= 3.0
		await get_tree().physics_frame
	check("проехал сквозь ряд — подорвался на одной", absf(100.0 - game.tanks[b].hp - game.MINE_DAMAGE) < 0.1, 100.0 - game.tanks[b].hp)
	var outside := 0
	for spot in [Vector2(40, 40), Vector2(1240, 680), Vector2(640, 40), Vector2(40, 360)]:
		for k in 8:
			t1.position = spot
			t1.rotation = TAU * k / 8.0
			t1.ability_cd = 0.0
			await get_tree().physics_frame
			t1._use_ability()
			outside += game.mines.values().filter(func(m): return not game.world_rect.has_point(m.position)).size()
	check("мины не вылетают за карту, не больше 6 на танк", outside == 0 and game.mines.size() <= game.MINE_MAX, "%d за картой, %d мин" % [outside, game.mines.size()])

	# --- Стена
	await prep(["ab_wall"], [])
	game.tanks[1]._use_ability()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var bl2 := shoot(Vector2(600, 360), PI, b)
	await wait(0.8)
	check("снаряд отскакивает от стены", game.tanks[1].hp == 100.0 and is_instance_valid(bl2) and bl2.dir.x > 0.0 and game.temp_walls.size() == 1)
	await wait(6.0)
	check("стена исчезает через 6 с", game.temp_walls.is_empty() and game.props.is_empty())
	game.tanks[1].ability_cd = 0.0
	game.tanks[1]._use_ability()
	game._host_next_round()
	check("новый раунд убирает стену", game.temp_walls.is_empty() and not game.props.keys().any(func(k): return k > game.TEMP_WALL_BASE))

	# --- Телепорт
	await prep(["ab_blink"])
	brick(Rect2(300, 280, 40, 160))
	await get_tree().physics_frame
	game.tanks[1]._use_ability()
	check("телепорт сквозь стену", game.tanks[1].position.x > 360.0, game.tanks[1].position)
	for r in [Rect2(300, 150, 60, 420), Rect2(600, 100, 200, 60), Rect2(900, 300, 80, 300)]:
		brick(r)
	await get_tree().physics_frame
	var bad := 0
	for k in 300:
		var t: Node2D = game.tanks[1]
		t.turret_angle = randf() * TAU
		t.ability_cd = 0.0
		var was: Vector2 = t.position
		t._blink()
		if t.position != was and not game.spot_free(t.position, t.radius, t.get_rid()):
			bad += 1
		if k % 10 == 0:
			await get_tree().physics_frame
	check("300 прыжков: ни разу в стену или за карту", bad == 0, bad)

	# --- Феникс
	await prep([], ["phoenix"])
	game.tanks[c].position = Vector2(1180, 80)
	check("феникс: −50 здоровья", game.tanks[b].hp == 50.0)
	game.host_poison(b, 1, 60.0)
	game.host_damage(b, 999.0, 1)
	check("оживает с 50% здоровья, раунд идёт, яд сброшен", not game.tanks[b].dead and absf(game.tanks[b].hp - 25.0) < 0.1 and game.phase == game.Phase.FIGHT and game._poisons.is_empty())
	game.host_damage(b, 999.0, 1)
	check("защита сразу после оживления", not game.tanks[b].dead)
	await wait(1.7)
	game.host_damage(b, 999.0, 1)
	check("второй раз гибнет", game.tanks[b].dead)
	await prep([], ["phoenix"])
	game.host_damage(c, 999.0, 1)
	game.host_damage(b, 999.0, 1)
	await wait(0.3)
	check("последний враг: раунд не закончен до гибели", game.phase == game.Phase.FIGHT and game.tanks[b].phoenix_used)
	game.tanks[b].reset_state(game.stats[b], Vector2(700, 360), 0.0)
	check("новая жизнь — «Феникс» снова готов", not game.tanks[b].phoenix_used)
	# отчего бы танк ни погиб: огонь, яд, зона (урон от самого себя), мина или взрыв, свой рикошет
	for how in ["огонь", "яд", "зона", "взрыв", "свой снаряд", "после конца раунда"]:
		await prep([], ["phoenix"])
		var t: Node2D = game.tanks[b]
		t.hp = 5.0
		match how:
			"огонь": game.host_ignite(b, 1, 40.0, 3.0)
			"яд": game.host_poison(b, 1, 60.0)
			"зона": game.host_damage(b, 12.0, b, true)
			"взрыв": game.host_explosion(t.position + Vector2(10, 0), 1, 55.0, 90.0, 0)
			"свой снаряд": game.host_damage(b, 37.0, b)
			"после конца раунда":
				game.phase = game.Phase.ROUND_END
				game.host_damage(b, 37.0, 1)
				game.phase = game.Phase.FIGHT
		await wait(0.8)
		check("феникс: " + how, t.phoenix_used and not t.dead and absf(t.hp - 25.0) < 0.1, t.hp)
	await prep([], ["phoenix"])
	game.tanks[1].position = Vector2(640, 360)
	game.host_damage(b, 999.0, 1)
	await wait(0.3)
	check("врага рядом отбрасывает", game.tanks[1].position.x < 600.0, game.tanks[1].position.x)
	var pb: Node2D = game.tanks[b]
	shoot(pb.position, 0.0, b)
	check("выстрел сокращает защиту", pb.protect_left <= 0.5 and pb.protect_left > 0.3, pb.protect_left)

	# --- Предел мгновенного урона
	await prep([])
	game.tanks[1].ammo = 0
	game.tanks[1].reload_left = 5.0
	game.host_damage(b, 300.0, 1)
	check("целый танк выдерживает любой выстрел", not game.tanks[b].dead and absf(game.tanks[b].hp - 25.0) < 0.1, game.tanks[b].hp)
	check("стрелку сразу полный магазин", game.tanks[1].ammo == int(game.stats[1]["ammo"]) and game.tanks[1].reload_left <= 0.0)
	game.host_damage(b, 300.0, 1)
	check("остаток залпа тоже не добивает", not game.tanks[b].dead)
	await wait(0.5)
	game.host_damage(b, 30.0, 1)
	check("следующий выстрел добивает", game.tanks[b].dead)

	# --- Огненный след
	await prep(["firetrail"])
	game.tanks[1].position = Vector2(100, 600)
	Input.action_press("move_fwd")
	await wait(2.2)
	var fires: int = game.clouds.values().filter(func(x): return x.fire).size()
	Input.action_release("move_fwd")
	check("за разогнавшимся танком огонь", fires >= 4, fires)
	# кнопки двигают все танки без ИИ, поэтому расставляем заново
	var spots: Array = game.clouds.values().map(func(x): return x.position)
	game.tanks[1].position = spots[-4]
	game.tanks[b].position = spots[-1]
	await wait(1.4)   # огонь считается раз в полсекунды: поджог в один счёт, урон в следующий, за 1 с можно не успеть
	check("огонь жжёт врага, но не хозяина", game.tanks[b].hp < 100.0 and game.tanks[1].hp == 100.0, [game.tanks[b].hp, game.tanks[1].hp, game.tanks[b].protect_left, game.tanks[b].position, spots, game.clouds.values().map(func(x): return x.position)])
	await wait(2.5)
	check("след гаснет", game.clouds.is_empty())

	# --- Токсичный взрыв
	await prep(["poison", "fire", "syn_toxblast"])
	game.stats[b]["max_hp"] = 400.0
	game.tanks[b].hp = 400.0
	game.tanks[c].position = game.tanks[b].position + Vector2(90, 0)
	shoot(Vector2(600, 360), 0.0)
	await wait(0.3)
	var c0: float = game.tanks[c].hp
	var pend: float = game.tanks[b].poison_pending
	var h0: float = game.tanks[b].hp
	shoot(Vector2(600, 360), 0.0)
	await wait(0.2)
	check("первое попадание не взрывает", c0 == 100.0 and pend > 40.0)
	check("второе подрывает яд", h0 - game.tanks[b].hp > pend * 0.75 and game.tanks[c].hp < 100.0, "%.0f / сосед %.0f" % [h0 - game.tanks[b].hp, 100.0 - game.tanks[c].hp])

	# --- Осколки льда
	await prep(["frost", "heavy", "syn_shatter"])
	var d: float = game.stats[1]["damage"]
	game.stats[b]["max_hp"] = 400.0
	game.tanks[b].hp = 400.0
	shoot(Vector2(600, 360), 0.0)
	await wait(0.3)
	check("незамедленная цель — обычный урон", absf(400.0 - game.tanks[b].hp - d) < 0.1)
	shoot(Vector2(600, 360), 0.0)
	await wait(0.22)
	var sh: int = game.bullet_layer.get_children().filter(func(x): return String(x.name).begins_with("S_")).size()
	check("замедленная +30% и 5 льдинок", absf(400.0 - game.tanks[b].hp - d * 2.3) < 0.1 and sh == 5, sh)
	await _football()
	print("[cards] DONE fails=%d" % fails)
	get_tree().quit()


## «Футбол»: от стен снаряды не отскакивают, карточки на рикошет усиливают удар по мячу.
func _football() -> void:
	var cb := preload("res://scripts/card_button.gd")
	var bad: Array = []
	Cards.football = true
	for card in Cards.CARDS + Cards.SYNERGIES:
		var id := str(card["id"])
		var s := Cards.base_stats()
		Cards.apply(s, id)
		var pct := roundi((Cards.kick_mult(s) - 1.0) * 100.0)
		var text := Cards.desc(id)
		if (pct > 0) != text.contains("+%d%% к удару" % pct) or text.contains("рикош") and id != "sticky" or text.contains("отск"):
			bad.append(id)
		for lang in ["ru", "en"]:
			TranslationServer.set_locale(lang)
			if cb.fit_size(tr(text).split("\n"), 196.0, 14) < 12 or lang == "en" and Cards.FOOTBALL_DESC.has(id) and tr(text) == text:
				bad.append(id + " " + lang)
		TranslationServer.set_locale("ru")
	check("футбол: на карточках верные проценты, про рикошеты ни слова", bad.is_empty(), bad)
	game._start_bot_football()
	check("обычные карточки остались прежними", not Cards.FOOTBALL_DESC.has("twin") and Cards.football)
	var kicks: Array = []
	for card in ["", "bouncer"]:
		game.countdown = 0.05
		while game.phase != game.Phase.FIGHT:
			await get_tree().process_frame
		var f: Node2D = game.football
		for id in game.tanks:
			game.tanks[id].use_ai = false
			game.tanks[id].position = Vector2(500.0 + absf(id) * 60.0, 800.0)
		if card != "":
			Cards.apply(game.stats[1], card)
		f.bpos = f.FIELD.get_center()
		f.bvel = Vector2.ZERO
		shoot(f.bpos - Vector2(120, 0), 0.0)
		for i in 40:
			await get_tree().physics_frame
			if f.bvel.x > 0.0:
				break
		kicks.append(f.bvel.x)
	check("футбол: «Попрыгунчик» бьёт по мячу сильнее в 1,5 раза", kicks[0] > 0.0 and absf(kicks[1] / kicks[0] - 1.5) < 0.12, kicks)
	var b0: Node2D = shoot(Vector2(300, 90), -PI / 2.0)
	for i in 30:
		await get_tree().physics_frame
	check("футбол: снаряд у стены исчезает", not is_instance_valid(b0) or b0.is_queued_for_deletion())
	game.begin_mode("duel", [1], {1: "A"})
	check("после футбола описания обычные", Cards.desc("rubber") == "+2 рикошета")


## `--cards-demo` — сцена для скриншота: отражатель, стена, бомба, заряд, феникс, огненный след.
func demo() -> void:
	game.live_maps = false
	b = game.BOT_ID
	c = game.BOT_ID - 1
	game.names = {1: "Ivan", b: "Бот", c: "Бот 2"}
	game._start_duel([1, b, c], {1: 0, b: 1, c: 2})
	await prep(["ab_wall", "phoenix", "lastshot", "phase"], ["phoenix"])
	game.tanks[1].position = Vector2(400, 300)
	game.tanks[b].position = Vector2(700, 300)
	game.tanks[c].position = Vector2(560, 480)
	game.tanks[1]._use_ability()
	game.tanks[b].reflect_left = 9.0
	game.tanks[b].turret_angle = PI
	game.tanks[c].st["charge"] = 1.5
	for i in 6:
		game.rpc_cloud("F_d%d" % i, c, Vector2(520 - i * 28, 480), "", true)
	var bl := shoot(Vector2(520, 380), 0.0)
	bl.set_physics_process(false)
	bl.power = 2.5
	game.host_bomb(Vector2(414, 288), b, 1.0, 1)
	await wait(0.25)
	game.tanks[c].charge = 0.7
	game.tanks[c].set_physics_process(false)
	game.tanks[c].queue_redraw()
