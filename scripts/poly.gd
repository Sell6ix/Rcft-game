extends Node
## Режим «Полигон»: на карте фигуры-мишени, за опыт — уровни, за уровень — очко прокачки
## одной из 8 характеристик, на 15/30/45 уровне — выбор класса по ветке. Смерть отнимает
## половину опыта. Каждый сам за себя или две команды. Хост решает всё, остальные повторяют.

const STATS := [
	["regen", "Регенерация"],
	["hp", "Прочность корпуса"],
	["body", "Таранный удар"],
	["bspeed", "Скорость снаряда"],
	["pierce", "Пробитие"],
	["dmg", "Урон"],
	["reload", "Перезарядка"],
	["speed", "Скорость хода"],
]
## Что даёт полностью вложенная характеристика (сверх обычной прибавки): [название, что делает].
const MASTERY := [
	["Живучесть", "лечение идёт и под огнём"],
	["Броня", "каждый снаряд ранит ещё слабее"],
	["Отбойник", "попадания в лоб слабее на треть"],
	["Дальний бой", "видно дальше, издалека урон выше"],
	["Навылет", "снаряд летит сквозь танки"],
	["Крупный калибр", "больше урона по толстым целям"],
	["Барабан", "+3 снаряда в магазине"],
	["Форсаж", "Shift — ускорение"],
]
## Подсказки к строкам прокачки: чем полезна каждая характеристика и против кого.
const STAT_HINTS := [
	"Здоровье восстанавливается быстрее и раньше.\nХороша против редких выстрелов издалека.",
	"Больше здоровья, и каждый снаряд ранит слабее: особенно мелкие и частые.\nТанк становится медленнее.",
	"Удар корпусом с разгона по врагам и фигурам, чужой таран ранит слабее.\nСилён против медленных и дальнобойных.",
	"Снаряд быстрее и летит дальше.\nНе соскальзывает с быстрых танков.",
	"Снаряд крупнее, им легче попасть, и броня ему почти не мешает.\nХороша против толстых танков.",
	"Каждый снаряд бьёт сильнее, броня ему мешает меньше.",
	"Стрельба чаще. Хороша против быстрых танков, хуже против брони.",
	"Танк быстрее едет и поворачивает.\nНа ходу часть снарядов соскальзывает.",
]
var clash_count := 0
const MAX_PPS := 11.0  # снарядов в секунду максимум
const STAT_MAX := 7
const MAX_LEVEL := 45
const TIERS := [15, 30, 45]
## вид: [прочность, опыт, цвет, углов, радиус, вес при появлении]
const SHAPES := {
	"tri": [30.0, 9, Color("ffd84a"), 3, 15.0, 50],
	"sq": [65.0, 20, Color("ff9a3d"), 4, 18.0, 32],
	"pent": [170.0, 60, Color("6ec6ff"), 5, 27.0, 9],
	"gem": [420.0, 220, Color("d46bff"), 6, 34.0, 1],
}
const SHAPE_BASE := 20000
const SHAPE_COUNT := 133  # карта 3000×2140
const FULL_TIME := 600.0  # на такую длину матча рассчитаны уровни

var arena: Node
var game: Node
var total: Dictionary = {}     # id -> весь опыт (он же очки)
var stat_lv: Dictionary = {}   # id -> [8 уровней]
var classes: Dictionary = {}   # id -> цепочка классов
var teams_on := false
var _shape_counter := 0
var lab: Node = null   # стенд poly_lab.gd: без фигур, гибель считает он


## Дальше 15-го уровня опыта нужно всё больше: до 45-го доходят к концу матча и не все.
static func xp_need(l: int) -> int:
	return 10 + l * 4 + int(XP_CURVE * l * l)


const XP_CURVE := 0.45


## Сколько очков прокачки выдано к уровню: до 10-го — за каждый, дальше — за каждый второй.
## К 45-му их 26: три характеристики до конца и немного на четвёртую, всё сразу не взять.
static func points_for(l: int) -> int:
	return l - 1 if l <= 10 else 9 + (l - 10) / 2


static func level_of(t: int) -> Array:
	var l := 1
	while l < MAX_LEVEL and t >= xp_need(l):
		t -= xp_need(l)
		l += 1
	return [l, t]


