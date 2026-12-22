extends Node
## Отладка: `--bots-test` — как боты разной сложности объезжают облака, огонь и мины и пользуются «Телепортом».
## Быстро и в игровом времени: `godot --headless --fixed-fps 10 -- --bots-test --time-scale=1`.

const TRIES := 40
var game: Node
var fails := 0
var b := 0
var c := 0


func check(what: String, ok: bool, info: Variant = "") -> void:
	print("[bots] %s %s %s" % ["OK  " if ok else "FAIL", what, info])
	if not ok:
		fails += 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Пустая карта: бот b слева смотрит вправо, танк 1 — в дальнем углу и не стреляет.
func prep(sk: int, card: String = "") -> Node2D:
	game.bot_skill = sk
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
		t.use_ai = id == b
		t.shield_left = 0
		t.rotation = 0.0
		t.turret_angle = 0.0
		t.ammo = 0
		t.reload_left = 9999.0   # стрельба мешала бы замерам
		t.position = {1: Vector2(1200, 640), b: Vector2(300, 360), c: Vector2(1200, 80)}[id]
	if card != "":
		Cards.apply(game.stats[b], card)
	for id in game.tanks:
		game.tanks[id].hp = float(game.stats[id]["max_hp"])
	await ticks(2)
	return game.tanks[b]


func go(t: Node2D, to: Vector2) -> void:
	t._ai_goal = to
	t._ai_goal_timer = 99.0


func mine(owner: int, pos: Vector2, i: int) -> void:
	var m: Node2D = game.MineScript.new()
	m.game = game
	m.name = "M_T%d_%d" % [randi(), i]
	m.owner_id = owner
	m.position = pos
	m.age = 5.0
	game.cloud_layer.add_child(m)
	game.mines[String(m.name)] = m


## Сколько здоровья в среднем теряет бот на пути через опасное место.
func hurt(sk: int, kind: String) -> float:
	var sum := 0.0
	for i in TRIES:
		var t: Node2D = await prep(sk)
		go(t, Vector2(900, 360))
		match kind:
			"mine": mine(1, Vector2(480, 360 + randf_range(-15, 15)), i)
			"cloud":
				game.stats[1]["cloud"] = 12.0
				game.rpc_cloud("C_t%d_%d" % [sk, i], 1, t.position + Vector2(10, 0), "")
			"cloud_ahead":
				game.stats[1]["cloud"] = 12.0
				game.rpc_cloud("C_t%d_%d" % [sk, i], 1, Vector2(480, 360 + randf_range(-15, 15)), "")
			"fire":
				for k in 6:
					game.rpc_cloud("F_t%d_%d_%d" % [sk, i, k], 1, Vector2(430, 290 + k * 28), "", true)
		await ticks(180)
		sum += 100.0 - t.hp
	return sum / TRIES


func run() -> void:
	b = game.BOT_ID
	c = game.BOT_ID - 1
	game.names = {1: "A", b: "B", c: "C"}
	game._start_duel([1, b, c], {1: 0, b: 1, c: 2})
	for kind in ["cloud", "cloud_ahead", "mine", "fire"]:
		var h: Array = []
		for sk in 3:
			h.append(await hurt(sk, kind))
		check("%s: чем сложнее бот, тем меньше урона" % kind, h[2] < h[0] and h[1] <= h[0] + 1.0 and h[2] <= h[1] + 1.0, "лёгкие %.1f, обычные %.1f, сложные %.1f" % h)

	# --- Свои облака и мины не мешают
	var t: Node2D = await prep(2)
	game.stats[b]["cloud"] = 12.0
	game.rpc_cloud("C_own", b, Vector2(480, 360), "")
	mine(b, Vector2(600, 360), 0)
	await ticks(40)
	check("свои облака и мины бот не объезжает", t._ai_sense.spots.is_empty())

	# --- Цель у самой мины: бот не кружит вечно
	t = await prep(2)
	mine(1, Vector2(600, 360), 0)
	go(t, Vector2(600, 360))
	var n := 0
	while not game.mines.is_empty() and n < 900:
		await ticks(10)
		n += 10
		if t.position.distance_to(t._ai_goal) > 30.0:
			t._ai_goal_timer = 99.0
	check("цель у мины: доезжает, а не кружит", game.mines.is_empty(), "%.1f с" % (n / 60.0))

	# --- «Телепорт»: уход от снаряда
	var got: Array = []
	for sk in 3:
		var hits := 0
		for i in TRIES:
			t = await prep(sk, "ab_blink")
			go(t, t.position + Vector2(400, 0))
			game.rpc_spawn_shot(1, t.position + Vector2(300, 0), PI, 91000 + sk * 100 + i, -1)
			await ticks(60)
			if t.hp < 100.0:
				hits += 1
		got.append(100.0 * hits / TRIES)
	check("телепорт: сложный бот уходит от снаряда чаще лёгкого", got[2] < got[0], "попали: лёгкие %d%%, обычные %d%%, сложные %d%%" % got)

	# --- «Телепорт» не заносит в стену, облако или мину
	t = await prep(2, "ab_blink")
	t.use_ai = false
	game.stats[1]["cloud"] = 12.0
	for r in [Rect2(300, 150, 60, 420), Rect2(600, 100, 200, 60)]:
		game._add_brick_wall(r, game.BRICK_BASE + game.props.size())
	await ticks(2)
	var bad := 0
	var jumps := 0
	for k in 200:
		t.position = Vector2(randf_range(100, 1180), randf_range(100, 620))
		if not game.spot_free(t.position, t.radius, t.get_rid()):
			continue
		game._clear_clouds()
		for j in 4:
			game.rpc_cloud("C_b%d_%d" % [k, j], 1, t.position + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(60, 240), "")
		for j in 4:
			t._ai_sense.update(0.12)
		for why in ["dodge", "hide", "strike"]:
			var p: Vector2 = t._ai_sense._pick(why, game.tanks[1])
			if p != Vector2.INF:
				jumps += 1
				if not game.spot_free(p, t.radius, t.get_rid()) or t._ai_sense.inside(p):
					bad += 1
	check("телепорт не заносит в стену или облако", bad == 0 and jumps > 100, "%d прыжков, плохих %d" % [jumps, bad])
	print("[bots] DONE fails=%d" % fails)
	get_tree().quit()
