extends Node
## Режим «Арена»: общая большая карта, орбы энергии, рост танков, вагоны-турели,
## карточки при повышении уровня, смерть с выпадением энергии и возрождение.
## Хост решает всё: подбор орбов, уровни, карточки, смерти, возрождения, конец матча.

const OrbsScript := preload("res://scripts/orbs.gd")
const PolyScript := preload("res://scripts/poly.gd")
const SiegeScript := preload("res://scripts/siege.gd")
const BossScript := preload("res://scripts/bosses.gd")
const TrekScript := preload("res://scripts/trek.gd")
var poly: Node
var boss: Node
var debug_boss := ""             # отладка: --boss=ИМЯ
var siege: Node
var trek: Node
var poly_teams := false          # «Полигон»: две команды вместо «каждый сам»
var WORLD := Rect2(0, 0, 2400, 1600)  # меняется по режиму: «Полигону» нужна большая карта
const WORLD_DEFAULT := Rect2(0, 0, 2400, 1600)
const WORLD_FFA := Rect2(0, 0, 1900, 1260)   # на большой карте вчетвером две трети матча вокруг никого
const WORLD_POLY := Rect2(0, 0, 3000, 2140)   # вдвое меньше прежнего: на 4200×3000 почти всё время вокруг никого
const WORLD_SIEGE := Rect2(0, 0, 2800, 1900)
var siege_solo := false  # лобби: «Штурм» — каждый со своей базой
var match_time := 300.0
var round_time := 120.0
var cur_len := 300.0             # длина текущего матча/раунда
# арена по раундам (без лимита: хост решает, играть ли дальше)
var rounds_mode := false
var lives_per_round := 0         # 0 — раунды на время; иначе раунд до последнего выжившего
var lives: Dictionary = {}       # id -> оставшиеся жизни в раунде
const LIVES_ZONE_AT := 90.0      # через сколько секунд раунда на жизнях начинает сужаться зона
var round_no := 0
var round_wins: Dictionary = {}
var perm: Dictionary = {}        # id -> карточки, которые остаются навсегда (берут не победившие раунд)
var perm_offers: Dictionary = {} # хост: id -> варианты постоянной карточки
var my_perm_offer: Array = []    # у себя: варианты между раундами
var _round_ids: Array = []
var _round_names: Dictionary = {}
var intermission := false        # оборона: пауза между волнами (можно спокойно выбрать карточку)
const NEUTRAL_ORBS := 170
const TOTAL_TANKS := 6   # «Штурм»
const ARENA_TANKS := 4   # «Арена»: меньше ботов — есть где развернуться
const RESPAWN_TIME := 3.0
const KILL_SCORE := 15
const MAX_WAGONS := 10
const WAGON_HP := 45.0          # «Арена»: столько урона держит вагончик
var bonus_w: Dictionary = {}    # id -> вагончики за уничтоженных врагов
var _wagon_pool: Dictionary = {}  # хост: накопленный урон по вагончикам
const BOUNTY_SCORE := 15         # доп. очки за уничтожение лидера
const MAX_CRATES := 3
const CRATE_EVERY := 10.0
const BOOST_DRAIN := 0.25        # секунд на 1 энергию при ускорении

var game: Node
var active := false
var submode := "ffa"             # ffa — каждый сам за себя, coop — оборона от волн
# оборона
var wave := 0
var bosses: Dictionary = {}
var _wave_pending := false
var coop_spare := 0        # «Оборона» в одиночку: запасной танк, новый — после каждого босса
var _enemy_counter := 0
# события арены
var zone_active := false
var zone_center := Vector2.ZERO
var zone_r0 := 0.0
var zone_r1 := 0.0
var zone_dur := 1.0
var zone_t := 0.0
var meteors: Dictionary = {}     # id -> [pos, осталось до удара]
var _meteor_left := 0.0
var _meteor_tick := 0.0
var _meteor_counter := 0
var _events_done: Dictionary = {}
var _zone_tick := 0.0
const METEOR_DELAY := 1.3
const METEOR_RADIUS := 75.0
const METEOR_DMG := 35.0
const ZONE_DPS := 10.0
var orbs_node: Node2D
var orb_counter := 0
var neutral_count := 0
var xp: Dictionary = {}
var level: Dictionary = {}
var score: Dictionary = {}
var kills: Dictionary = {}
var pending: Dictionary = {}     # хост: id -> очередь вариантов карточек
var my_offers: Array = []        # у себя: очередь вариантов
var time_left := 0.0
var endless := false         # матч без конца: часы идут по кругу, зона не сжимается
var played := 0.0            # сколько уже играем
var _coop_tok := 0           # старая пауза между волнами не должна пережить итоги
var _cleared_wave := 0       # за какую волну карточки уже розданы
var _last_winner := 0
var wall_rects: Array = []
var rng := RandomNumberGenerator.new()
var _topup_timer := 0.0
var _ram_cd: Dictionary = {}
var record: Node = null   # poly_record.gd: статистика матча
var ramming := false      # сейчас наносится урон корпусом
var _respawn_at: Dictionary = {}
var _boost_acc: Dictionary = {}
var _crate_timer := 0.0
var crate_counter := 0


static func xp_needed(lvl: int) -> int:
	return 4 + lvl * 3


# ---------- Старт ----------

func _ready() -> void:
	poly = PolyScript.new()
	poly.name = "Poly"
	poly.arena = self
	add_child(poly)
	siege = SiegeScript.new()
	siege.name = "Siege"
	siege.arena = self
	add_child(siege)
	boss = BossScript.new()
	boss.name = "Boss"
	boss.arena = self
	boss.game = get_parent()
	add_child(boss)
	trek = TrekScript.new()
	trek.name = "Trek"
	trek.arena = self
	trek.game = get_parent()
	add_child(trek)


func host_start(humans: Array, p_sub: String, bot_n: int = -1) -> void:
	game.host_sync_mutator(p_sub in ["ffa", "coop", "siege", "trek"])
	game.rules.host_apply(p_sub)
	round_no = 1
	round_wins.clear()
	perm.clear()
	var ids: Array = humans.duplicate()
	if bot_n < 0:
		bot_n = maxi(0, (ARENA_TANKS if p_sub == "ffa" else TOTAL_TANKS) - humans.size()) if p_sub in ["ffa", "siege"] else (maxi(0, 6 - humans.size()) if p_sub == "poly" else 0)
	for i in bot_n:
		ids.append(game.BOT_ID + 1 + i)
	var names: Dictionary = game.names.duplicate()
	for i in bot_n:
		names[game.BOT_ID + 1 + i] = game.bot_name(i)
	if p_sub != "ffa":
		rounds_mode = false
	_round_ids = ids.duplicate()
	_round_names = names.duplicate()
	if p_sub == "siege":
		siege.game = game
		siege.host_setup(ids, siege_solo)
	_host_launch(ids, names, p_sub)
	game.auto_skill()


func _host_launch(ids: Array, names: Dictionary, p_sub: String) -> void:
	_crate_timer = 3.0
	var seed := randi()
	rng.seed = seed
	WORLD = _world_for(p_sub)
	wall_rects = _gen_walls(seed, _walls_for(p_sub))
	if p_sub == "siege":
		wall_rects = siege.make_walls(siege.map_seed)
	var spawns: Array = []
	for id in ids:
		spawns.append(find_spawn())
	var orb_list: Array = []
	if p_sub == "poly":
		poly.game = game
		orb_list = poly.host_make_shapes()
		if poly_teams:
			# команды стартуют с разных сторон карты
			spawns.clear()
			for i in ids.size():
				var side := 260.0 if i % 2 == 0 else WORLD.size.x - 260.0
				spawns.append(_near_free_point(Vector2(side, WORLD.size.y * (0.3 + 0.4 * float(i / 2) / maxf(1.0, ids.size() / 2.0)))))
	elif p_sub == "siege":
		spawns.clear()
		var per_team: Array = siege._zeros(siege.BASES.size())
		for id in ids:
			var tm: int = int(game.teams.get(id, 0))
			spawns.append(siege.spawn_point(tm, per_team[tm]))
			per_team[tm] += 1
		orb_list = siege.host_make_coins()
	elif p_sub == "ffa":
		for i in NEUTRAL_ORBS:
			orb_list.append(_new_orb(_random_free_point(), 1))
	else:
		# в обороне игроки начинают рядом в центре
		spawns.clear()
		for i in ids.size():
			spawns.append(_near_free_point(WORLD.get_center() + Vector2(i * 70 - 70, 0)))
	_wave_pending = false
	_enemy_counter = 0
	var lv := lives_per_round if rounds_mode else 0
	var rlen: float = (LIVES_ZONE_AT / 0.78) if lv > 0 else (round_time if rounds_mode else _match_len("ffa"))
	if p_sub == "poly":
		rlen = _match_len("poly")
	if p_sub == "siege":
		rlen = siege.ROUND_TIME if match_time == 300.0 else match_time
	var rinfo := {"on": rounds_mode and p_sub == "ffa", "no": round_no, "wins": round_wins, "perm": perm, "len": rlen, "lives": lv if p_sub == "ffa" else 0, "endless": p_sub in ["ffa", "poly"] and not rounds_mode and game.rules.lim("time", 5) == 0, "teams": poly_teams and p_sub == "poly"}
	if p_sub == "siege":
		rinfo["siege"] = siege.pack()
		rinfo["perm"] = perm
	Net.api.record[&"rpc_trek_fight"] = []   # бой прошлого похода вернувшемуся не нужен
	if p_sub == "trek":
		rinfo["acts"] = game.rules.lim("acts", 3)
		rinfo["danger"] = game.rules.lim("danger", 1)
	rpc_arena_start.rpc(ids, names, seed, spawns, orb_list, p_sub, rinfo)
	if p_sub == "trek":
		trek.host_begin()