func points_left(id: int) -> int:
	var spent := 0
	for v in stat_lv.get(id, []):
		spent += int(v)
	return points_for(int(arena.level.get(id, 1))) - spent


# ---------- Старт ----------

## Хост: список стартовых фигур [id, вид, x, y].
func host_make_shapes() -> Array:
	var out: Array = []
	_shape_counter = SHAPE_BASE
	for i in (0 if lab else SHAPE_COUNT):
		_shape_counter += 1
		var p: Vector2 = arena._random_free_point()
		out.append([_shape_counter, _random_kind(), p.x, p.y])
	return out


func _random_kind() -> String:
	var sum := 0
	for k in SHAPES:
		sum += int(SHAPES[k][5])
	var r: int = arena.rng.randi_range(1, sum)
	for k in SHAPES:
		r -= int(SHAPES[k][5])
		if r <= 0:
			return k
	return "tri"


func local_start(ids: Array, shapes: Array, p_teams: bool) -> void:
	teams_on = p_teams
	total.clear()
	stat_lv.clear()
	classes.clear()
	_bot_builds.clear()
	for i in ids.size():
		var id: int = ids[i]
		total[id] = 0
		var lv: Array = []
		lv.resize(STATS.size())
		lv.fill(0)
		stat_lv[id] = lv
		classes[id] = []
		recompute(id)
	for s in shapes:
		game.add_shape(int(s[0]), str(s[1]), Vector2(s[2], s[3]))
	_shape_counter = SHAPE_BASE + shapes.size()


## Пересчёт характеристик танка: база → классы → прокачка.
func recompute(id: int) -> void:
	var s := Cards.base_stats()
	s["ammo"] = 5
	s["reload"] = 1.1
	for c in classes.get(id, []):
		Cards.apply(s, c)
	var lv: Array = stat_lv.get(id, [0, 0, 0, 0, 0, 0, 0, 0])
	s["regen"] = float(s["regen"]) + 1.7 * lv[0]
	s["regen_wait"] = 3.0 - 0.3 * lv[0]
	s["max_hp"] = float(s["max_hp"]) + 17.0 * lv[1] + 1.5 * int(arena.level.get(id, 1))
	s["armor"] = float(s.get("armor", 0.0)) + 0.6 * lv[1]   # на столько слабее каждый снаряд
	s["ram_dmg"] = float(s["ram_dmg"]) + RAM_LEVEL * lv[2]
	s["ram_res"] = 0.08 * lv[2]
	s["bullet_speed"] = float(s["bullet_speed"]) * (1.0 + 0.06 * lv[3])
	s["bullet_size"] = float(s["bullet_size"]) * (1.0 + 0.05 * lv[4])
	s["armor_pierce"] = minf(1.0, float(s.get("armor_pierce", 0.0)) + 0.1 * lv[4])
	s["damage"] = float(s["damage"]) * (1.0 + 0.06 * lv[5])
	s["cooldown"] = float(s["cooldown"]) * pow(0.95, lv[6])
	s["reload"] = float(s["reload"]) * pow(0.95, lv[6])
	s["speed"] = float(s["speed"]) * (1.0 + 0.07 * lv[7]) * (1.0 - 0.015 * lv[1])
	s["evade"] = 0.045 * lv[7]       # доля снарядов, соскальзывающих с танка на ходу
	s["anti_evade"] = 0.045 * lv[3]
	s["turn_speed"] = float(s["turn_speed"]) * (1.0 + 0.05 * lv[7])
	# характеристика вложена до конца — особое свойство (см. MASTERY)
	if lv[0] >= STAT_MAX:
		s["regen_wait"] = 0.0
	if lv[1] >= STAT_MAX:
		s["armor"] += 2.5
	if lv[2] >= STAT_MAX:
		s["front_plate"] = 0.33
	if lv[3] >= STAT_MAX:
		s["zoom"] = maxf(float(s["zoom"]), 1.0) * 1.15
		s["range_dmg"] = float(s.get("range_dmg", 0.0)) + 0.1
	if lv[4] >= STAT_MAX:
		s["pierce"] = 1
	if lv[5] >= STAT_MAX:
		s["big_game"] = 0.15
	if lv[6] >= STAT_MAX:
		s["ammo"] = int(s["ammo"]) + 3
	if lv[7] >= STAT_MAX:
		s["boost_cheap"] = 1
	# потолок плотности огня: не больше MAX_PPS снарядов в секунду с одного танка,
	# иначе к концу матча всё поле в пулях
	var barrels := int(s["shots"]) + int(s["back_shots"]) * 0.34   # кормовые почти не в счёт: стреляют от врага
	var pps := barrels / maxf(0.01, float(s["cooldown"]))
	if pps > MAX_PPS:
		s["cooldown"] = barrels / MAX_PPS
		s["reload"] = float(s["reload"]) * pps / MAX_PPS
	var old_max: float = float(game.stats.get(id, {}).get("max_hp", s["max_hp"]))
	game.stats[id] = s
	if game.tanks.has(id):
		var t: Node2D = game.tanks[id]
		t.st = s
		t.hp = clampf(t.hp + float(s["max_hp"]) - old_max, 1.0, float(s["max_hp"]))
		var lvl: int = int(arena.level.get(id, 1))
		var k := 1.0 + lvl * 0.01 + (0.15 if classes.get(id, []).has("pc_titan") else 0.0)
		t.set_growth(k, int(s["wagon_extra"]))


