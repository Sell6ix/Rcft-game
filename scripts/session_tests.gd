extends Node
## Проверка (--session-test=файл.json:режим[,режим…]): запускает режимы подряд в одной игре, каждый
## несколько секунд играет ботами с карточками, а перед следующим снимает «слепок» всего состояния.
## Слепки из свежей игры и из игры после других режимов сравнивают скрипты diff_solo.py и diff_net.py
## (папка проекта rcft_tools/session, не в репозитории). Сеть: хост net=режимы, гости watch=файл.json.

var game: Node


func _snap() -> Dictionary:
	var out := {}
	var objs := {"main": game, "arena": game.arena, "siege": game.arena.siege, "poly": game.arena.poly, "race": game.race,
		"football": game.football, "hill": game.hill, "cannon": game.cannon, "live": game.live, "zone": game.zone,
		"rules": game.rules, "killcam": game.killcam, "tour": game.tour, "recap": game.recap, "camera": game.camera,
		"emotes": game.emotes, "pings": game.pings, "scoreboard": game.scoreboard}
	for k in objs:
		var o: Object = objs[k]
		if o == null:
			continue
		for p in o.get_property_list():
			if not (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
				if not (o is Node2D or o is Control) or not p["name"] in ["position", "visible", "zoom", "modulate", "rotation", "offset", "scale"]:
					continue
			var v: Variant = o.get(p["name"])
			if typeof(v) in [TYPE_OBJECT, TYPE_CALLABLE] or v == null and int(p["type"]) == TYPE_OBJECT:
				continue
			out["%s.%s" % [k, p["name"]]] = str(v).left(300)
	var scr: GDScript = load("res://scripts/cards.gd")
	for p in scr.get_script_property_list():
		out["Cards." + p["name"]] = str(scr.get(p["name"])).left(200)
	out["Engine.time_scale"] = str(Engine.time_scale)
	out["paused"] = str(get_tree().paused)
	_walk(game.ui, "ui", out)
	for id in game.stats:
		for s in game.stats[id]:
			out["stats[%s].%s" % ["я" if id == multiplayer.get_unique_id() else "бот", s]] = str(game.stats[id][s])
	for id in game.tanks:
		var t: Node = game.tanks[id]
		for p in t.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE or p["name"] in ["scale", "modulate", "visible"]:
				var v: Variant = t.get(p["name"])
				if not typeof(v) in [TYPE_OBJECT, TYPE_CALLABLE]:
					out["tank[%s].%s" % ["я" if id == multiplayer.get_unique_id() else "бот", p["name"]]] = str(v).left(120)
	for c in game.world.get_children():
		out["world:" + str(c.name).rstrip("0123456789@")] = "vis=%s kids=%d" % [c.get("visible"), c.get_child_count()]
	return out


func _walk(n: Node, path: String, out: Dictionary) -> void:
	if not (n is CanvasItem) or not n.visible:
		return
	out[path] = n.get_class() + (":" + n.text.left(60) if n is Label or n is Button else "")
	for i in n.get_child_count():
		_walk(n.get_child(i), "%s/%d" % [path, i], out)


## Сетевой вариант. Хост (net=режимы) ведёт гостей по режимам через лобби, как живая компания;
## каждый гость (watch) сам снимает слепок в начале каждого режима.
func host_net(list: Array) -> void:
	while game.multiplayer.get_peers().size() < 2 or game.names.size() < 3:
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(1.0).timeout
	for n in list.size():
		print("[session] режим ", list[n])
		game.lobby_mode = list[n]
		game.call(game.MENU_MODES[list[n]][5])
		await get_tree().create_timer(1.0).timeout
		game.countdown = minf(game.countdown, 0.5)
		await get_tree().create_timer(2.0).timeout
		for id in game.players.duplicate():
			if game.stats.has(id):
				for c in Cards.random_options(4, game.rng, [], game.card_pool_for(id)):
					if game.mode == "arena":
						game.arena.rpc_arena_card.rpc(id, c)
					else:
						game.rpc_card_applied.rpc(id, c)
		await get_tree().create_timer(8.0).timeout
		if not game.cannon.on:
			for id in game.players.duplicate():
				if id > 1 and game.tanks.has(id):
					game.host_damage(id, 99999.0, 1)
		await get_tree().create_timer(randf_range(0.3, 3.0)).timeout
		if n < list.size() - 1:
			game.host_back_to_lobby()
			await get_tree().create_timer(1.0).timeout
	get_tree().quit()


func watch(file: String) -> void:
	var res: Array = []
	var gen := -1
	var seen: Array = []
	while true:
		await get_tree().physics_frame
		if game.phase != game.Phase.COUNTDOWN or game.world_gen == gen:
			if game.phase in [game.Phase.MENU, game.Phase.WAITING]:
				gen = -1
			continue
		if gen != -1:
			gen = game.world_gen   # следующий раунд того же режима
			continue
		gen = game.world_gen
		for i in 6:
			await get_tree().physics_frame
		var mi := _mode_index()
		var one := {"mode": mi, "prev": seen.duplicate(), "start": _snap()}
		while game.phase == game.Phase.COUNTDOWN:
			await get_tree().physics_frame
		for i in 8:
			await get_tree().physics_frame
		one["fight"] = _snap()
		res.append(one)
		seen.append(mi)
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(JSON.stringify(res))
		f.close()


func _mode_index() -> int:
	if game.mode == "arena":
		return {"ffa": 1, "coop": 2, "poly": 5, "siege": 6, "trek": 11}[game.arena.submode]
	if game.race.on:
		return 7
	if game.football.on:
		return 8
	if game.hill.on:
		return 9
	if game.cannon.on:
		return 10
	return 0 if game.is_ffa() else (4 if game.players.size() > 2 else 3)


func run(spec: String) -> void:
	if spec.begins_with("net="):
		host_net(Array(spec.substr(4).split(",")).map(func(x): return int(x)))
		return
	if spec.begins_with("watch="):
		watch(spec.substr(6))
		return
	var file := spec.get_slice(":", 0)
	var list := Array(spec.get_slice(":", 1).split(",")).map(func(x): return int(x))
	var res: Array = []
	await get_tree().create_timer(0.3).timeout
	for n in list.size():
		var mi: int = list[n]
		game.call(game.MENU_MODES[mi][4])
		for i in 6:
			await get_tree().physics_frame
		var one := {"mode": mi, "prev": list.slice(0, n), "start": _snap()}
		game.countdown = 0.0
		for i in 8:
			await get_tree().physics_frame
		one["fight"] = _snap()
		res.append(one)
		if n == list.size() - 1:
			break
		# играем: карточки каждому, немного боя, смерть, повтор убийства
		for id in game.players.duplicate():
			if not game.stats.has(id):
				continue
			for c in Cards.random_options(5, game.rng, [], game.card_pool_for(id)):
				if game.mode == "arena":
					game.arena.rpc_arena_card.rpc(id, c)
				else:
					game.rpc_card_applied.rpc(id, c)
		if game.mode == "arena" and game.arena.submode == "poly":
			game.arena.level[1] = 30
			game.refresh_arena_hud()
		await get_tree().create_timer(9.0).timeout
		if not game.cannon.on and game.tanks.has(1):
			game.host_damage(1, 99999.0, game.players[-1])
		await get_tree().create_timer(randf_range(0.2, 4.0)).timeout
		if n % 2 == 1:   # через раз — через меню, иначе сразу, как в рулетке
			game._show_menu("")
			await get_tree().create_timer(0.5).timeout
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(JSON.stringify(res))
	f.close()
	print("[session] готово ", list)
	get_tree().quit()