func _world_for(p_sub: String) -> Rect2:
	return {"poly": WORLD_POLY, "siege": WORLD_SIEGE, "ffa": WORLD_FFA, "trek": TrekScript.WORLD}.get(p_sub, WORLD_DEFAULT)


func _walls_for(p_sub: String) -> int:
	return {"poly": 0, "trek": 13}.get(p_sub, 26)


## Длина матча на время, с. Без конца — обычная длина: по ней повторяются события.
func _match_len(p_sub: String) -> float:
	if match_time != 300.0:
		return match_time   # автотесты
	var m: int = game.rules.lim("time", 5)
	return m * 60.0 if m > 0 else 300.0


@rpc("authority", "call_local", "reliable")
func rpc_arena_start(ids: Array, names: Dictionary, seed: int, spawns: Array, orb_list: Array, p_sub: String, rinfo: Dictionary = {}) -> void:
	var carry: Dictionary = game.recap.pack()
	game.begin_mode("arena", ids, names)
	if game.rules.match_id != 0 and game.recap.match_id == game.rules.match_id:
		game.recap.restore(carry)  # матч продолжается: итоги и таблица — за все раунды
	game.recap.match_id = game.rules.match_id
	submode = p_sub
	Cards.arena_cards = p_sub in ["ffa", "coop"]
	if not rounds_mode or int(rinfo.get("no", 1)) <= 1:
		bonus_w.clear()
	_wagon_pool.clear()
	rounds_mode = bool(rinfo.get("on", false))
	round_no = int(rinfo.get("no", 1))
	round_wins = rinfo.get("wins", {}).duplicate()
	perm = rinfo.get("perm", {}).duplicate(true)
	cur_len = float(rinfo.get("len", match_time))
	lives_per_round = int(rinfo.get("lives", 0))
	lives.clear()
	if lives_per_round > 0:
		for id in ids:
			lives[id] = lives_per_round
	my_perm_offer.clear()
	game.hide_round_panel()
	game.play_mode_music()
	wave = 0
	bosses.clear()
	boss.reset()
	trek.stop()
	coop_spare = 1
	if submode == "coop":
		for id in ids:
			game.teams[id] = 0
	WORLD = _world_for(p_sub)
	wall_rects = _gen_walls(seed, _walls_for(p_sub))
	if p_sub == "siege":
		siege.game = game
		siege.setup_bases(int(rinfo["siege"].get("nb", 2)), bool(rinfo["siege"].get("solo", false)))
		wall_rects = siege.make_walls(int(rinfo["siege"].get("seed", 0)))
		for k in rinfo["siege"]["teams"]:
			game.teams[int(k)] = int(rinfo["siege"]["teams"][k])
	elif siege.on:
		siege.stop()
	game.set_world(WORLD, wall_rects)
	orbs_node = OrbsScript.new()
	orbs_node.name = "Orbs"
	orbs_node.arena = self
	game.world.add_child(orbs_node)
	game.world.move_child(orbs_node, 1)
	neutral_count = 0
	if p_sub != "poly":
		for o in orb_list:
			_add_orb_local(o)
	xp.clear(); level.clear(); score.clear(); kills.clear(); pending.clear()
	_ram_cd.clear(); _ram_v.clear(); _ram_next.clear(); _respawn_at.clear()
	my_offers.clear()
	if p_sub == "poly" and bool(rinfo.get("teams", false)):
		for i in ids.size():
			game.teams[ids[i]] = i % 2  # команды до появления танков — чтобы сразу покрасить
	for i in ids.size():
		var id: int = ids[i]
		xp[id] = 0
		level[id] = 1
		score[id] = 0
		kills[id] = 0
		pending[id] = []
		game.spawn_tank(id, spawns[i], randf() * TAU)
		_apply_perm(id)
		if game.autotest and perm.has(id):
			print("[autotest] round %d start %d cards=%s hp=%d" % [round_no, id, game.cards_taken[id], game.tanks[id].hp])
	if p_sub == "poly":
		poly.game = game
		poly.local_start(ids, orb_list, bool(rinfo.get("teams", false)))
		game.spawn_props(seed + 1, 10, 10, WORLD.grow(-60), wall_rects, spawns)
	elif p_sub == "trek":
		pass   # карту строит каждый бой
	elif p_sub == "siege":
		game.spawn_props(seed + 1, 18, 10, Rect2(WORLD.size.x * 0.25, WORLD.size.y * 0.2, WORLD.size.x * 0.5, WORLD.size.y * 0.6), wall_rects, spawns)
	else:
		game.spawn_props(seed + 1, 46, 22, WORLD.grow(-60), wall_rects, spawns)
	endless = bool(rinfo.get("endless", false))
	played = 0.0
	_cleared_wave = 0
	_coop_tok += 1
	time_left = cur_len
	zone_active = false
	meteors.clear()
	_events_done.clear()
	_meteor_left = 0.0
	active = true
	game.maybe_show_hint("ffa_arena" if p_sub == "ffa" else p_sub)
	if p_sub == "siege":
		siege.local_start(rinfo["siege"])
		if multiplayer.is_server():
			siege.host_bot_build()
	elif p_sub == "trek":
		trek.local_start(ids, int(rinfo.get("acts", 3)), int(rinfo.get("danger", 1)))
	else:
		game.start_countdown(2.0)
	game.refresh_arena_hud()


func stop() -> void:
	active = false
	my_offers.clear()
	trek.stop()


## Режимы, где люди вместе против врагов: игроки — команда 0, враги — команда 1.
func pve() -> bool:
	return submode in ["coop", "trek"]


func _gen_walls(seed: int, count: int = 26) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var out: Array = []
	var tries := 0
	while out.size() < count and tries < 400:
		tries += 1
		var horiz := r.randf() < 0.5
		var long := r.randf_range(90, 260)
		var thick := r.randf_range(26, 44)
		var size := Vector2(long, thick) if horiz else Vector2(thick, long)
		if r.randf() < 0.25:
			size = Vector2.ONE * r.randf_range(50, 90)
		var pos := Vector2(r.randf_range(80, WORLD.size.x - 80 - size.x), r.randf_range(80, WORLD.size.y - 80 - size.y))
		var rect := Rect2(pos, size)
		var ok := true
		for o in out:
			if o.grow(70).intersects(rect):
				ok = false
				break
		if ok:
			out.append(rect)
	return out


func _random_free_point() -> Vector2:
	for i in 50:
		var p := Vector2(rng.randf_range(50, WORLD.size.x - 50), rng.randf_range(50, WORLD.size.y - 50))
		var ok := true
		for w in wall_rects:
			if w.grow(14).has_point(p):
				ok = false
				break
		if ok:
			return p
	return WORLD.get_center()


func _near_free_point(p: Vector2) -> Vector2:
	for i in 30:
		var q := p + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (20.0 + i * 15.0)
		var ok := true
		for w in wall_rects:
			if w.grow(40).has_point(q):
				ok = false
				break
		if ok:
			return q
	return p


## Точка внутри зоны (с запасом), подальше от стен.
func _zone_point() -> Vector2:
	var r: float = maxf(60.0, minf(zone_radius(), zone_r1 + (zone_radius() - zone_r1) * 0.5) * 0.8)
	for i in 40:
		var p: Vector2 = zone_center + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(0.0, r)
		p = p.clamp(Vector2(50, 50), WORLD.size - Vector2(50, 50))
		var ok := true
		for w in wall_rects:
			if w.grow(40).has_point(p):
				ok = false
				break
		if ok:
			return p
	return zone_center


func find_spawn(avoid_team: int = -1) -> Vector2:
	if zone_active and submode == "ffa":
		# в зоне: появляемся внутри неё, подальше от врагов
		var bz := _zone_point()
		var bzd := -1.0
		for i in 10:
			var q := _zone_point()
			var dq := 99999.0
			for id in game.tanks:
				if not game.tanks[id].dead:
					dq = minf(dq, q.distance_to(game.tanks[id].position))
			if dq > bzd:
				bzd = dq
				bz = q
		return bz
	var best := _random_free_point()
	var best_d := -1.0
	for i in 12:
		var p := _random_free_point()
		var ok := true
		for w in wall_rects:
			if w.grow(40).has_point(p):
				ok = false
				break
		if not ok:
			continue
		var d := 99999.0
		for id in game.tanks:
			if avoid_team != -1 and game.teams.get(id, -1) != avoid_team:
				continue
			if not game.tanks[id].dead:
				d = minf(d, p.distance_to(game.tanks[id].position))
		if d > best_d:
			best_d = d
			best = p
	return best