# ---------- Опыт и уровни ----------

## В коротком матче опыт идёт быстрее: до классов и высоких уровней доходят и за 5 минут.
func xp_k() -> float:
	return clampf(FULL_TIME / maxf(arena.cur_len, 1.0), 1.0, 2.5) if not arena.endless else 1.0


func host_add_xp(id: int, amount: int) -> void:
	if not total.has(id):
		return
	var before: int = int(arena.level.get(id, 1))
	total[id] = int(total[id]) + amount
	rpc_poly_xp.rpc(id, total[id])
	if int(arena.level.get(id, 1)) != before:
		_host_check_class(id)
		if game.ai_driven(id):
			_bot_spend(id)


@rpc("authority", "call_local", "reliable")
func rpc_poly_xp(id: int, t: int) -> void:
	total[id] = t
	var lv := level_of(t)
	var before: int = int(arena.level.get(id, 1))
	arena.level[id] = lv[0]
	arena.xp[id] = lv[1]
	arena.score[id] = t
	if id == multiplayer.get_unique_id():
		game.progress.record("best_poly", lv[0])
	if lv[0] != before:
		recompute(id)  # размер танка растёт с уровнем
		if id == multiplayer.get_unique_id() and lv[0] > before:
			if points_for(lv[0]) > points_for(before):
				game.flash_text(game.ControlsScript.kt("Уровень %d! Очко прокачки (клавиши 1–8)") % lv[0])
			else:
				game.flash_text(tr("Уровень %d!") % lv[0])
			Sfx.play("level", null, -4.0)
			if game.autopilot:
				for k in lv[0] - before:
					request_stat(randi() % STATS.size())
	game.refresh_arena_hud()


## Хост: если уровень дорос до ступени ветки — предложить классы.
func _host_check_class(id: int) -> void:
	var chain: Array = classes.get(id, [])
	var tier := chain.size()
	if tier >= TIERS.size() or int(arena.level.get(id, 1)) < TIERS[tier]:
		return
	for opts in arena.pending.get(id, []):
		if str(opts[0]).begins_with("pc_"):
			return  # уже предложено
	var opts: Array = []
	if chain.is_empty():
		opts = Cards.POLY_TREE[""].duplicate()
	elif tier == 1:
		opts = Cards.POLY_TREE.get(chain[0], []).duplicate()
	else:
		opts = Cards.POLY_FINAL.duplicate()
	if opts.is_empty():
		return
	if game.ai_driven(id):
		var want: Array = BUILDS[_bot_build(id)][1].filter(func(c): return opts.has(c))
		arena.rpc_arena_card.rpc(id, want[0] if not want.is_empty() else opts[arena.rng.randi_range(0, opts.size() - 1)])
		return
	arena.pending[id].append(opts)
	if id == multiplayer.get_unique_id():
		arena.rpc_offer(opts)
	else:
		arena.rpc_offer.rpc_id(id, opts)


