extends Node
## Стенд классов «Арены» (только для разработки): `-- --class-lab=N[:K][:класс,класс]`.
## Два бота одного уровня дерутся на настоящей карте «Арены», каждый класс с каждым по N боёв; сверх класса — по K случайных
## карточек (по умолчанию 3). Таран работает только на арене, поэтому стенд дуэлей (balance.gd) его не видит.
## `--lab-shard=I/N` — часть пар. `--lab-boost` — таран разгоняется перед ударом, как человек.
## Строка: [clab] A B победы_A победы_B ничьи секунд; [cdeath] — сколько урона корпусом пришлось на гибель от тарана.

const TIMEOUT := 60.0
var game: Node
var pairs: Array = []
var per := 20
var cards := 3
var idx := 0
var played := 0
var wins := [0, 0]
var timeouts := 0
var length := 0.0
var clock := 0.0
var fighting := false
var boost := false
var ram_part := [0.0, 0]      # доля урона корпусом в победах тарана


func start(n: int, k: int, only: Array) -> void:
	per = n
	cards = k
	boost = OS.get_cmdline_user_args().has("--lab-boost")
	var all: Array = Cards.class_ids() + [""]
	var shard := [0, 1]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lab-shard="):
			shard = Array(arg.substr(12).split("/")).map(func(v): return int(v))
	var list: Array = []
	for i in all.size():
		for j in range(i + 1, all.size()):
			if only.is_empty() or only.has(all[i]) or only.has(all[j]):
				list.append([all[i], all[j]])
	for i in list.size():
		if i % shard[1] == shard[0]:
			pairs.append(list[i])
	game.world.visible = false
	game.arena.lab = self
	game.arena.rounds_mode = false
	game.arena.host_start([1], "ffa", 1)
	await get_tree().create_timer(0.5).timeout
	game.phase = game.Phase.FIGHT
	_next()


func _next() -> void:
	if idx >= pairs.size():
		return
	var arena: Node = game.arena
	arena._respawn_at.clear()
	for b in game.bullet_layer.get_children():
		b.queue_free()
	var spot: Vector2 = arena.find_spawn()
	for k in 2:
		var id: int = [1, game.BOT_ID + 1][k]
		var s: Dictionary = Cards.base_stats()
		var own: Array = []
		if pairs[idx][k if played % 2 == 0 else 1 - k] != "":
			own.append(pairs[idx][k if played % 2 == 0 else 1 - k])
		var fixed: int = own.size()
		while own.size() < cards + fixed:
			var opts: Array = Cards.random_options(5, arena.rng, own, [], 0.0).filter(func(c): return not c.begins_with("syn_"))
			own.append(opts[arena.rng.randi() % opts.size()])
		for c in own:
			Cards.apply(s, c)
		game.stats[id] = s
		game.cards_taken[id] = own
		arena.level[id] = 5
		arena.xp[id] = 8
		var t: Node2D = game.tanks[id]
		t.st = s
		t.set_growth(1.0 + own.size() * 0.05, mini(own.size() + int(s["wagon_extra"]), 6 + int(s["wagon_cap"])))
		arena.rpc_arena_respawn(id, spot if k == 0 else arena._near_free_point(spot + Vector2(420, 0).rotated(randf() * TAU)), false)
		t.protect_left = 0.0
		t.stamina = 2.0
	dealt = {}
	first = -1.0
	clock = 0.0
	fighting = true


var dealt := {}


## Первое касание: дальше считаем, чем кончился ближний бой.
var touch := [0.0, 0, 0, 0]    # секунд до конца, боёв с касанием, побед тарана, ударов
var first := -1.0


func on_ram(id: int, dmg: float) -> void:
	if first < 0.0:
		first = clock
	touch[3] += 1
	dealt[id] = float(dealt.get(id, 0.0)) + dmg


func on_death(victim: int) -> void:
	if not fighting:
		return
	var win: int = game.BOT_ID + 1 if victim == 1 else 1
	if first >= 0.0:
		touch[0] += clock - first
		touch[1] += 1
		touch[2] += 1 if str(game.stats[win].get("class", "")) == "cls_ram" else 0
	if dealt.has(win):
		ram_part[0] += minf(1.0, float(dealt[win]) / float(game.stats[victim]["max_hp"]))
		ram_part[1] += 1
	_done(1 if victim == 1 else 0)


func _physics_process(delta: float) -> void:
	if not fighting:
		return
	game.arena.time_left = 9999.0
	game.arena.orbs_node.orbs.clear()
	clock += delta
	if clock > TIMEOUT:
		timeouts += 1
		_done(-1)


func _done(side: int) -> void:
	fighting = false
	length += clock
	if side >= 0:
		wins[side if played % 2 == 0 else 1 - side] += 1
	played += 1
	if played >= per:
		print("[clab] %s %s %d %d %d %.1f таран %.2f касание: боёв %d побед %d%% за %.1f с ударов %.1f" % [pairs[idx][0], pairs[idx][1] if pairs[idx][1] != "" else "-", wins[0], wins[1], timeouts, length / per, ram_part[0] / maxi(1, ram_part[1]), touch[1], 100 * touch[2] / maxi(1, touch[1]), touch[0] / maxi(1, touch[1]), float(touch[3]) / maxi(1, touch[1])])
		idx += 1
		played = 0
		wins = [0, 0]
		timeouts = 0
		length = 0.0
		ram_part = [0.0, 0]
		touch = [0.0, 0, 0, 0]
		if idx >= pairs.size():
			print("[clab] DONE")
			get_tree().quit()
			return
	get_tree().create_timer(0.1).timeout.connect(_next)