# ---------- Орбы ----------

func _new_orb(p: Vector2, value: int) -> Array:
	orb_counter += 1
	return [orb_counter, p, value]


func _add_orb_local(o: Array) -> void:
	orbs_node.orbs[o[0]] = [o[1], o[2]]
	if o[2] == 1:
		neutral_count += 1


@rpc("authority", "call_local", "reliable")
func rpc_add_orbs(list: Array) -> void:
	if not active:
		return
	for o in list:
		_add_orb_local(o)


@rpc("authority", "call_local", "reliable")
func rpc_orb_taken(orb_id: int, who: int, p_xp: int, p_level: int, p_score: int) -> void:
	if not active:
		return
	if orbs_node.orbs.has(orb_id):
		if orbs_node.orbs[orb_id][1] == 1:
			neutral_count -= 1
		orbs_node.orbs.erase(orb_id)
	var leveled: bool = p_level > int(level.get(who, 1))
	xp[who] = p_xp
	level[who] = p_level
	score[who] = p_score
	if submode == "siege" and who == multiplayer.get_unique_id():
		game.progress.event("coin")
	if who == multiplayer.get_unique_id():
		Sfx.play("level" if leveled else "pickup", null, -4.0 if leveled else -12.0)
		game.refresh_arena_hud()


func nearest_orb(from: Vector2) -> Variant:
	if not active or orbs_node == null or orbs_node.orbs.is_empty():
		return null
	var best: Variant = null
	var bd := 600.0
	for id in orbs_node.orbs:
		var p: Vector2 = orbs_node.orbs[id][0]
		var d := from.distance_to(p)
		if d < bd:
			bd = d
			best = p
	return best


# ---------- Каждый кадр (хост) ----------

var clock := 0.0   # игровое время (с учётом time_scale), для возрождений


## Замер баланса (`--arena-log`): раз в 20 с — уровень, очки, победы и карточки каждого.
var log_matches := OS.get_cmdline_user_args().has("--arena-log")
var _log_t := 0.0


func _log_tick(delta: float) -> void:
	_log_t += delta
	if not active or _log_t < 20.0:
		return
	_log_t = 0.0
	for id in ranking():
		if game.tanks.has(id):
			print("[alog] %s %d %.0f %d %d %d %d %s" % [submode, round_no, clock, id, int(level.get(id, 1)), int(score[id]), int(kills.get(id, 0)), "+".join(game.cards_taken.get(id, []))])


func _physics_process(delta: float) -> void:
	if log_matches:
		_log_tick(delta)
	clock += delta
	if not active:
		return
	if game.phase == game.Phase.FIGHT:
		time_left -= delta
		played += delta
		if endless and time_left <= 0.0:
			time_left += cur_len
			_events_done.clear()
		_tick_events_local(delta)
	if not multiplayer.is_server() or game.phase != game.Phase.FIGHT:
		return
	if submode == "siege":
		siege.host_tick(delta)
		_host_pickups()
		_host_rams(delta)
		_host_respawns()
		return
	if submode == "poly":
		if time_left <= 0.0:
			active = false
			rpc_arena_over.rpc(score, kills)
			return
		poly.host_tick(delta)
		_host_rams(delta)
		_host_respawns()
		return
	if submode == "ffa":
		_host_events(delta)
		if _host_no_humans(delta):
			return
	if submode == "ffa" and time_left <= 0.0 and lives_per_round == 0:
		active = false
		if rounds_mode:
			_host_round_over()
		else:
			rpc_arena_over.rpc(score, kills)
		return
	if submode == "coop":
		_host_coop()
		_host_meteors(delta)
	if submode == "trek":
		trek.host_tick(delta)
	_host_pickups()
	_host_rams(delta)
	_host_respawns()
	_host_boost(delta)
	_host_crates(delta)
	_topup_timer -= delta
	if _topup_timer <= 0.0:
		_topup_timer = 0.5
		if submode == "ffa" and neutral_count < NEUTRAL_ORBS:
			var list: Array = []
			for i in mini(12, NEUTRAL_ORBS - neutral_count):
				list.append(_new_orb(_random_free_point(), 1))
			rpc_add_orbs.rpc(list)


func _host_pickups() -> void:
	if Engine.get_physics_frames() % 2 == 0:
		return   # танки × орбы — самый долгий перебор на арене; за 1/60 с танк не проскочит
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead or not xp.has(id):
			continue
		var reach: float = t.radius + 14.0
		for orb_id in orbs_node.orbs.keys():
			var o: Array = orbs_node.orbs[orb_id]
			if t.position.distance_squared_to(o[0]) < reach * reach:
				_host_collect(id, orb_id, o[1])


func _host_collect(id: int, orb_id: int, value: int) -> void:
	if submode == "siege":
		siege.coins[id] = int(siege.coins.get(id, 0)) + value
		score[id] += value
		rpc_orb_taken.rpc(orb_id, id, xp[id], level[id], score[id])
		siege.rpc_coins.rpc(siege.coins, siege.upgrades)
		return
	if submode == "ffa" and game.ai_driven(id) and rng.randf() < 0.35:
		value = 0  # боты арены растут медленнее людей
	xp[id] += value
	score[id] += value
	var offers: Array = []
	while xp[id] >= xp_needed(level[id]):
		xp[id] -= xp_needed(level[id])
		level[id] += 1
		if level[id] == Cards.CLASS_LEVEL and game.stats[id]["class"] == "" and not game.class_pool_for(id).is_empty():
			offers.append(game.class_pool_for(id))  # выбор класса вместо карточки
		else:
			offers.append(Cards.random_options(game.pick_count(), rng, game.cards_taken.get(id, []), game.card_pool_for(id), Cards.RARE_CHANCE))
	rpc_orb_taken.rpc(orb_id, id, xp[id], level[id], score[id])
	for opts in offers:
		if game.ai_driven(id):
			rpc_arena_card.rpc(id, opts[rng.randi_range(0, opts.size() - 1)])
		else:
			pending[id].append(opts)
			if id == multiplayer.get_unique_id():
				rpc_offer(opts)
			else:
				rpc_offer.rpc_id(id, opts)


func _host_boost(delta: float) -> void:
	# ускорение сжигает энергию и оставляет её позади (как в змейке)
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead or not t.boosting or int(xp.get(id, 0)) <= 0 or int(t.st.get("boost_cheap", 0)) > 0:
			_boost_acc[id] = 0.0
			continue
		_boost_acc[id] = _boost_acc.get(id, 0.0) + delta
		if _boost_acc[id] >= BOOST_DRAIN:
			_boost_acc[id] = 0.0
			xp[id] -= 1
			var back: Vector2 = t.position - Vector2.RIGHT.rotated(t.rotation) * (t.radius + 16.0)
			rpc_add_orbs.rpc([_new_orb(back, 1)])
			rpc_xp.rpc(id, xp[id], level[id])


@rpc("authority", "call_local", "reliable")
func rpc_xp(id: int, p_xp: int, p_level: int) -> void:
	xp[id] = p_xp
	level[id] = p_level
	if id == multiplayer.get_unique_id():
		game.refresh_arena_hud()


func _host_crates(delta: float) -> void:
	_crate_timer -= delta
	if _crate_timer <= 0.0:
		_crate_timer = CRATE_EVERY
		if orbs_node.crates.size() < MAX_CRATES:
			crate_counter += 1
			var kind := "repair" if rng.randf() < 0.5 else "overdrive"
			rpc_crate_add.rpc(crate_counter, _random_free_point(), kind)
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead:
			continue
		for cid in orbs_node.crates.keys():
			if t.position.distance_to(orbs_node.crates[cid][0]) < t.radius + 16.0:
				rpc_crate_taken.rpc(cid, id)
				break


@rpc("authority", "call_local", "reliable")
func rpc_crate_add(cid: int, p: Vector2, kind: String) -> void:
	if active:
		orbs_node.crates[cid] = [p, kind]


@rpc("authority", "call_local", "reliable")
func rpc_crate_taken(cid: int, id: int) -> void:
	if not active or not orbs_node.crates.has(cid) or not game.tanks.has(id):
		return
	var kind: String = orbs_node.crates[cid][1]
	var p: Vector2 = orbs_node.crates[cid][0]
	orbs_node.crates.erase(cid)
	var t: Node2D = game.tanks[id]
	Sfx.play("crate", p)
	if kind == "repair":
		t.hp = minf(float(t.st["max_hp"]), t.hp + float(t.st["max_hp"]) * (0.25 if submode == "trek" else 0.5))
		game.spawn_fx(p, 40.0, Color("7ee081"), 0.4, false)
	else:
		t.overdrive_left = 8.0
		game.spawn_fx(p, 40.0, Color("ff9a3d"), 0.4, false)
	if id == multiplayer.get_unique_id():
		game.flash_text("Ремкомплект" if kind == "repair" else "Перегрузка! 8 сек")


