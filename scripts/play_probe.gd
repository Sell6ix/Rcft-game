extends Node
## Замер удовольствия от игры (--probe[=папка:шаг]): на что уходит время первого игрока и как идёт счёт.
## Время считается игровое. С папкой — ещё и снимок экрана каждые «шаг» секунд.

var game: Node
var dir := ""
var step := 5.0
var limit := 900.0
var t := 0.0
var next_shot := 0.0
var phases := {}
var dead := 0.0
var quiet := 0.0        # сколько подряд ничего не происходит с моим танком (не ранен, не ранил)
var quiet_max := 0.0
var quiet_sum := 0.0
var hp := {}
var rounds: Array = []
var _fight_t := 0.0
var _ph := -1
var leads := 0
var lone := 0.0
var done := false
var _st: Array = []
var swaps := 0
var race_t := 0.0
var train := 0.0
var item_t := 0.0


func _process(delta: float) -> void:
	if done:
		return
	t += delta
	var ph: int = game.phase
	var pn: String = game.Phase.keys()[ph]
	phases[pn] = float(phases.get(pn, 0.0)) + delta
	if ph != _ph:
		if _ph == game.Phase.FIGHT:
			rounds.append(snappedf(_fight_t, 0.1))
		_fight_t = 0.0
		_ph = ph
	if ph == game.Phase.FIGHT:
		_fight_t += delta
		if not game.cannon.on:
			_watch(delta)
	# рисуем только кадры, которые снимаем: программная отрисовка медленная
	RenderingServer.render_loop_enabled = dir == "" or t >= next_shot - 0.2
	if dir != "" and t >= next_shot:
		next_shot += step
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_jpg("%s/%04d_%s.jpg" % [dir, int(t), pn], 0.85)
	if ph == game.Phase.FIGHT:
		if game.race.on:
			_watch_race(delta)
		elif game.mode == "arena":
			_watch_contact(delta)
	if ph == game.Phase.MATCH_OVER or t > limit:
		finish()


func _watch(delta: float) -> void:
	var me: Node = game.tanks.get(1)
	if me == null or me.dead:
		dead += delta
		return
	var hot := false
	for id in game.tanks:
		var k: Node = game.tanks[id]
		if not is_instance_valid(k):
			continue
		if hp.has(id) and k.hp < hp[id] - 0.5 and (id == 1 or k.position.distance_to(me.position) < 900.0):
			hot = true
		hp[id] = k.hp
	if hot:
		quiet = 0.0
	else:
		quiet += delta
		if quiet > 5.0:
			quiet_sum += delta
		quiet_max = maxf(quiet_max, quiet)


## Гонки: едут ли танки «паровозиком», меняются ли местами, есть ли у меня предмет.
func _watch_race(delta: float) -> void:
	var st: Array = game.race.standing()
	if st != _st:
		if _st.size() == st.size():
			swaps += 1
			if st[0] != _st[0]:
				leads += 1
		_st = st
	race_t += delta
	for id in game.tanks:
		for o in game.tanks:
			if o != id and game.tanks[id].position.distance_to(game.tanks[o].position) < 62.0:
				train += delta / game.tanks.size()
				break
		if not game.race.held.get(id, []).is_empty():
			item_t += delta / game.tanks.size()


## Большие карты: сколько времени рядом (в пределах экрана) нет ни одного врага.
func _watch_contact(delta: float) -> void:
	var me: Node = game.tanks.get(1)
	if me == null or me.dead:
		return
	for id in game.tanks:
		var o: Node = game.tanks[id]
		if id != 1 and not o.dead and not game.same_team(1, id) and absf(o.position.x - me.position.x) < 700.0 and absf(o.position.y - me.position.y) < 420.0:
			return
	lone += delta


func finish() -> void:
	done = true
	var f := float(phases.get("FIGHT", 0.0))
	print("[probe] ", JSON.stringify({"sub": game.arena.submode if game.mode == "arena" else game.sub_mode(), "mode": game.mode, "race": game.race.on, "total": snappedf(t, 0.1),
		"phases": phases, "dead": snappedf(dead, 0.1), "quiet_over5": snappedf(quiet_sum, 0.1), "quiet_max": snappedf(quiet_max, 0.1),
		"rounds": rounds, "lone": snappedf(lone, 0.1), "swaps": swaps, "leads": leads, "train": snappedf(train / maxf(race_t, 0.1), 0.01), "item": snappedf(item_t / maxf(race_t, 0.1), 0.01), "wins": game.wins, "teams": game.teams, "score": game.arena.score, "fight_share": snappedf(f / maxf(t, 0.1), 0.01)}))
	get_tree().create_timer(1.5, true, false, true).timeout.connect(func() -> void: get_tree().quit())