## Все: выбранный класс (вызывается из arena.rpc_arena_card).
func apply_class(id: int, card_id: String) -> void:
	if not classes.has(id) or classes[id].has(card_id):
		return
	classes[id].append(card_id)
	recompute(id)
	if id == multiplayer.get_unique_id():
		Sfx.play("card_pick")
		game.flash_text("Класс: " + str(Cards.get_card(card_id)["name"]))
	if game.autotest:
		print(tr("[autotest] poly %d класс %s (ур. %d)") % [id, card_id, arena.level.get(id, 1)], " t=%d" % arena.played)
	if multiplayer.is_server():
		_host_check_class.call_deferred(id)  # вдруг уровень уже дорос и до следующей ступени
	game.refresh_arena_hud()


# ---------- Прокачка характеристик ----------

func request_stat(idx: int) -> void:
	if idx < 0 or idx >= STATS.size():
		return
	rpc_stat_up.rpc_id(1, idx)


@rpc("any_peer", "call_local", "reliable")
func rpc_stat_up(idx: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	_host_stat_up(sender, idx)


func _host_stat_up(id: int, idx: int) -> bool:
	if game.mode != "arena" or arena.submode != "poly" or not arena.active:
		return false   # запоздалое нажатие, когда уже идёт другой режим
	if not stat_lv.has(id) or idx < 0 or idx >= STATS.size():
		return false
	if points_left(id) <= 0 or int(stat_lv[id][idx]) >= STAT_MAX:
		return false
	var lv: Array = stat_lv[id].duplicate()
	lv[idx] = int(lv[idx]) + 1
	rpc_poly_stats.rpc(id, lv)
	return true


## Погибший может собрать танк заново: очки и классы возвращаются, уровень остаётся.
func request_rebuild() -> void:
	rpc_rebuild.rpc_id(1)


func can_rebuild(id: int) -> bool:
	return classes.has(id) and game.tanks.has(id) and game.tanks[id].dead and (points_for(int(arena.level.get(id, 1))) > points_left(id) or not classes[id].is_empty())


@rpc("any_peer", "call_local", "reliable")
func rpc_rebuild() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if game.phase != game.Phase.FIGHT or not can_rebuild(sender):
		return
	arena.pending[sender] = arena.pending.get(sender, []).filter(func(o): return not str(o[0]).begins_with("pc_"))
	rpc_rebuilt.rpc(sender)
	arena._send_offers(sender)
	_host_check_class(sender)


@rpc("authority", "call_local", "reliable")
func rpc_rebuilt(id: int) -> void:
	classes[id] = []
	stat_lv[id].fill(0)
	recompute(id)
	if id == multiplayer.get_unique_id():
		Sfx.play("ui_click")
	game.refresh_arena_hud()


@rpc("authority", "call_local", "reliable")
func rpc_poly_stats(id: int, lv: Array) -> void:
	var was: Array = stat_lv.get(id, lv)
	stat_lv[id] = lv
	recompute(id)
	if id == multiplayer.get_unique_id():
		for i in lv.size():
			if int(lv[i]) >= STAT_MAX and int(was[i]) < STAT_MAX:
				game.flash_text(tr("%s: %s") % [tr(MASTERY[i][0]), tr(MASTERY[i][1])])
	if id == multiplayer.get_unique_id():
		Sfx.play("ui_click", null, -4.0)
	game.refresh_arena_hud()


## Сборки ботов: [что качать по порядку — [характеристика, до какого уровня], классы, дистанция боя].
## Стенд poly_lab.gd сталкивает их каждую с каждой.
const BUILDS := {
	"gunner": [[[5, 7], [6, 7], [3, 7], [1, 7]], ["pc_twin", "pc_triple", "pc_star"], 300.0],
	"sniper": [[[5, 7], [3, 7], [7, 7], [4, 7]], ["pc_long", "pc_hunter", "pc_star"], 560.0],
	"storm": [[[5, 7], [6, 7], [4, 7], [1, 7]], ["pc_gatling", "pc_storm", "pc_comet"], 320.0],
	"ram": [[[2, 7], [7, 7], [1, 7], [0, 7]], ["pc_ram", "pc_dozer", "pc_comet"], 0.0],
	"phantom": [[[2, 7], [7, 7], [0, 7], [1, 7]], ["pc_ram", "pc_mirage", "pc_titan"], 0.0],
	"fortress": [[[1, 7], [0, 7], [5, 7], [4, 7]], ["pc_twin", "pc_flank", "pc_titan"], 280.0],
	"mother": [[[1, 7], [5, 7], [7, 7], [0, 7]], ["pc_hive", "pc_queen", "pc_titan"], 260.0],
	"shotgun": [[[7, 7], [5, 7], [1, 7], [6, 7]], ["pc_gatling", "pc_buck", "pc_comet"], 170.0],
	"siege": [[[5, 7], [6, 7], [3, 7], [1, 7]], ["pc_long", "pc_howitzer", "pc_titan"], 480.0],
	"miner": [[[7, 7], [5, 7], [0, 7], [1, 7]], ["pc_hive", "pc_miner", "pc_comet"], 330.0],
}
var _bot_builds: Dictionary = {}   # id -> сборка


## Сборка бота на этот матч: у всех разные, пока есть из чего выбирать.
func _bot_build(id: int) -> String:
	if not _bot_builds.has(id):
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--poly-force="):
				for k in a.substr(13).split(","):
					if not _bot_builds.values().has(k) and id < 0:
						_bot_builds[id] = k
						return k
		var free: Array = BUILDS.keys().filter(func(k): return not _bot_builds.values().has(k))
		if free.is_empty():
			free = BUILDS.keys()
		_bot_builds[id] = free[arena.rng.randi_range(0, free.size() - 1)]
	return _bot_builds[id]


func _bot_spend(id: int) -> void:
	rpc_poly_stats.rpc(id, fit_build(BUILDS[_bot_build(id)][0], int(arena.level.get(id, 1)), stat_lv[id]))


## Разложить очки уровня по порядку сборки; уже вложенное (игрок вышел, танк ведёт бот) не трогаем.
func fit_build(order: Array, lvl: int, have: Array = []) -> Array:
	var lv: Array = have.duplicate()
	if lv.is_empty():
		lv.resize(STATS.size())
		lv.fill(0)
	var left := points_for(lvl)
	for v in lv:
		left -= int(v)
	for o in order:
		while left > 0 and int(lv[o[0]]) < int(o[1]):
			lv[o[0]] = int(lv[o[0]]) + 1
			left -= 1
	return lv


# ---------- Бой ----------

## Урон снаряда по танку: броня срезает от каждого попадания поровну, поэтому частая мелочь
## по ней слабее, чем редкий тяжёлый выстрел.
func bullet_damage(dmg: float, shooter: Dictionary, t: Node2D, bdir: Vector2) -> float:
	var armor := float(t.st.get("armor", 0.0)) * (1.0 - float(shooter.get("armor_pierce", 0.0)))
	var out := maxf(dmg * 0.35, dmg - armor)
	out *= 1.0 + float(shooter.get("big_game", 0.0)) * clampf(float(t.st["max_hp"]) / 100.0 - 1.0, 0.0, 3.0)
	if float(t.st.get("front_plate", 0.0)) > 0.0 and bdir.dot(Vector2.RIGHT.rotated(t.rotation)) < -0.6:
		out *= 1.0 - float(t.st["front_plate"])
	return out


## Быстрый танк на ходу: часть снарядов соскальзывает. Скорость снаряда это перебивает.
func dodged(shooter: Dictionary, t: Node2D) -> bool:
	var p := float(t.st.get("evade", 0.0)) - float(shooter.get("anti_evade", 0.0))
	return p > 0.0 and enemy_velocity(t).length() > float(t.st["speed"]) * 0.6 and randf() < p


## Насколько далеко долетает снаряд с такими характеристиками.
func shot_range(s: Dictionary) -> float:
	var v := float(s["bullet_speed"])
	return v * minf(float(s.get("bullet_life", 6.0)), shot_life(v))


func shot_life(v: float) -> float:
	# дальность растёт вместе с прокачкой скорости снаряда, как в io-играх, но вдвое медленнее её
	return game.POLY_BULLET_RANGE * (1.0 + (v / 560.0 - 1.0) * 0.5) / v


var _ram_t := 0.0


const RAM_LEVEL := 9.0      # урон тараном за уровень прокачки
const RAM_BUILD := 58.0      # с такого урона бот считает танк тараном
const RAM_SHAPES := 0.8     # фигуры не отлетают, их корпус трёт четыре раза в секунду


## Таран бьёт и фигуры: так сборка без пушки тоже набирает опыт.
func _host_ram_shapes(delta: float) -> void:
	_ram_t += delta
	if _ram_t < 0.25:
		return
	_ram_t = 0.0
	for id in game.tanks.keys():
		var t: Node2D = game.tanks[id]
		var ram := float(t.st.get("ram_dmg", 0.0))
		if t.dead or ram <= 0.0:
			continue
		for pid in game.props.keys():
			if pid < SHAPE_BASE or not game.props.has(pid):
				continue
			var pr: Node2D = game.props[pid]
			if pr.position.distance_squared_to(t.position) < pow(t.radius + pr.shape_r + 8.0, 2.0):
				game.host_damage_prop(pid, ram * RAM_SHAPES, id)
				break


## Бот: на какой дистанции этой сборке выгодно драться. 0 — идёт на таран.
func ai_distance(id: int) -> float:
	var s: Dictionary = game.stats.get(id, {})
	if float(s.get("ram_dmg", 0.0)) >= RAM_BUILD:
		return 0.0
	var d := 300.0
	var key: String = _bot_builds.get(id, "")
	if key != "" and not classes.get(id, []).is_empty():
		d = float((lab.builds if lab else BUILDS)[key][2])
	return minf(d, shot_range(s) * 0.8)


## Бот в бою: куда ехать. Таран идёт на сближение, остальные держат свою дистанцию и кружат.
func ai_fight_goal(t: Node2D, enemy: Node2D, side: float) -> Vector2:
	var to: Vector2 = t.position - enemy.position
	var d := to.length()
	var want := ai_distance(t.peer_id)
	var low: bool = t.hp < float(t.st["max_hp"]) * 0.3
	if low and float(t.st.get("regen", 0.0)) >= 8.0 and enemy.hp / float(enemy.st["max_hp"]) > 0.3 and want > 0.0:
		want = 900.0   # отъехать и подлечиться
	if want <= 0.0:
		return enemy.position + enemy_velocity(enemy) * minf(0.6, d / maxf(1.0, float(t.st["speed"])) * 0.5)
	if float(enemy.st.get("ram_dmg", 0.0)) >= RAM_BUILD:
		want = maxf(want, 380.0)
	var turn := side * (0.9 if absf(d - want) < 90.0 else 0.45)
	var p := enemy.position + to.normalized().rotated(turn) * want
	var room: Rect2 = game.world_rect.grow(-90.0)
	if not room.has_point(p):   # прижали к краю — уходим вдоль него в другую сторону
		p = enemy.position + to.normalized().rotated(-turn * 1.6) * want
	return p.clamp(room.position, room.end)


func enemy_velocity(e: Node2D) -> Vector2:
	return e.get_real_velocity() if e.is_local() else e._target_vel


# ---------- Фигуры ----------

func host_shape_destroyed(kind: String, attacker: int) -> void:
	if SHAPES.has(kind) and total.has(attacker):
		host_add_xp(attacker, roundi(SHAPES[kind][1] * xp_k()))


var _tick := 0.0


## Хост: раз в полсекунды игрового времени досыпаем фигуры до нормы (не больше 4 за раз).
func host_tick(delta: float) -> void:
	_host_bullet_clash()
	_host_ram_shapes(delta)
	if lab:
		return
	_tick += delta
	if _tick < 0.5:
		return
	_tick = 0.0
	var have := 0
	for pid in game.props:
		if pid >= SHAPE_BASE:
			have += 1
	var missing := SHAPE_COUNT - have
	if missing <= 0:
		return
	var list: Array = []
	for i in mini(missing, 4):
		_shape_counter += 1
		var p: Vector2 = arena._random_free_point()
		list.append([_shape_counter, _random_kind(), p.x, p.y])
	rpc_add_shapes.rpc(list)


@rpc("authority", "call_local", "reliable")
func rpc_add_shapes(list: Array) -> void:
	for s in list:
		game.add_shape(int(s[0]), str(s[1]), Vector2(s[2], s[3]))


## Ближайшая фигура (для ботов).
func nearest_shape(from: Vector2, max_d: float = 900.0) -> Node2D:
	var best: Node2D = null
	var bd := max_d * max_d
	for pid in game.props:
		if pid < SHAPE_BASE:
			continue
		var pr: Node2D = game.props[pid]
		if not is_instance_valid(pr) or pr.is_queued_for_deletion():
			continue
		var d := from.distance_squared_to(pr.position)
		# выгоднее крупные фигуры: «приближаем» их
		if pr.kind == "pent" or pr.kind == "gem":
			d *= 0.5
		if d < bd:
			bd = d
			best = pr
	return best


# ---------- Смерть ----------

func host_on_death(victim: int, attacker: int) -> void:
	if lab:
		lab.on_death(victim)
		return
	if attacker != victim and total.has(attacker) and total.has(victim):
		host_add_xp(attacker, roundi(30 * xp_k()) + int(total[victim]) / 4)
		arena.kills[attacker] = int(arena.kills.get(attacker, 0)) + 1
	if total.has(victim):
		# смерть отнимает 40% опыта; лишние очки прокачки снимаются, классы остаются
		var t: int = int(int(total[victim]) * 0.6)
		rpc_poly_xp.rpc(victim, t)
		var lv: Array = stat_lv[victim].duplicate()
		var allowed: int = points_for(int(level_of(t)[0]))
		var sum := 0
		for v in lv:
			sum += int(v)
		while sum > allowed:
			# снимаем с самой слабой: основа сборки остаётся
			var mi := -1
			for i in lv.size():
				if int(lv[i]) > 0 and (mi < 0 or int(lv[i]) < int(lv[mi])):
					mi = i
			lv[mi] = int(lv[mi]) - 1
			sum -= 1
		rpc_poly_stats.rpc(victim, lv)
	arena.rpc_scores.rpc(arena.score, arena.kills)


## Итог по командам: [очки команды 0, очки команды 1].
func team_totals() -> Array:
	var out := [0, 0]
	for id in total:
		var tm: int = int(game.teams.get(id, -1))
		if tm == 0 or tm == 1:
			out[tm] += int(total[id])
	return out


## Как в io-играх: снаряды разных игроков сталкиваются и гасят друг друга —
## иначе к концу матча всё поле в пулях.
func _host_bullet_clash() -> void:
	var cells := {}
	var list: Array = []
	for b in game.bullet_layer.get_children():
		if b.get_script() != game.BulletScript or b.dead:
			continue
		list.append(b)
		var key := Vector2i(floori(b.position.x / 48.0), floori(b.position.y / 48.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(b)
	var gone := {}
	var names: Array = []
	var points: Array = []
	for b in list:
		if gone.has(b):
			continue
		var key := Vector2i(floori(b.position.x / 48.0), floori(b.position.y / 48.0))
		var found: Node2D = null
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for o in cells.get(key + Vector2i(dx, dy), []):
					if o == b or gone.has(o) or o.owner_id == b.owner_id or game.same_team(o.owner_id, b.owner_id):
						continue
					if o.position.distance_to(b.position) < b.radius + o.radius + 3.0:
						found = o
						break
				if found:
					break
			if found:
				break
		if found:
			# у кого пробитие больше, тот сбивает чужой снаряд и летит дальше
			var pb: int = b.pen
			var pf: int = found.pen
			if pb <= pf:
				gone[b] = true
				names.append(String(b.name))
			if pf <= pb:
				gone[found] = true
				names.append(String(found.name))
			b.pen = pb - pf - 1
			found.pen = pf - pb - 1
			points.append((b.position + found.position) / 2.0)
	if not names.is_empty():
		rpc_clash.rpc(names, points)


@rpc("authority", "call_local", "reliable")
func rpc_clash(names: Array, points: Array) -> void:
	for n in names:
		var b: Node = game.bullet_layer.get_node_or_null(String(n))
		if b:
			b.dead = true
			b.queue_free()
	for p in points:
		game.spawn_fx(p, 10.0, Color(1, 1, 1, 0.8), 0.15, false)
	if game.autotest and multiplayer.is_server():
		clash_count += names.size()