## Таран бьёт разгоном, а не касанием: урон зависит от скорости сближения, после удара танки разлетаются,
## и того же врага можно ударить снова только через RAM_PAUSE. Раньше урон шёл дважды в секунду, пока танки
## просто стоят вплотную, и отцепиться от быстрого тарана было нельзя.
const RAM_PAUSE := 1.0
const RAM_FULL := 220.0      # сближение (пикс/с), с которого удар бьёт в полную силу
const RAM_MIN := 50.0        # медленнее — уже не разгон
const RAM_WEAK := 0.5        # доля урона у самого слабого удара
const RAM_PUSH := 520.0      # отбрасывание жертвы
const RAM_RECOIL := 330.0    # отдача самому тарану
const RAM_DAZE := [0.74, 0.45]  # после удара таран на миг теряет ход (доля, секунд): жертва у стены успевает выскочить
const RAM_POLY := 0.7        # «Полигон»: разлёт меньше и без оглушения — у сборки тарана почти нет пушки
const RAM_CAP := 0.3         # один удар снимает не больше этой доли полного здоровья: прокачанный таран не убивает за два касания
const RAM_PHASE := 0.65      # неуязвимый в ускорении («Мираж», «Призрак») бьёт корпусом слабее
var _ram_v: Dictionary = {}     # id -> [где был, сглаженная скорость]
var _ram_next: Dictionary = {}  # таран -> {жертва: когда можно ударить снова}


func _track_speed(delta: float) -> void:
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		var m: Array = _ram_v.get(id, [t.position, Vector2.ZERO])
		var v: Vector2 = (t.position - m[0]) / maxf(delta, 0.001)
		if t.dead or v.length() > 1600.0:
			m[1] = Vector2.ZERO   # появление или телепорт — не разгон
		else:
			m[1] = (m[1] as Vector2).lerp(v, minf(1.0, delta * 12.0))
		m[0] = t.position
		_ram_v[id] = m


## Удар корпусом. Возвращает false, если это было только касание.
func _host_ram_hit(id: int, oid: int, ram: float) -> bool:
	var t: Node2D = game.tanks[id]
	var o: Node2D = game.tanks[oid]
	var dir: Vector2 = (o.position - t.position).normalized()
	var closing: float = ((_ram_v[id][1] as Vector2) - (_ram_v[oid][1] as Vector2)).dot(dir)
	# бьёт тот, кто наехал сам. Без разгона — только если давит носом, и вполсилы
	if (closing < RAM_MIN or (_ram_v[id][1] as Vector2).dot(dir) < RAM_MIN * 0.5) and Vector2.RIGHT.rotated(t.rotation).dot(dir) < 0.6:
		return false
	var k := lerpf(RAM_WEAK, 1.0, clampf((closing - RAM_MIN) / (RAM_FULL - RAM_MIN), 0.0, 1.0))
	if not _ram_next.has(id):
		_ram_next[id] = {}
	_ram_next[id][oid] = clock + RAM_PAUSE
	var kick := maxf(k, 0.75) * (RAM_POLY if submode == "poly" else 1.0)   # разлетаются и после слабого удара: у жертвы есть миг уйти
	game.rpc_status.rpc(oid, 0.0, 0.0, 0.0, dir * RAM_PUSH * kick)
	game.rpc_status.rpc(id, RAM_DAZE[0], 0.0 if submode == "poly" else RAM_DAZE[1], 0.0, -dir * RAM_RECOIL * kick)
	if t.boosting and int(t.st.get("phase_boost", 0)) > 0:
		k *= RAM_PHASE
	var dmg := ram * k * (1.0 - float(o.st.get("ram_res", 0.0)))
	if submode == "poly":   # в «Арене» и «Обороне» удар и так не больше 40
		dmg = minf(dmg, float(o.st["max_hp"]) * RAM_CAP)
	ramming = true
	game.host_damage(oid, dmg, id)
	ramming = false
	if lab:
		lab.on_ram(id, ram * k)
	return true


func _host_rams(delta: float) -> void:
	_track_speed(delta)
	# как в змейке: врезаться головой в чужой хвост больно
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead:
			continue
		_ram_cd[id] = maxf(0.0, _ram_cd.get(id, 0.0) - delta)
		if _ram_cd[id] > 0.0:
			continue
		var ram: float = float(game.stats[id]["ram_dmg"])
		for oid in game.tanks:
			if oid == id or game.tanks[oid].dead or game.same_team(id, oid):
				continue
			var o: Node2D = game.tanks[oid]
			if ram > 0.0:
				# Таран: бьёт корпусом и не боится хвостов
				if t.position.distance_to(o.position) < t.radius + o.radius + 6.0 and clock >= float(_ram_next.get(id, {}).get(oid, 0.0)):
					if _host_ram_hit(id, oid, ram):
						break
				continue
			for wp in o.wagon_positions:
				if t.position.distance_to(wp) < t.radius + 12.0 * o.size_k:
					_ram_cd[id] = 0.6
					game.host_damage(id, 30.0, oid)
					break
			if _ram_cd[id] > 0.0:
				break


## Раунд на жизнях: люди выбыли насовсем, остались одни боты. Доигрывать за ними нечего —
## побеждает бот, у которого больше жизней (при равенстве — очков).
var _alone := 0.0


func _host_no_humans(delta: float) -> bool:
	if not (lives_per_round > 0 or zone_active):
		return false
	var humans: Array = _round_ids.filter(func(id): return not game.ai_driven(id) and game.tanks.has(id))
	if humans.is_empty() or humans.any(func(id): return not game.tanks[id].dead or _respawn_at.has(id)):
		_alone = 0.0
		return false
	_alone += delta
	if _alone < 4.0:
		return false
	_alone = 0.0
	active = false
	var best := 0
	for id in ranking():
		if not game.ai_driven(id) or game.tanks[id].dead and not _respawn_at.has(id):
			continue
		if best == 0 or int(lives.get(id, 0)) > int(lives.get(best, 0)):
			best = id
	if best == 0:
		best = ranking()[0]
	if rounds_mode:
		_host_round_over(best)
	else:
		rpc_arena_over.rpc(score, kills)
	return true


func _host_respawns() -> void:
	var now := clock
	for id in _respawn_at.keys():
		var picking: bool = not pending.get(id, []).is_empty() and now < _respawn_at[id] + 12.0
		if now >= _respawn_at[id] and not picking:
			_respawn_at.erase(id)
			if game.tanks.has(id) and submode == "siege":
				var tm: int = int(game.teams.get(id, 0))
				if game.autotest:
					print("[siege] respawn %d" % id)
				rpc_arena_respawn.rpc(id, _near_free_point(siege.spawn_point(tm, rng.randi_range(0, 3))), false)
			elif game.tanks.has(id):
				rpc_arena_respawn.rpc(id, find_spawn(1 - int(game.teams.get(id, 0)) if submode == "poly" and poly_teams else -1), submode != "poly")


var lab: Node = null   # стенд class_lab.gd: гибель считает он


func host_on_death(victim: int, attacker: int) -> void:
	if lab:
		lab.on_death(victim)
		return
	if submode == "coop":
		_coop_on_death(victim, attacker)
		return
	if submode == "trek":
		trek.host_on_death(victim, attacker)
		return
	if submode == "siege":
		siege.host_on_death(victim, attacker)
		return
	if submode == "poly":
		poly.host_on_death(victim, attacker)
		_respawn_at[victim] = clock + RESPAWN_TIME
		return
	if not active:
		return  # раунд уже решён, идёт пауза перед итогами: добитые в неё танки ничего не меняют
	var leader_before := ranking()
	_wagon_pool.erase(victim)
	if attacker != victim and game.tanks.has(attacker) and not game.tanks[attacker].dead and submode == "ffa":
		rpc_wagon_gain.rpc(attacker)  # за уничтоженного врага — вагончик
	if attacker != victim and kills.has(attacker):
		kills[attacker] += 1
		score[attacker] += KILL_SCORE
		if leader_before.size() > 0 and leader_before[0] == victim and score[victim] > 0:
			score[attacker] += BOUNTY_SCORE  # награда за голову лидера
	var t: Node2D = game.tanks[victim]
	if bosses.has(victim):
		# Страж: много энергии и бонус убийце
		if score.has(attacker):
			score[attacker] += 25
		var drop: Array = []
		for i in 30:
			var off := Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(20, 160)
			drop.append(_new_orb((t.position + off).clamp(Vector2(40, 40), WORLD.size - Vector2(40, 40)), 2))
		rpc_add_orbs.rpc(drop)
		rpc_scores.rpc(score, kills)
		var vid := victim
		var gen: int = game.world_gen
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if active and gen == game.world_gen:   # в новом бою номера врагов те же
				rpc_remove_enemy.rpc(vid))
		return
	var n: int = 5 + int(level.get(victim, 1)) * 2
	var list: Array = []
	for i in n:
		var off := Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(10, 40 + n * 3)
		var p: Vector2 = (t.position + off).clamp(Vector2(40, 40), WORLD.size - Vector2(40, 40))
		list.append(_new_orb(p, 2))
	rpc_add_orbs.rpc(list)
	rpc_scores.rpc(score, kills)
	if lives_per_round > 0 and lives.has(victim):
		lives[victim] = int(lives[victim]) - 1
		rpc_lives.rpc(lives)
		var left: Array = lives.keys().filter(func(i): return int(lives[i]) > 0)
		if left.size() <= 1:
			active = false
			var win: int = left[0] if left.size() == 1 else (ranking()[0] if ranking().size() > 0 else victim)
			# небольшая пауза, чтобы увидеть последний взрыв
			get_tree().create_timer(1.2 / Engine.time_scale).timeout.connect(func() -> void: _host_round_over(win))
			return
		if int(lives[victim]) <= 0 and not zone_active:
			return  # выбыл до конца раунда; в зоне ещё проверим ниже, не остался ли кто-то один
	if zone_active and submode == "ffa":
		# финал с зоной: возрождений нет — выживает сильнейший
		var alive: Array = []
		for id in _round_ids:
			if game.tanks.has(id) and (not game.tanks[id].dead or _respawn_at.has(id)):
				alive.append(id)  # погибший до зоны ещё вернётся
		if alive.size() <= 1:
			active = false
			var w: int = alive[0] if alive.size() == 1 else (ranking()[0] if ranking().size() > 0 else victim)
			if alive.size() == 1 and score.has(w):
				score[w] += 20  # последний выживший
				rpc_scores.rpc(score, kills)
			get_tree().create_timer(1.2 / Engine.time_scale).timeout.connect(func() -> void:
				if rounds_mode:
					_host_round_over(w)
				elif game.phase == game.Phase.FIGHT:
					rpc_arena_over.rpc(score, kills))
		return
	_respawn_at[victim] = clock + RESPAWN_TIME


