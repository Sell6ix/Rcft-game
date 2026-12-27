extends Node
## Балансный стенд (только для разработки): `-- --balance[=N]`.
## Два бота дерутся раундами; у A — проверяемая карточка, у B — нет. Печатает % побед A.
## Стороны меняются каждый раунд, чтобы место появления не влияло на результат.
## `--bal-build=a+b/c+d` — набор карточек против набора.
## `--bal-random=N:K[:cls]` — N боёв случайных наборов по K карточек (как их предлагает игра; cls — ещё и класс).
## Каждый бой — строка «[rnd] набор A | набор B | кто победил | секунды»: ищем выбросы, а не средние.
## `--bal-field=N:K:набор,набор…` — каждый набор против N случайных наборов по K карточек.
## `--bal-shard=I/N` — считать только I-ю из N частей списка (несколько процессов сразу).

var game: Node
var configs: Array = []      # [имя, карточки A, карточки B]
var idx := 0
var rounds_per := 40
var a_wins := 0
var b_wins := 0
var draws := 0
var played := 0
var round_time := 0.0
var results: Array = []
var side_wins := [0, 0]      # с --layout=N: равны ли стороны карты
var total_time := 0.0


func start(n: int, only: Array = []) -> void:
	rounds_per = n
	configs.append(["(база)", [], []])
	for c in Cards.CARDS:
		if c.get("race", false) or c.get("arena", false):
			continue  # в дуэли эти карточки ничего не меняют
		configs.append([c["id"], [c["id"]], []])
	for s in Cards.SYNERGIES:
		configs.append([s["id"], s["needs"] + [s["id"]], s["needs"]])
	for c in Cards.CLASSES:
		configs.append([c["id"], [c["id"]], []])
	if not only.is_empty():
		configs = configs.filter(func(c): return only.has(c[0]) or c[0] == "(база)")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bal-shard="):
			var sh := arg.substr(12).split("/")
			var part: Array = []
			for i in configs.size():
				if i % int(sh[1]) == int(sh[0]):
					part.append(configs[i])
			configs = part
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bal-build="):   # наборы друг против друга: --bal-build=glass+magnum/plate+armor,...
			configs = []
			for pair in arg.substr(12).split(","):
				var ab := pair.split("/")
				configs.append([pair, Array(ab[0].split("+")), Array(ab[1].split("+"))])
		if arg.begins_with("--bal-random="):
			var q := arg.substr(13).split(":")
			configs = []
			random_mode = true
			rounds_per = 1
			for i in int(q[0]):
				configs.append(["", "%s:%d" % [q[1], int(q.size() > 2)], "%s:%d" % [q[1], int(q.size() > 2)]])
		if arg.begins_with("--bal-field="):
			var q := arg.substr(12).split(":")
			configs = []
			random_mode = true
			rounds_per = 1
			for b in q[2].split(","):
				for i in int(q[0]):
					configs.append([b, Array(b.split("+")), q[1] + ":0"])
	idx = 0
	# рисовать нечего и некому: так стенд считает заметно быстрее
	game.world.visible = false
	game.killcam.set_process(false)
	_begin_config()


var random_mode := false


## Набор, который мог бы собрать игрок: карточки по одной из предложенных игрой пяти, выбор случайный.
func random_build(k: int, cls := false) -> Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var out: Array = []
	if cls:
		out.append(Cards.class_ids()[rng.randi() % Cards.class_ids().size()])
	while out.size() < k + int(cls):
		var opts: Array = Cards.random_options(5, rng, out, [], Cards.RARE_CHANCE)
		out.append(opts[rng.randi() % opts.size()])
	return out


func _begin_config() -> void:
	a_wins = 0
	b_wins = 0
	draws = 0
	played = 0
	side_wins = [0, 0]
	total_time = 0.0
	for i in [1, 2]:   # случайные наборы собираем перед самым боем: заранее на тысячи боёв — долго
		if configs[idx][i] is String:
			var q: PackedStringArray = configs[idx][i].split(":")
			configs[idx][i] = random_build(int(q[0]), q[1] == "1")
	_next_round()


func _next_round() -> void:
	var cfg: Array = configs[idx]
	var sa := Cards.base_stats()
	var sb := Cards.base_stats()
	for c in cfg[1]:
		Cards.apply(sa, c)
	for c in cfg[2]:
		Cards.apply(sb, c)
	game.stats = {1: sb, game.BOT_ID: sa} if _swapped() else {1: sa, game.BOT_ID: sb}
	game.wins = {0: 0, 1: 0}
	round_time = 0.0
	game._host_next_round()
	game.countdown = 0.05  # отсчёт перед раундом стенду не нужен
	# вагоны классов (Улей) в дуэли
	await get_tree().process_frame
	for id in game.tanks:
		var extra := int(game.stats[id].get("wagon_extra", 0))
		if extra > 0:
			game.tanks[id].set_growth(1.0, extra)


func _physics_process(delta: float) -> void:
	if configs.is_empty() or game.phase != game.Phase.FIGHT:
		return
	round_time += delta
	if round_time > 45.0:
		round_time = -999.0
		on_round(-1)


func _swapped() -> bool:
	return (played + (idx if random_mode else 0)) % 2 == 1


func on_round(winner_team: int) -> void:
	var a_team := 1 if _swapped() else 0
	played += 1
	total_time += maxf(0.0, round_time) if round_time >= 0.0 else 45.0
	if winner_team >= 0:
		# сторона, с которой команда начинала раунд (см. main.rpc_start_round)
		side_wins[(winner_team + game.round_num) % 2] += 1
	if winner_team == a_team:
		a_wins += 1
	elif winner_team >= 0:
		b_wins += 1
	else:
		draws += 1
	if played < rounds_per:
		_next_round()
		return
	var cfg: Array = configs[idx]
	if random_mode:
		print("[rnd] %s | %s | %d | %.1f" % ["+".join(cfg[1]), "+".join(cfg[2]), 0 if a_wins else (1 if b_wins else -1), total_time])
		idx += 1
		if idx >= configs.size():
			print("[balance] DONE")
			get_tree().quit()
		else:
			_begin_config()
		return
	var dec := maxi(1, a_wins + b_wins)
	var pct := 100.0 * a_wins / dec
	results.append([cfg[0], pct])
	if not game.debug_layouts.is_empty():
		print("[balance] карта %s: слева выиграно %d, справа %d, раунд в среднем %.1f с" % [game.debug_layouts, side_wins[0], side_wins[1], total_time / maxf(1.0, played)])
	print(tr("[balance] %-16s A %2d : %2d B  ничьих %2d  → %3d%%") % [cfg[0], a_wins, b_wins, draws, int(pct)])
	idx += 1
	if idx >= configs.size():
		print("[balance] DONE")
		get_tree().quit()
		return
	_begin_config()
