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
const SHAPE_COUNT := 260  # карта 4200×3000
const MATCH_TIME := 600.0

var arena: Node
var game: Node
var total: Dictionary = {}     # id -> весь опыт (он же очки)
var stat_lv: Dictionary = {}   # id -> [8 уровней]
var classes: Dictionary = {}   # id -> цепочка классов
var teams_on := false
var _shape_counter := 0


static func xp_need(l: int) -> int:
	return 10 + l * 4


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
	return int(arena.level.get(id, 1)) - 1 - spent


# ---------- Старт ----------

## Хост: список стартовых фигур [id, вид, x, y].
func host_make_shapes() -> Array:
	var out: Array = []
	_shape_counter = SHAPE_BASE
	for i in SHAPE_COUNT:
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
	s["regen"] = float(s["regen"]) + 1.4 * lv[0]
	s["max_hp"] = float(s["max_hp"]) + 16.0 * lv[1]
	s["ram_dmg"] = float(s["ram_dmg"]) + (8.0 * lv[2] if lv[2] > 0 else 0.0)
	s["bullet_speed"] = float(s["bullet_speed"]) * (1.0 + 0.06 * lv[3])
	s["bullet_size"] = float(s["bullet_size"]) * (1.0 + 0.06 * lv[4])
	if lv[4] >= STAT_MAX:
		s["pierce"] = 1
	s["damage"] = float(s["damage"]) * (1.0 + 0.06 * lv[5])
	s["cooldown"] = float(s["cooldown"]) * pow(0.95, lv[6])
	s["reload"] = float(s["reload"]) * pow(0.95, lv[6])
	# потолок плотности огня: не больше MAX_PPS снарядов в секунду с одного танка,
	# иначе к концу матча всё поле в пулях
	var barrels := int(s["shots"]) + int(s["back_shots"])
	var pps := barrels / maxf(0.01, float(s["cooldown"]))
	if pps > MAX_PPS:
		s["cooldown"] = barrels / MAX_PPS
		s["reload"] = float(s["reload"]) * pps / MAX_PPS
	s["speed"] = float(s["speed"]) * (1.0 + 0.05 * lv[7])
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
			game.flash_text(game.ControlsScript.kt("Уровень %d! Очко прокачки (клавиши 1–8)") % lv[0])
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
	if tier == 0:
		opts = Cards.POLY_TREE[""].duplicate()
	elif tier == 1:
		opts = Cards.POLY_TREE.get(chain[0], []).duplicate()
	else:
		opts = Cards.POLY_FINAL.duplicate()
	if opts.is_empty():
		return
	if game.ai_driven(id):
		arena.rpc_arena_card.rpc(id, opts[arena.rng.randi_range(0, opts.size() - 1)])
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
		print(tr("[autotest] poly %d класс %s (ур. %d)") % [id, card_id, arena.level.get(id, 1)])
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


@rpc("authority", "call_local", "reliable")
func rpc_poly_stats(id: int, lv: Array) -> void:
	stat_lv[id] = lv
	recompute(id)
	if id == multiplayer.get_unique_id():
		Sfx.play("ui_click", null, -4.0)
	game.refresh_arena_hud()


## Боты качаются сами: у каждого свой «характер».
func _bot_spend(id: int) -> void:
	var prefs := [[5, 6, 3, 1], [1, 0, 2, 7], [6, 5, 4, 3], [7, 1, 5, 6]]
	var pref: Array = prefs[absi(id) % prefs.size()]
	var guard := 0
	while points_left(id) > 0 and guard < 60:
		guard += 1
		var idx: int = pref[arena.rng.randi_range(0, pref.size() - 1)] if arena.rng.randf() < 0.75 else arena.rng.randi_range(0, STATS.size() - 1)
		var lv: Array = stat_lv[id]
		if int(lv[idx]) < STAT_MAX:
			lv[idx] = int(lv[idx]) + 1
	rpc_poly_stats.rpc(id, stat_lv[id])


# ---------- Фигуры ----------

func host_shape_destroyed(kind: String, attacker: int) -> void:
	if SHAPES.has(kind) and total.has(attacker):
		host_add_xp(attacker, int(SHAPES[kind][1]))


var _tick := 0.0


## Хост: раз в полсекунды игрового времени досыпаем фигуры до нормы (не больше 4 за раз).
func host_tick(delta: float) -> void:
	_host_bullet_clash()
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
	if attacker != victim and total.has(attacker) and total.has(victim):
		host_add_xp(attacker, 30 + int(total[victim]) / 4)
		arena.kills[attacker] = int(arena.kills.get(attacker, 0)) + 1
	if total.has(victim):
		# смерть отнимает 40% опыта; лишние очки прокачки снимаются, классы остаются
		var t: int = int(int(total[victim]) * 0.6)
		rpc_poly_xp.rpc(victim, t)
		var lv: Array = stat_lv[victim].duplicate()
		var allowed: int = int(level_of(t)[0]) - 1
		var sum := 0
		for v in lv:
			sum += int(v)
		while sum > allowed:
			var mi := 0
			for i in lv.size():
				if int(lv[i]) > int(lv[mi]):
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
			gone[b] = true
			gone[found] = true
			names.append(String(b.name))
			names.append(String(found.name))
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