@rpc("authority", "call_local", "reliable")
func rpc_scores(s: Dictionary, k: Dictionary) -> void:
	score = s
	kills = k
	game.refresh_arena_hud()


## «Арена»: попадание по вагончику — урон ему, а не танку. Набрал WAGON_HP — вагончик отваливается.
func host_wagon_hit(id: int, wp: Vector2, dmg: float) -> void:
	var t: Node2D = game.tanks.get(id)
	if t == null:
		return
	var hp: float = WAGON_HP * float(t.st.get("wagon_hp", 1.0))
	var pool: float = float(_wagon_pool.get(id, 0.0)) + dmg
	if pool >= hp:
		pool -= hp
		game.rpc_wagon_broken.rpc(id, wp)
		if int(t.st.get("wagon_regen", 0)) > 0:
			get_tree().create_timer(12.0).timeout.connect(func() -> void:
				if active and game.tanks.has(id) and not game.tanks[id].dead and game.tanks[id].wagons_lost > 0:
					rpc_wagon_gain.rpc(id))
	else:
		game.rpc_float.rpc(wp + Vector2(0, -16), "-%d" % int(dmg), Color(1, 0.8, 0.5))
	_wagon_pool[id] = pool


@rpc("authority", "call_local", "reliable")
func rpc_wagon_gain(id: int) -> void:
	var t: Node2D = game.tanks.get(id)
	if t == null:
		return
	if t.wagons_lost > 0:
		t.wagons_lost -= 1
	else:
		var s: Dictionary = game.stats.get(id, {})
		if t.wagons >= MAX_WAGONS + int(s.get("wagon_cap", 0)):
			return
		bonus_w[id] = int(bonus_w.get(id, 0)) + 1
		t.set_growth(t.size_k, t.wagons + 1)
	t._update_wagons()
	if id == multiplayer.get_unique_id():
		game.float_text(t.position + Vector2(0, -40), "+вагончик", Color(0.6, 1, 0.6))
	game.refresh_arena_hud()


@rpc("authority", "call_local", "reliable")
func rpc_arena_respawn(id: int, pos: Vector2, reset: bool) -> void:
	if not game.tanks.has(id):
		return
	if reset:
		xp[id] = 0  # карточки и уровень остаются, теряется только накопленная энергия
	game.clear_effects(id)
	var t: Node2D = game.tanks[id]
	var k: float = t.size_k
	var wag: int = t.wagons
	t.reset_state(game.stats[id], pos, randf() * TAU)
	t.set_growth(k, wag)
	if id == multiplayer.get_unique_id():
		game.center_label.text = ""
		game.killer_id = 0
	game.refresh_arena_hud()


# ---------- Карточки ----------

@rpc("authority", "call_local", "reliable")
func rpc_offer(options: Array) -> void:
	my_offers.append(options)
	game.refresh_arena_hud()
	if game.autopilot:
		get_tree().create_timer(0.3).timeout.connect(func() -> void: choose(rng.randi_range(0, options.size() - 1)))


func choose(idx: int) -> void:
	if my_offers.is_empty():
		return
	var opts: Array = my_offers.pop_front()
	# шлём саму карточку, а не номер: хост проверит, что она была в нашем предложении
	rpc_arena_pick.rpc_id(1, str(opts[clampi(idx, 0, opts.size() - 1)]))
	game.refresh_arena_hud()


@rpc("any_peer", "call_local", "reliable")
func rpc_arena_pick(card_id: String) -> void:
	if not multiplayer.is_server() or not (active or rounds_mode):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if not pending.has(sender) or pending[sender].is_empty():
		return
	var found := -1
	for i in pending[sender].size():
		if pending[sender][i].has(card_id):
			found = i
			break
	if found == -1:
		print(tr("[cards] отклонён выбор %s от %d: нет в предложениях") % [card_id, sender])
		_send_offers(sender)
		return
	pending[sender].remove_at(found)
	rpc_arena_card.rpc(sender, trek.resolve(card_id) if submode == "trek" else card_id)
	_send_offers(sender)


## Хост → игрок: точный список его невыбранных предложений (чтобы экран не расходился с хостом).
func _send_offers(id: int) -> void:
	var list: Array = pending.get(id, []).duplicate(true)
	if id == multiplayer.get_unique_id():
		rpc_set_offers(list)
	elif multiplayer.get_peers().has(id):
		rpc_set_offers.rpc_id(id, list)


@rpc("authority", "call_local", "reliable")
func rpc_set_offers(list: Array) -> void:
	my_offers = list
	game.refresh_arena_hud()


@rpc("authority", "call_local", "reliable")
func rpc_arena_card(id: int, card_id: String) -> void:
	if not game.tanks.has(id):
		return
	if submode == "poly":
		poly.apply_class(id, card_id)
		return
	if TrekScript.INSTANT.has(card_id):
		trek.take(id, card_id)
		if id == multiplayer.get_unique_id():
			Sfx.play("card_pick")
		game.refresh_arena_hud()
		return
	var s: Dictionary = game.stats[id]
	var old_max: float = s["max_hp"]
	var old_shield := int(s["shield"])
	Cards.apply(s, card_id)
	var t: Node2D = game.tanks[id]
	if not t.dead:
		t.hp = maxf(1.0, t.hp + float(s["max_hp"]) - old_max)  # «Стеклянная пушка» не должна убивать раненого
		t.shield_left += int(s["shield"]) - old_shield  # все карточки со щитом действуют сразу
	game.cards_taken[id].append(card_id)
	if (rounds_mode and submode == "ffa") or submode in ["siege", "trek"]:
		_add_perm(id, card_id)
	var n: int = game.cards_taken[id].size()
	var wag: int = 0 if submode == "siege" else mini(n + int(s["wagon_extra"]) + int(bonus_w.get(id, 0)), MAX_WAGONS + int(s["wagon_cap"]))
	if submode != "trek":   # в походе карточек много: танк остаётся своего размера и без вагончиков
		t.set_growth(1.0 + minf(n, 12) * 0.05, wag)
	if id == multiplayer.get_unique_id():
		Sfx.play("card_pick")
		var head := "Класс: " if card_id.begins_with("cls_") else "+ "
		game.flash_text(head + Cards.get_card(card_id)["name"])
	if submode == "trek":
		trek.take(id, card_id)
	if id == multiplayer.get_unique_id() and not card_id.begins_with("tk_"):
		game.progress.event("card")
		if card_id.begins_with("syn_"):
			game.progress.event("synergy")
	if game.autotest:
		print(tr("[autotest] arena %s взял %s (уровень %d)") % [id, card_id, level.get(id, 0)])
	game.refresh_arena_hud()


# ---------- Раунды арены ----------

## Постоянные карточки (взятые между раундами) переживают смерть и раунды.
func _apply_perm(id: int) -> void:
	var list: Array = perm.get(id, [])
	if list.is_empty() or not game.tanks.has(id):
		return
	var s: Dictionary = Cards.base_stats()
	for c in list:
		Cards.apply(s, c)
	game.stats[id] = s
	game.cards_taken[id] = list.duplicate()
	var t: Node2D = game.tanks[id]
	t.st = s
	t.hp = float(s["max_hp"])
	t.shield_left = int(s["shield"])
	t.ammo = int(s["ammo"])
	var n: int = list.size()
	if submode == "trek":
		return
	t.set_growth(1.0 + minf(n, 12) * 0.05, 0 if submode == "siege" else mini(n + int(s["wagon_extra"]) + int(bonus_w.get(id, 0)), MAX_WAGONS + int(s["wagon_cap"])))


@rpc("authority", "call_local", "reliable")
func rpc_lives(l: Dictionary) -> void:
	lives = l
	game.refresh_arena_hud()


func _host_round_over(forced_winner: int = 0) -> void:
	if game.phase == game.Phase.MATCH_OVER:
		return  # хост успел закончить матч
	_respawn_at.clear()
	var order := ranking()
	var winner: int = forced_winner if forced_winner != 0 else (order[0] if order.size() > 0 else 0)
	round_wins[winner] = int(round_wins.get(winner, 0)) + 1
	_last_winner = winner
	perm_offers.clear()
	for id in _round_ids:
		if id == winner or not game.tanks.has(id):
			continue
		var opts: Array = Cards.random_options(game.pick_count(), rng, perm.get(id, []), game.card_pool_for(id), Cards.RARE_CHANCE)
		if game.ai_driven(id):
			_add_perm(id, opts[rng.randi_range(0, opts.size() - 1)])
		else:
			perm_offers[id] = opts
	_send_round_over()
	if game.rules.locked and limit_hit():
		var gen: int = game.world_gen
		await get_tree().create_timer(4.0).timeout
		if gen == game.world_gen and game.phase == game.Phase.MATCH_OVER:
			host_finish_rounds()


## Кто-то набрал заданное число побед в раундах.
func limit_hit() -> bool:
	var n: int = game.rules.lim("wins", 0)
	return n > 0 and round_wins.values().any(func(w): return int(w) >= n)


func _send_round_over() -> void:
	rpc_round_over.rpc(score, kills, round_wins, _last_winner, round_no, perm)
	for id in perm_offers:
		if id == multiplayer.get_unique_id():
			rpc_perm_offer(perm_offers[id])
		else:
			rpc_perm_offer.rpc_id(id, perm_offers[id])


func _add_perm(id: int, card: String) -> void:
	if not perm.has(id):
		perm[id] = []
	perm[id].append(card)


@rpc("authority", "call_local", "reliable")
func rpc_round_over(s: Dictionary, k: Dictionary, wins: Dictionary, winner: int, no: int, p_perm: Dictionary) -> void:
	score = s
	kills = k
	round_wins = wins
	perm = p_perm.duplicate(true)
	active = false
	my_offers.clear()
	game.show_round_over(winner, no)


@rpc("authority", "call_local", "reliable")
func rpc_perm_offer(opts: Array) -> void:
	my_perm_offer = opts
	game.refresh_round_panel()
	if game.autopilot:
		get_tree().create_timer(0.3).timeout.connect(func() -> void: choose_perm(rng.randi_range(0, opts.size() - 1)))


func choose_perm(idx: int) -> void:
	if my_perm_offer.is_empty():
		return
	my_perm_offer = []
	rpc_perm_pick.rpc_id(1, idx)
	game.refresh_round_panel()


@rpc("any_peer", "call_local", "reliable")
func rpc_perm_pick(idx: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if not perm_offers.has(sender):
		return
	var opts: Array = perm_offers[sender]
	perm_offers.erase(sender)
	_add_perm(sender, opts[clampi(idx, 0, opts.size() - 1)])
	rpc_perm_state.rpc(perm, perm_offers.keys())


## Хосту и всем: кто ещё выбирает карточку.
@rpc("authority", "call_local", "reliable")
func rpc_perm_state(p_perm: Dictionary, waiting: Array) -> void:
	perm = p_perm.duplicate(true)
	game.round_waiting = waiting
	game.refresh_round_panel()


## Хост: следующий раунд. Кто не успел выбрать — получает случайную карточку.
func host_next_round() -> void:
	if limit_hit():
		game.rules.host_extend("wins", int(round_wins.values().max()))
	for id in perm_offers.keys():
		var opts: Array = perm_offers[id]
		_add_perm(id, opts[rng.randi_range(0, opts.size() - 1)])
	perm_offers.clear()
	# кто не успел разобрать карточки за уровни — получает случайные
	for id in pending.keys():
		for opts in pending[id]:
			_add_perm(id, opts[rng.randi_range(0, opts.size() - 1)])
		pending[id] = []
	var ids: Array = []
	for id in _round_ids:
		if game.ai_driven(id) or id == 1 or multiplayer.get_peers().has(id):
			ids.append(id)
	round_no += 1
	_host_launch(ids, _round_names, "ffa")


## Хост: закончить серию раундов — итоги по победам в раундах.
## Невыбранные карточки остаются у хоста: если решат играть дальше, их предложат снова.
func host_finish_rounds() -> void:
	rpc_rounds_final.rpc(round_wins, round_no)


@rpc("authority", "call_local", "reliable")
func rpc_rounds_final(wins: Dictionary, no: int) -> void:
	round_wins = wins
	active = false
	my_perm_offer = []
	my_offers.clear()
	game.hide_round_panel()
	game.show_rounds_final(no)


# ---------- Конец ----------

## Хост: закончить матч сейчас и показать итоги.
func host_finish() -> void:
	active = false
	if submode == "coop":
		rpc_coop_over.rpc(wave, score, kills, 2)
	elif submode == "trek":
		trek.host_finish()
	elif rounds_mode:
		host_finish_rounds()
	else:
		rpc_arena_over.rpc(score, kills)


## Хост: играем дальше после итогов — счёт, карточки и постройки те же.
func host_continue() -> void:
	if submode == "trek":
		trek.host_continue()
		return
	if submode == "siege":
		if siege.limit_hit():
			game.rules.host_extend("wins", siege.team_wins.max())
			siege.rounds_from = siege.round_no
		siege.host_continue()
		return
	if rounds_mode:
		if limit_hit():
			game.rules.host_extend("wins", int(round_wins.values().max()))
		if perm_offers.is_empty():
			host_next_round()
		else:
			_send_round_over()  # проигравшие раунд ещё не взяли карточки
		return
	if submode == "coop" and game.rules.lim("waves", 0) > 0 and wave >= game.rules.lim("waves", 0):
		game.rules.host_extend("waves", wave)
	var fresh: bool = submode != "coop" and time_over()
	_wave_pending = false
	_coop_tok += 1
	rpc_arena_continue.rpc(fresh)
	for id in game.tanks:
		if submode != "coop" and game.tanks[id].dead and not _respawn_at.has(id) and not bosses.has(id):
			_respawn_at[id] = clock
	game.rejoin.host_resume_waiting()
	for id in pending:
		if int(id) > 0 and not game.ai_driven(id):
			_send_offers(id)


## Матч на время доигран: часы вышли или в зоне остался один.
func time_over() -> bool:
	return time_left <= 0.0 or zone_active


## fresh — часы и события начинаются заново, иначе идём с того же места.
@rpc("authority", "call_local", "reliable")
func rpc_arena_continue(fresh: bool) -> void:
	if game.phase != game.Phase.MATCH_OVER:
		return  # вернувшийся и ждущий получит снимок
	game.close_over()
	if fresh:
		time_left = cur_len
		zone_active = false
		_events_done.clear()
	meteors.clear()
	_meteor_left = 0.0
	active = true
	game.start_countdown(3.0)
	game.refresh_arena_hud()


@rpc("authority", "call_local", "reliable")
func rpc_arena_over(s: Dictionary, k: Dictionary) -> void:
	score = s
	kills = k
	active = false
	my_offers.clear()
	var order := ranking()
	game.show_arena_over(order)


# ---------- События арены ----------

func _host_events(delta: float) -> void:
	var elapsed := cur_len - time_left
	var plan := [[0.25, "meteors"], [0.48, "guardian"], [0.68, "meteors2"]] + ([] if endless else [[0.78, "zone"]])
	for e in plan:
		if elapsed >= cur_len * e[0] and not _events_done.has(e[1]):
			_events_done[e[1]] = true
			match e[1]:
				"meteors", "meteors2":
					rpc_event.rpc("meteors")
					_meteor_left = 14.0
				"guardian":
					_enemy_counter += 1
					var s := Cards.base_stats()
					s["max_hp"] = 700.0
					s["shots"] = 3
					s["spread"] = 0.25
					s["damage"] = 26.0
					s["bullet_size"] = 9.0
					s["cooldown"] = 0.5
					s["ammo"] = 8
					s["speed"] = 90.0
					rpc_spawn_guardian.rpc(game.BOT_ID + 500 + _enemy_counter, _near_free_point(WORLD.get_center()), s)
				"zone":
					if lives_per_round > 0:
						# раунд на жизнях: зона сжимается почти в точку, чтобы раунд не тянулся вечно
						rpc_zone_start.rpc(WORLD.get_center(), WORLD.size.length() / 2.0, 90.0, 75.0)
					else:
						rpc_zone_start.rpc(WORLD.get_center(), WORLD.size.length() / 2.0, 380.0, time_left * 0.85)
	_host_meteors(delta)
	# урон вне зоны
	_host_zone_damage(delta)


func _host_meteors(delta: float) -> void:
	# метеоритный дождь: точки рядом с танками
	if _meteor_left > 0.0:
		_meteor_left -= delta
		_meteor_tick -= delta
		if _meteor_tick <= 0.0:
			_meteor_tick = 0.35
			var alive: Array = game.tanks.values().filter(func(t): return not t.dead)
			if alive.size() > 0:
				var target: Node2D = alive[rng.randi_range(0, alive.size() - 1)]
				var p: Vector2 = target.position + Vector2(rng.randf_range(-160, 160), rng.randf_range(-160, 160))
				_meteor_counter += 1
				rpc_meteor.rpc(_meteor_counter, p.clamp(Vector2(30, 30), WORLD.size - Vector2(30, 30)))


func _host_zone_damage(delta: float) -> void:
	if zone_active:
		_zone_tick -= delta
		if _zone_tick <= 0.0:
			_zone_tick = 0.5
			for id in game.tanks:
				var t: Node2D = game.tanks[id]
				if not t.dead and t.position.distance_to(zone_center) > zone_radius():
					game.host_damage(id, ZONE_DPS * 0.5, id, true)


func _tick_events_local(delta: float) -> void:
	if zone_active:
		zone_t += delta
	for id in meteors.keys():
		meteors[id][1] -= delta
		if meteors[id][1] <= 0.0:
			var p: Vector2 = meteors[id][0]
			meteors.erase(id)
			game.spawn_fx(p, METEOR_RADIUS, Color("ff6a2a"), 0.45, true)
			game.spawn_fx(p, METEOR_RADIUS * 1.3, Color.WHITE, 0.3, false)
			Sfx.play("boom", p)
			game.shake(7.0, p)
			if multiplayer.is_server():
				game.host_explosion(p, 0, METEOR_DMG, METEOR_RADIUS, -1, true)


func zone_radius() -> float:
	return lerpf(zone_r0, zone_r1, clampf(zone_t / zone_dur, 0.0, 1.0))


@rpc("authority", "call_local", "reliable")
func rpc_event(kind: String) -> void:
	match kind:
		"meteors":
			game.flash_text("Метеоритный дождь!")
	Sfx.play("level", null, -6.0)


@rpc("authority", "call_local", "reliable")
func rpc_meteor(id: int, p: Vector2) -> void:
	meteors[id] = [p, METEOR_DELAY]


@rpc("authority", "call_local", "reliable")
func rpc_zone_start(c: Vector2, r0: float, r1: float, dur: float) -> void:
	zone_active = true
	zone_center = c
	zone_r0 = r0
	zone_r1 = r1
	zone_dur = dur
	zone_t = 0.0
	game.flash_text("Зона сужается! Возрождений больше нет" if submode == "ffa" else "Зона сужается!", 2.0)
	Sfx.play("level", null, -6.0)


@rpc("authority", "call_local", "reliable")
func rpc_spawn_guardian(id: int, pos: Vector2, s: Dictionary) -> void:
	game.players.append(id)
	game.stats[id] = s
	game.cards_taken[id] = []
	game.names[id] = "Страж"
	bosses[id] = "guardian"
	game.spawn_tank(id, pos, 0.0)
	game.tanks[id].set_growth(2.2, 8)
	game.flash_text("В центре появился Страж!")
	Sfx.play("level", null, -6.0)


# ---------- Оборона (кооператив против волн) ----------

func _coop_humans() -> Array:
	var out: Array = []
	for id in game.tanks:
		if game.teams.get(id, -1) == 0:
			out.append(id)
	return out


## Играет один: спасти его некому.
func coop_solo() -> bool:
	return submode == "coop" and _coop_humans().size() == 1


func _coop_enemies_alive() -> int:
	var n := 0
	for id in game.tanks:
		if game.teams.get(id, -1) == 1 and not game.tanks[id].dead:
			n += 1
	return n


func _host_coop() -> void:
	if _wave_pending or _coop_enemies_alive() > 0:
		return
	_wave_pending = true
	_coop_tok += 1
	var tok := _coop_tok
	if wave > _cleared_wave:
		# волна отбита: всем по карточке (после 5-й — класс), павшие возвращаются
		_cleared_wave = wave
		if wave % 5 == 0:
			coop_spare = 1
		rpc_wave_cleared.rpc(wave)
		for id in _coop_humans():
			var opts: Array = game.class_pool_for(id) if (wave == Cards.CLASS_LEVEL and game.stats[id]["class"] == "" and not game.class_pool_for(id).is_empty()) else Cards.random_options(game.pick_count(), rng, game.cards_taken.get(id, []), game.card_pool_for(id), Cards.RARE_CHANCE)
			if game.ai_driven(id):
				rpc_arena_card.rpc(id, opts[rng.randi_range(0, opts.size() - 1)])
			else:
				pending[id].append(opts)
				if id == multiplayer.get_unique_id():
					rpc_offer(opts)
				else:
					rpc_offer.rpc_id(id, opts)
			if wave % 5 == 0:
				# трофей босса: дополнительный выбор — новая способность
				var ab: Array = []
				for c in Cards.CARDS:
					if str(c["id"]).begins_with("ab_") and str(c["id"]).substr(3) != str(game.stats[id].get("ability", "")):
						ab.append(c["id"])
				ab = Cards.enabled(ab)
				var tro: Array = []
				while tro.size() < 3 and not ab.is_empty():
					tro.append(ab.pop_at(rng.randi_range(0, ab.size() - 1)))
				if tro.is_empty():
					pass  # хост выключил все способности — трофея нет
				elif game.ai_driven(id):
					rpc_arena_card.rpc(id, tro[0])
				else:
					pending[id].append(tro)
					if id == multiplayer.get_unique_id():
						rpc_offer(tro)
					else:
						rpc_offer.rpc_id(id, tro)
			if game.tanks[id].dead:
				rpc_arena_respawn.rpc(id, _near_free_point(_team_center(0)), false)
			else:
				rpc_heal_full.rpc(id)
	if game.rules.lim("waves", 0) > 0 and wave >= game.rules.lim("waves", 0):
		# сколько просили, столько отбили; карточки за волну возьмут, если решат играть дальше
		active = false
		rpc_coop_over.rpc(wave, score, kills, 1)
		return
	# пауза между волнами: минимум 2 с (и ещё 3 с отсчёта), и ждём, пока люди выберут карточки (не дольше 45 с)
	var waited := 0.0
	var gen: int = game.world_gen
	while waited < 45.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if not active or gen != game.world_gen or tok != _coop_tok:
			return
		var picking := false
		for id in _coop_humans():
			if not game.ai_driven(id) and not pending.get(id, []).is_empty():
				picking = true
		if waited >= 2.0 and not picking:
			break
	if not active:
		return
	# все выбрали — короткий отсчёт, чтобы успеть приготовиться
	for c in [3, 2, 1]:
		rpc_wave_countdown.rpc(wave + 1, c)
		await get_tree().create_timer(1.0).timeout
		if not active or gen != game.world_gen or tok != _coop_tok:
			return
	_spawn_wave(wave + 1)
	_wave_pending = false


@rpc("authority", "call_local", "reliable")
func rpc_wave_countdown(next_wave: int, sec: int) -> void:
	game.flash_text(tr("Волна %d через %d…") % [next_wave, sec], 1.1)


func _team_center(t: int) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for id in game.tanks:
		if game.teams.get(id, -1) == t and not game.tanks[id].dead:
			sum += game.tanks[id].position
			n += 1
	return sum / n if n > 0 else WORLD.get_center()


var debug_start_wave := 0

const WAVE_NEAR := 760.0   # ближе враги появились бы прямо на экране
const WAVE_FAR := 1150.0   # дальше их пришлось бы искать по всей карте

## Где появится враг волны: сразу за краем экрана у кого-то из игроков, но ни к кому не вплотную.
func _wave_spawn() -> Vector2:
	var best := Vector2.INF
	var best_miss := INF
	for i in 24:
		var p := _random_free_point()
		if wall_rects.any(func(w) -> bool: return w.grow(40).has_point(p)):
			continue
		var d := INF
		for id in _coop_humans():
			if not game.tanks[id].dead:
				d = minf(d, p.distance_to(game.tanks[id].position))
		var miss := maxf(0.0, maxf(WAVE_NEAR - d, d - WAVE_FAR))
		if miss < best_miss:
			best_miss = miss
			best = p
		if miss == 0.0:
			break
	return best if best != Vector2.INF else find_spawn(0)



func _spawn_wave(w: int) -> void:
	if w == 1 and debug_start_wave > 1:
		w = debug_start_wave
		# отладка: при старте с поздней волны выдаём карточки за пропущенные волны
		for id in _coop_humans():
			for k in debug_start_wave - 1:
				var opts: Array = Cards.random_options(1, rng, game.cards_taken.get(id, []), game.card_pool_for(id))
				if not opts.is_empty() and not str(opts[0]).begins_with("cls_"):
					rpc_arena_card.rpc(id, opts[0])
	var humans := _coop_humans().size()
	var list: Array = []
	var boss_wave := w % 5 == 0
	var cycle := (w - 1) / 5          # сколько боссов уже побеждено
	var special := _wave_special(w)
	var n := mini(w + humans - 1, 10)
	if boss_wave:
		n = mini(w / 2 + humans - 1, 8)
	# один игрок: спасти его некому, поэтому врагов прибывает медленнее и бьют они слабее
	var solo := humans == 1
	if solo:
		n = mini((w + 2) / 2, 8) if not boss_wave else mini(w / 5, 4)
	match special:
		"swarm": n = mini(n * 2 + 2, 18)
		"elite": n = maxi(2, n / 2 + 1)
	for i in n:
		_enemy_counter += 1
		var s := Cards.base_stats()
		s["max_hp"] *= (0.7 + 0.1 * w) / Cards.hp_k  # своё здоровье из правил — только для игроков
		s["damage"] *= 0.735 + 0.055 * w
		if solo:
			s["max_hp"] *= 0.8
			s["damage"] *= 0.6
		s["speed"] *= 0.85
		s["cooldown"] *= 1.4
		s["reload"] *= 1.3
		var title := _enemy_type(s, w)
		if special == "swarm":
			title = "Рой"
			s["max_hp"] *= 0.45
			s["speed"] *= 1.3
			s["damage"] *= 0.7
		elif special == "elite":
			title = "Элита"
			s["max_hp"] *= 1.6
		# после каждого босса враги получают карточки (элита — ещё +2)
		var extra := mini(cycle, 4) + (2 if special == "elite" else 0)
		var owned: Array = []
		var enemy_pool: Array = Cards.enabled(ENEMY_CARDS)
		for k in (extra if not enemy_pool.is_empty() else 0):
			var c: Array = Cards.random_options(1, rng, owned, enemy_pool)
			if not c.is_empty():
				owned.append(c[0])
				Cards.apply(s, c[0])
		list.append([game.BOT_ID + 100 + _enemy_counter, _wave_spawn(), s, false, title])
	if special == "meteors":
		_meteor_left = 22.0
	rpc_spawn_wave.rpc(w, list, special)
	if boss_wave:
		# боссы: см. bosses.gd. С 20-й волны приходят двое, второй — из простых и послабее
		var kind: String = debug_boss if debug_boss != "" else boss.next_kind()
		boss.host_spawn(kind, w / 5, humans)
		if w >= 20:
			var rest: Array = boss.PAIR.filter(func(k): return k != kind)
			boss.host_spawn(rest[rng.randi_range(0, rest.size() - 1)], w / 5, humans, Vector2.INF, {"hp": 0.7})


## Карточки, которые могут достаться врагам (без классов, способностей и вампиризма).
const ENEMY_CARDS := ["twin", "rubber", "turbo", "armor", "rapid", "heavy", "mag", "loader", "boom", "shield",
	"angry", "rail", "frost", "fire", "knock", "stern", "tracks", "cannonball", "lucky", "homing"]

## Особые волны после первого босса: рой, метеоритный дождь, элитный отряд.
func _wave_special(w: int) -> String:
	if w <= 5 or w % 5 == 0:
		return ""
	match w % 5:
		1: return "swarm"
		3: return "meteors"
		4: return "elite"
	return ""


## Типы обычных врагов: с ростом волн появляются новые.
func _enemy_type(s: Dictionary, w: int) -> String:
	var types: Array = ["Враг"]
	if w >= 2: types.append("Скаут")
	if w >= 4: types.append("Снайпер")
	if w >= 6: types.append("Штурмовик")
	if w >= 8: types.append("Подрывник")
	var t: String = types[rng.randi_range(0, types.size() - 1)]
	_type_stats(s, t)
	return t


func _type_stats(s: Dictionary, t: String) -> void:
	match t:
		"Скаут":
			s["max_hp"] *= 0.6
			s["speed"] *= 1.45
			s["turn_speed"] *= 1.4
			s["damage"] *= 0.75
		"Снайпер":
			s["max_hp"] *= 0.75
			s["damage"] *= 1.8
			s["bullet_speed"] *= 1.5
			s["cooldown"] *= 2.2
			s["speed"] *= 0.8
		"Штурмовик":
			s["max_hp"] *= 1.7
			s["shots"] = 3
			s["spread"] = 0.2
			s["damage"] *= 0.6
			s["speed"] *= 0.75
		"Подрывник":
			s["explode"] = 55.0
			s["bounces"] = 0
			s["bullet_speed"] *= 0.75
			s["cooldown"] *= 1.5


@rpc("authority", "call_local", "reliable")
func rpc_add_enemies(list: Array) -> void:
	for e in list:
		_add_enemy(e)
	Sfx.play("level", null, -12.0)
	game.refresh_arena_hud()


func _add_enemy(e: Array) -> void:
	var id: int = e[0]
	game.players.append(id)
	game.stats[id] = e[2]
	game.cards_taken[id] = []
	game.teams[id] = 1
	game.names[id] = e[4]
	game.spawn_tank(id, e[1], randf() * TAU)
	if e[4] in ["Трутень", "Рой"]:
		game.tanks[id].set_growth(0.75, 0)
	elif e[4] in ["Штурмовик", "Элита"]:
		game.tanks[id].set_growth(1.25, 0)
	elif e[4] == "Скаут":
		game.tanks[id].set_growth(0.85, 0)
	elif e[4] in ["Командир", "Гнездо"]:
		game.tanks[id].set_growth(1.5, 0)
	if submode == "trek":
		game.tanks[id].protect_left = 1.0   # гнёзда шлют трутней часто: долгая защита выглядела бы бессмертием


@rpc("authority", "call_local", "reliable")
func rpc_spawn_wave(w: int, list: Array, special: String = "") -> void:
	wave = w
	intermission = false
	for e in list:
		_add_enemy(e)
	var tag := ""
	match special:
		"swarm": tag = " — РОЙ!"
		"meteors": tag = " — метеоритный дождь!"
		"elite": tag = " — элитный отряд!"
	if w % 5 == 0:
		tag = " — БОСС!"
	game.flash_text(tr("Волна %d%s") % [w, tag], 2.2 if tag != "" else 0.8)
	Sfx.play("level", null, -6.0)
	game.refresh_arena_hud()


@rpc("authority", "call_local", "reliable")
func rpc_heal_full(id: int) -> void:
	if game.tanks.has(id):
		game.tanks[id].hp = float(game.stats[id]["max_hp"])
		game.tanks[id].shield_left = int(game.stats[id]["shield"])
		game.tanks[id].phoenix_used = false
		game.tanks[id].wagons_lost = 0  # сбитые вагончики возвращаются после волны


@rpc("authority", "call_local", "reliable")
func rpc_wave_cleared(w: int) -> void:
	game.progress.event("wave")
	game.progress.record("best_wave", w + 1)
	intermission = true
	if game.autotest:
		print("[autotest] wave %d cleared" % w)
	if w % 5 == 0:
		game.flash_text(tr("Босс повержен! Трофей — новая способность.\nВраги усиливаются: у каждого +%d карт.") % mini(w / 5, 4), 3.5)
	else:
		game.flash_text(tr("Волна %d отбита!") % w)
	game.refresh_arena_hud()


func _coop_on_death(victim: int, attacker: int) -> void:
	if game.teams.get(victim, -1) == 1:
		if kills.has(attacker):
			kills[attacker] += 1
			score[attacker] += 30 if bosses.has(victim) and not boss.is_fake(victim) else 5
		boss.host_on_death(victim, attacker)
		if boss.is_fake(victim) or boss.info.has(victim) and boss.info[victim].has("own"):
			pass   # двойники и столбы: без ящиков
		elif bosses.has(victim) or rng.randf() < 0.15:
			crate_counter += 1
			rpc_crate_add.rpc(crate_counter, game.tanks[victim].position, "repair" if rng.randf() < 0.6 else "overdrive")
		rpc_scores.rpc(score, kills)
		var vid := victim
		var gen: int = game.world_gen
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if active and gen == game.world_gen:   # в новом бою номера врагов те же
				rpc_remove_enemy.rpc(vid))
		return
	# пал игрок: если живых не осталось — конец
	for id in _coop_humans():
		if not game.tanks[id].dead:
			return
	if coop_solo() and coop_spare > 0:
		coop_spare -= 1
		var g2: int = game.world_gen
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if active and g2 == game.world_gen and game.tanks.has(victim) and game.tanks[victim].dead:
				rpc_arena_respawn.rpc(victim, find_spawn(1), false))
		return
	active = false
	rpc_coop_over.rpc(wave, score, kills, 0)


@rpc("authority", "call_local", "reliable")
func rpc_remove_enemy(id: int) -> void:
	if game.tanks.has(id):
		game.tanks[id].queue_free()
		game.tanks.erase(id)
	game.players.erase(id)
	bosses.erase(id)
	boss.forget(id)
	game.refresh_arena_hud()


## how: 0 — все погибли, 1 — отбили заданное число волн, 2 — матч закончил хост.
@rpc("authority", "call_local", "reliable")
func rpc_coop_over(w: int, s: Dictionary, k: Dictionary, how: int) -> void:
	score = s
	kills = k
	active = false
	my_offers.clear()
	game.show_coop_over(w, ranking(), how)


func ranking() -> Array:
	var ids: Array = score.keys()
	ids.sort_custom(func(a, b): return score[a] > score[b] or (score[a] == score[b] and kills[a] > kills[b]))
	return ids
