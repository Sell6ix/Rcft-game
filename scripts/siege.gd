extends Node
## Режим «Штурм»: две команды, у каждой база с флагом.
## Перед каждым раундом — стройка: на монеты ставите стены, турели и мини-танки у себя на базе
## и покупаете улучшения танку (карточки остаются до конца матча).
## В раунде ездите, собираете монеты и пытаетесь привезти чужой флаг к себе на базу.
## Хост решает всё: покупки, флаги, монеты. Постройки переживают раунды, пока их не разрушат.

var BASES: Array = [Vector2(300, 950), Vector2(2500, 950)]  # считается в setup_bases()
const WORLD_SIZE := Vector2(2800, 1900)
var solo := false                   # «каждый со своей базой»: у каждого игрока своя база и флаг
const BASE_R := 300.0
const FLAG_TOUCH := 34.0
const CAPTURE_R := 80.0
const BUILD_TIME := 30.0
const BUILD_NEXT := 20.0   # дальше база уже стоит, только достраивают
const ROUND_TIME := 120.0
const WIN_ROUNDS := 2
const START_COINS := 50
const COINS_ON_MAP := 70
const KILL_COINS := 8
const STRUCT_KILL_COINS := 5
const FLAG_RETURN_TIME := 20.0
const RESPAWN := 4.0
const AI_RALLY_R := 1000.0     # боты собираются на этом расстоянии от чужого флага
const AI_LANE := Vector2(750, 850)  # фланговая точка: вперёд от базы и к краю карты
const AI_RALLY_WAIT := 9.0     # дольше напарника не ждём, с
const AI_CLEAR_TIME := 35.0    # сколько обстреливаем защитников, прежде чем рвануть к флагу, с
const AI_STANDOFF := 580.0     # чуть дальше, чем достаёт турель (504)
## вид: [название, цена, лимит на команду]
const ITEMS := {
	"wall": ["Стена", 4, 40],
	"turret": ["Турель", 20, 5],
	"mini": ["Мини-танк", 25, 4],
}
const WALL_SIZE := Vector2(80, 24)
const STRUCT_PROP_BASE := 30000      # стены — разрушаемые блоки с id от 30000
const STRUCT_TANK_BASE := -5000      # турели и мини-танки — танки под управлением хоста
const TEAM_NAMES := ["Оранжевые", "Синие", "Зелёные", "Фиолетовые", "Жёлтые", "Красные"]
const TEAM_COLORS := [Color("ff8a3d"), Color("3dd6ff"), Color("7ee081"), Color("c58bff"), Color("ffe066"), Color("ff5e6b")]
const MAX_BASES := 6

var arena: Node
var game: Node
var on := false
var round_no := 1
var team_wins := [0, 0]
var round_kills := [0, 0]
var coins: Dictionary = {}           # id игрока -> монеты
var upgrades: Dictionary = {}        # id -> сколько улучшений куплено (цена растёт)
var structs: Dictionary = {}         # sid -> {kind, team, pos, rot, owner}
var flags: Array = []                # [{home, pos, state: home|carried|dropped, carrier, t}]
var building := false                # идёт стройка перед раундом
var ready_ids: Dictionary = {}
var map_seed := 0
var _struct_counter := 0
var layer: Node2D                    # рисует базы, флаги и «призрак» постройки
var tool := ""                       # что ставим мышью (у себя)
var shop_open := false               # у себя: можно строить/улучшаться (стройка или стоим на своей базе в бою)
var last_deny := ""
var last_deny_t := 0.0
var tool_vertical := false
var pad_cursor := Vector2.ZERO       # курсор стройки для геймпада
var _t := 0.0
var _round_over := false
var _ai_plan: Dictionary = {}       # id бота -> {side: фланг, stage: 0 едет, 1 ждёт напарника, 2 атакует; t; left; target}


## Базы: 2 команды — слева и справа; «каждый сам» — по кругу у краёв карты.
func setup_bases(n: int, p_solo: bool) -> void:
	solo = p_solo
	BASES = []
	var c := WORLD_SIZE / 2.0
	if not solo or n <= 2:
		BASES = [Vector2(300, c.y), Vector2(WORLD_SIZE.x - 300, c.y)]
		if n <= 2:
			return
	BASES = []
	for i in n:
		var a := PI + TAU * float(i) / float(n)
		BASES.append(c + Vector2(cos(a) * (c.x - 330.0), sin(a) * (c.y - 330.0)))


func n_teams() -> int:
	return BASES.size()


func team_name(t: int) -> String:
	if solo:
		for id in game.teams:
			if int(game.teams[id]) == t and not is_struct(int(id)) and game.names.has(id):
				return game._player_name(int(id))
	return tr(TEAM_NAMES[t % TEAM_NAMES.size()])


## «Оранжевые 1 : 0 Синие» или для многих баз «Иван 1 · Бот 1 0 · …»
func wins_text() -> String:
	if BASES.size() == 2 and not solo:
		return "%s %d : %d %s" % [tr(TEAM_NAMES[0]), team_wins[0], team_wins[1], tr(TEAM_NAMES[1])] + game.goal_short()
	var parts: Array = []
	for t in team_wins.size():
		parts.append("%s %d" % [team_name(t), team_wins[t]])
	return " · ".join(parts) + game.goal_short()


func _zeros(n: int) -> Array:
	var a: Array = []
	a.resize(n)
	a.fill(0)
	return a


func dir_in(t: int) -> Vector2:
	return (WORLD_SIZE / 2.0 - BASES[t]).normalized()


func host_setup(ids: Array, p_solo: bool = false) -> void:
	on = true
	round_no = 1
	rounds_from = 0
	# команды: «каждый сам» — у каждого танка своя база, иначе люди поровну по двум сторонам
	game.teams = {}
	if p_solo:
		var n := mini(ids.size(), MAX_BASES)
		for i in ids.size():
			game.teams[ids[i]] = i % n
		setup_bases(n, true)
	else:
		for i in ids.size():
			game.teams[ids[i]] = i % 2
		setup_bases(2, false)
	team_wins = _zeros(BASES.size())
	coins.clear()
	upgrades.clear()
	structs.clear()
	_struct_counter = 0
	map_seed = randi()
	for id in ids:
		coins[id] = START_COINS
		upgrades[id] = 0


## Стоит ли живой танк игрока на своей базе.
func at_base(id: int) -> bool:
	var t: Node2D = game.tanks.get(id)
	return t != null and is_instance_valid(t) and not t.dead and t.position.distance_to(BASES[team_of(id)]) <= BASE_R


## Можно ли тратить монеты: во время стройки — всем, в бою — тем, кто заехал на свою базу.
func can_shop(id: int) -> bool:
	if not on or _round_over:
		return false
	return building  # Иван: покупки только перед раундом


func team_of(id: int) -> int:
	return int(game.teams.get(id, 0))


func upgrade_cost(id: int) -> int:
	return mini(15 + 5 * int(upgrades.get(id, 0)), 40)


## Стены в середине карты, базы свободны — там строят игроки.
func make_walls(seed: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var out: Array = []
	var tries := 0
	var w: Rect2 = arena.WORLD
	while out.size() < 26 and tries < 600:
		tries += 1
		var horiz := r.randf() < 0.5
		var long := r.randf_range(90, 240)
		var thick := r.randf_range(26, 40)
		var size := Vector2(long, thick) if horiz else Vector2(thick, long)
		var pos := Vector2(r.randf_range(120, w.size.x - 120 - size.x), r.randf_range(80, w.size.y - 80 - size.y))
		var rect := Rect2(pos, size)
		var ok := true
		for b in BASES:
			if rect.grow(BASE_R + 60.0).has_point(b):
				ok = false
		for o in out:
			if o.grow(90).intersects(rect):
				ok = false
				break
		if ok:
			out.append(rect)
	# укрытия на подходе к каждой базе
	for t in BASES.size():
		var d := dir_in(t)
		var side := Vector2(-d.y, d.x)
		for k in [-1.0, 1.0]:
			var p: Vector2 = BASES[t] + d * (BASE_R + 70.0) + side * k * 150.0
			var sz := Vector2(30, 150) if absf(d.x) > absf(d.y) else Vector2(150, 30)
			out.append(Rect2(p - sz / 2.0, sz))
	return out


func spawn_point(team: int, i: int = 0) -> Vector2:
	var b: Vector2 = BASES[team]
	var d := dir_in(team)
	return b + d * 110.0 + Vector2(-d.y, d.x) * (float(i % 4) - 1.5) * 70.0


func host_make_coins() -> Array:
	var list: Array = []
	for i in COINS_ON_MAP:
		list.append(arena._new_orb(_coin_point(), 1))
	return list


func _coin_point() -> Vector2:
	for i in 40:
		var p := Vector2(arena.rng.randf_range(60, arena.WORLD.size.x - 60), arena.rng.randf_range(60, arena.WORLD.size.y - 60))
		var ok := true
		for b in BASES:
			if p.distance_to(b) < BASE_R + 80.0:
				ok = false
		for wr in arena.wall_rects:
			if wr.grow(16).has_point(p):
				ok = false
				break
		if ok:
			return p
	return arena.WORLD.get_center()


func pack() -> Dictionary:
	return {"seed": map_seed, "wins": team_wins, "solo": solo, "nb": BASES.size(), "coins": coins, "structs": structs, "teams": game.teams.duplicate(),
		"upg": upgrades, "round": round_no, "counter": _struct_counter}


# ---------- Начало раунда (у всех) ----------

func local_start(info: Dictionary) -> void:
	on = true
	setup_bases(int(info.get("nb", 2)), bool(info.get("solo", false)))
	team_wins = info.get("wins", [0, 0]).duplicate()
	coins = info.get("coins", {}).duplicate()
	upgrades = info.get("upg", {}).duplicate()
	round_no = int(info.get("round", 1))
	_struct_counter = int(info.get("counter", 0))
	structs = {}
	round_kills = _zeros(BASES.size())
	ready_ids.clear()
	_ai_plan.clear()
	_round_over = false
	tool = ""
	flags = []
	for t in BASES.size():
		flags.append({"home": BASES[t], "pos": BASES[t], "state": "home", "carrier": 0, "t": 0.0})
	layer = Node2D.new()
	layer.name = "SiegeLayer"
	layer.draw.connect(_draw_layer)
	game.world.add_child(layer)
	game.world.move_child(layer, 1)
	var src: Dictionary = info.get("structs", {})
	for sid in src:
		_add_struct_local(int(sid), src[sid])
	building = true
	game.start_countdown(BUILD_TIME if round_no == 1 else BUILD_NEXT)
	if game.autopilot and not multiplayer.is_server():
		_autopilot_build()
	if game.siege_ui_test:
		game.siege_ui_step()
	if game.siege_click_test:
		game.siege_click_step()
	game.refresh_arena_hud()
	game.refresh_siege_panel()


func stop() -> void:
	on = false
	building = false
	tool = ""
	shop_open = false
	last_deny = ""


func _struct_stats(kind: String, team: int) -> Dictionary:
	var s: Dictionary = Cards.base_stats()
	if kind == "turret":
		s["speed"] = 0.0
		s["turn_speed"] = 0.0
		s["max_hp"] = 140.0
		s["damage"] = 14.0
		s["cooldown"] = 0.55
		s["bullet_life"] = 1.0
		s["ammo"] = 4
		s["emplacement"] = 1
		s["ability"] = "none"
	else:
		s["speed"] = float(s["speed"]) * 0.9
		s["max_hp"] = 60.0
		s["damage"] = 12.0
		s["bullet_life"] = 1.2
		s["ability"] = "none"
		s["mini"] = 1
	return s


func _add_struct_local(sid: int, e: Dictionary) -> void:
	structs[sid] = e
	var team: int = int(e["team"])
	if e["kind"] == "wall":
		var size: Vector2 = WALL_SIZE if not bool(e.get("vert", false)) else Vector2(WALL_SIZE.y, WALL_SIZE.x)
		var pr: StaticBody2D = game.PropScript.new()
		pr.setup_brick(game, sid, Rect2(e["pos"] - size / 2.0, size))
		pr.team_tint = TEAM_COLORS[team]
		pr.wall_layer_bits = 16 << team
		game.prop_layer.add_child(pr)
		game.props[sid] = pr
		return
	game.players.append(sid)
	game.stats[sid] = _struct_stats(e["kind"], team)
	game.cards_taken[sid] = []
	game.teams[sid] = team
	game.names[sid] = ITEMS[e["kind"]][0]
	game.spawn_tank(sid, e["pos"], 0.0 if team == 0 else PI)
	game.tanks[sid].set_growth(0.9 if e["kind"] == "turret" else 0.7, 0)


func is_struct(id: int) -> bool:
	return structs.has(id)


# ---------- Стройка ----------

func can_place(team: int, kind: String, pos: Vector2, vert: bool) -> String:
	if pos.distance_to(BASES[team]) > BASE_R - 20.0:
		return "Строить можно только на своей базе"
	if pos.distance_to(BASES[team]) < 56.0:
		return "Слишком близко к флагу"
	var w: Rect2 = arena.WORLD.grow(-40)
	if not w.has_point(pos):
		return "Слишком близко к краю"
	var n := 0
	for sid in structs:
		var e: Dictionary = structs[sid]
		if int(e["team"]) == team and e["kind"] == kind:
			n += 1
	if n >= int(ITEMS[kind][2]):
		return tr("Лимит: не больше %d") % int(ITEMS[kind][2])
	var my_rect := _rect_for(kind, pos, vert)
	for sid in structs:
		var e2: Dictionary = structs[sid]
		if _rect_for(e2["kind"], e2["pos"], bool(e2.get("vert", false))).grow(-2).intersects(my_rect):
			return "Место занято"
	for wr in arena.wall_rects:
		if wr.intersects(my_rect.grow(4)):
			return "Мешает стена"
	if kind != "wall":
		for id in game.tanks:
			if not structs.has(id) and not game.tanks[id].dead and game.tanks[id].position.distance_to(pos) < 40.0:
				return "Мешает танк"
	return ""


func _rect_for(kind: String, pos: Vector2, vert: bool) -> Rect2:
	if kind == "wall":
		var size: Vector2 = WALL_SIZE if not vert else Vector2(WALL_SIZE.y, WALL_SIZE.x)
		return Rect2(pos - size / 2.0, size)
	return Rect2(pos - Vector2(22, 22), Vector2(44, 44))


func snap(kind: String, p: Vector2, vert: bool) -> Vector2:
	if kind != "wall":
		return p.snapped(Vector2(4, 4))
	# стены цепляются к сетке 8 пикс, чтобы ровно вставать в ряд
	var half: Vector2 = (WALL_SIZE if not vert else Vector2(WALL_SIZE.y, WALL_SIZE.x)) / 2.0
	return ((p - half) / 8.0).round() * 8.0 + half


## Игрок кликнул по своей базе.
func request_build(kind: String, pos: Vector2, vert: bool) -> void:
	rpc_build.rpc_id(1, kind, pos, vert)


@rpc("any_peer", "call_local", "reliable")
func rpc_build(kind: String, pos: Vector2, vert: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	var err := host_try_build(sender, kind, pos, vert)
	if err != "":
		if sender == multiplayer.get_unique_id():
			rpc_build_denied(err)
		else:
			rpc_build_denied.rpc_id(sender, err)


func host_try_build(id: int, kind: String, pos: Vector2, vert: bool) -> String:
	if not ITEMS.has(kind):
		return "Неизвестная постройка"
	if not can_shop(id):
		return "Строить можно только перед раундом"
	var cost: int = int(ITEMS[kind][1])
	if int(coins.get(id, 0)) < cost:
		if game.autotest:
			print("[siege] no coins for %d (%s): %s" % [id, typeof(id), coins])
		return "Не хватает монет"
	var team := team_of(id)
	pos = snap(kind, pos, vert)
	var err := can_place(team, kind, pos, vert)
	if err != "":
		return err
	coins[id] = int(coins[id]) - cost
	if game.autotest and id > 1:
		print("[siege] host build %s for %d, left %d" % [kind, id, coins[id]])
	_struct_counter += 1
	var sid: int = (STRUCT_PROP_BASE + _struct_counter) if kind == "wall" else (STRUCT_TANK_BASE - _struct_counter)
	rpc_struct_add.rpc(sid, {"kind": kind, "team": team, "pos": pos, "vert": vert, "owner": id}, coins)
	return ""


@rpc("authority", "call_local", "reliable")
func rpc_struct_add(sid: int, e: Dictionary, p_coins: Dictionary) -> void:
	coins = p_coins
	if tool != "" and int(e["owner"]) == multiplayer.get_unique_id() and int(coins.get(e["owner"], 0)) < int(ITEMS[tool][1]):
		tool = ""   # на ещё одну не хватит: кнопка погаснет, и убрать постройку с курсора было бы нечем
	if not structs.has(sid):
		_add_struct_local(sid, e)
	if int(e["owner"]) == multiplayer.get_unique_id():
		Sfx.play("card_pick", null, -10.0)
		game.progress.event("build")
	if game.autotest and int(e["owner"]) > 1:
		print("[siege] built %s for %d" % [e["kind"], int(e["owner"])])
	game.refresh_arena_hud()
	game.refresh_siege_panel()


@rpc("authority", "call_local", "reliable")
func rpc_build_denied(why: String) -> void:
	if game.autotest or game.siege_ui_test or game.siege_click_test:
		print("[siege] denied: ", why)
	game.flash_text(why, 1.6)
	last_deny = why
	last_deny_t = 2.5
	game.refresh_siege_panel()
	Sfx.play("ui_hover", null, -4.0)


func buy_upgrade() -> void:
	rpc_buy_upgrade.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func rpc_buy_upgrade() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = multiplayer.get_unique_id()
	host_buy_upgrade(id)


func host_buy_upgrade(id: int) -> bool:
	if not can_shop(id):
		_deny(id, "Улучшать танк можно только перед раундом")
		return false
	if int(coins.get(id, 0)) < upgrade_cost(id):
		_deny(id, "Не хватает монет на улучшение")
		return false
	if not arena.pending.has(id):
		arena.pending[id] = []
	if not arena.pending[id].is_empty():
		_deny(id, "Сначала выберите уже купленную карточку")
		arena._send_offers(id)
		return false
	coins[id] = int(coins[id]) - upgrade_cost(id)
	if game.autotest and id > 1:
		print("[siege] host upgrade for %d, left %d" % [id, coins[id]])
	upgrades[id] = int(upgrades.get(id, 0)) + 1
	rpc_coins.rpc(coins, upgrades)
	var opts: Array = Cards.random_options(3, arena.rng, game.cards_taken.get(id, []), _upgrade_pool(id))
	if game.ai_driven(id) or (game.autopilot and id == multiplayer.get_unique_id()):
		arena.rpc_arena_card.rpc(id, opts[arena.rng.randi_range(0, opts.size() - 1)])
	else:
		arena.pending[id].append(opts)
		if id == multiplayer.get_unique_id():
			arena.rpc_offer(opts)
		else:
			arena.rpc_offer.rpc_id(id, opts)
	return true


func _deny(id: int, why: String) -> void:
	if id <= 0 or game.ai_driven(id):
		return
	if id == multiplayer.get_unique_id():
		rpc_build_denied(why)
	else:
		rpc_build_denied.rpc_id(id, why)


func _upgrade_pool(id: int) -> Array:
	var pool: Array = game.card_pool_for(id)
	if pool.is_empty():
		for c in Cards.CARDS:
			pool.append(c["id"])
	# в «Штурме» без вагонов-турелей и классов арены
	return pool.filter(func(c): return not str(c).begins_with("cls_") and not str(c).begins_with("pc_"))


@rpc("authority", "call_local", "reliable")
func rpc_coins(p_coins: Dictionary, p_upg: Dictionary) -> void:
	if game.siege_ui_test:
		print("[sui] rpc_coins mine=%s" % p_coins.get(multiplayer.get_unique_id()))
	coins = p_coins
	upgrades = p_upg
	game.refresh_arena_hud()
	game.refresh_siege_panel()


func set_ready() -> void:
	rpc_ready.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func rpc_ready() -> void:
	if not multiplayer.is_server() or not building:
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = multiplayer.get_unique_id()
	ready_ids[id] = true
	var all := true
	for pid in coins:
		if int(pid) > 0 and not game.ai_driven(int(pid)) and not ready_ids.has(pid):
			all = false
	rpc_ready_state.rpc(ready_ids.keys(), all)


@rpc("authority", "call_local", "reliable")
func rpc_ready_state(ids: Array, all: bool) -> void:
	for i in ids:
		ready_ids[i] = true
	if all and building and game.countdown > 3.0:
		game.countdown = 3.0
	game.refresh_siege_panel()


## Боты-игроки строятся сами: турели и мини-танки перед флагом, стены — полукругом.
## Не больше одной покупки за кадр: все сразу (их десятки) давали заметный рывок в начале стройки.
func host_bot_build() -> void:
	var gen: int = game.world_gen
	for id in coins.keys():
		if not game.ai_driven(int(id)) and not (game.autopilot and int(id) == multiplayer.get_unique_id()):
			continue
		for attempt in 30:
			if int(coins.get(id, 0)) < int(ITEMS["wall"][1]):
				break
			if _bot_buy(int(id)):
				await get_tree().physics_frame
				if gen != game.world_gen or not building:
					return


## Одна попытка бота что-нибудь купить. true — купил.
func _bot_buy(id: int) -> bool:
	var team := team_of(id)
	var c := int(coins[id])
	var kind := "wall"
	var roll: float = arena.rng.randf()
	if c >= upgrade_cost(id) and (roll < 0.3 or c > 70) and arena.pending.get(id, []).is_empty():
		return host_buy_upgrade(id)
	if c >= 20 and roll < 0.65:
		kind = "turret"
	elif c >= 25 and roll < 0.85:
		kind = "mini"
	var ang: float = arena.rng.randf_range(-1.1, 1.1)
	var dist: float = arena.rng.randf_range(90, 150) if kind != "wall" else arena.rng.randf_range(170, 250)
	var pos: Vector2 = BASES[team] + dir_in(team).rotated(ang) * dist
	return host_try_build(id, kind, pos, absf(ang) < 0.6) == ""


## Автотест клиента: строит через те же запросы, что и кнопки.
func _autopilot_build() -> void:
	await get_tree().create_timer(1.0).timeout
	var me := multiplayer.get_unique_id()
	var t := team_of(me)
	var d := dir_in(t)
	request_build("turret", BASES[t] + d * 120 + Vector2(-d.y, d.x) * randf_range(-150, 150), false)
	for i in 3:
		request_build("wall", BASES[t] + d * 200 + Vector2(-d.y, d.x) * (-80 + i * 80), absf(d.x) > absf(d.y))
	await get_tree().create_timer(0.5).timeout
	buy_upgrade()
	set_ready()


# ---------- Раунд (хост) ----------

func host_tick(delta: float) -> void:
	if _round_over:
		return
	building = false
	_t += delta
	# флаги
	for t in flags.size():
		var f: Dictionary = flags[t]
		match f["state"]:
			"carried":
				var cid: int = f["carrier"]
				var ct: Node2D = game.tanks.get(cid)
				if ct == null or ct.dead:
					_host_flag(t, "dropped", 0, f["pos"])
				else:
					f["pos"] = ct.position
					f["t"] = float(f["t"]) + delta
					var home_team := team_of(cid)
					if ct.position.distance_to(BASES[home_team]) < CAPTURE_R:
						_host_capture(home_team, cid)
						return
			"home", "dropped":
				if f["state"] == "dropped":
					f["t"] = float(f["t"]) + delta
					if float(f["t"]) >= FLAG_RETURN_TIME:
						_host_flag(t, "home", 0, f["home"])
						continue
				for id in game.tanks:
					if structs.has(id) or not arena.xp.has(id):
						continue
					var tk: Node2D = game.tanks[id]
					if tk.dead or tk.position.distance_to(f["pos"]) > FLAG_TOUCH + tk.radius:
						continue
					if team_of(id) != t:
						_host_flag(t, "carried", id, f["pos"])
						break
					elif f["state"] == "dropped":
						coins[id] = int(coins.get(id, 0)) + 5
						rpc_coins.rpc(coins, upgrades)
						_host_flag(t, "home", 0, f["home"])
						break
	if game.autotest and BASES.size() == 2 and int(_t * 1.0) % 10 == 0 and int((_t - delta) * 1.0) % 10 != 0:
		var dd := [99999.0, 99999.0]
		for id in game.tanks:
			if arena.xp.has(id) and not game.tanks[id].dead:
				var tm := team_of(id)
				dd[tm] = minf(dd[tm], game.tanks[id].position.distance_to(flags[1 - tm]["pos"]))
		print("[siege] t=%d closest to enemy flag: orange %d blue %d" % [int(_t), int(dd[0]), int(dd[1])])
	# монеты на карте
	if arena.orbs_node.orbs.size() < COINS_ON_MAP and arena.rng.randf() < delta * 1.5:
		arena.rpc_add_orbs.rpc([arena._new_orb(_coin_point(), 1)])
	if arena.time_left <= 0.0:
		var w := -1
		var best := -1
		for t in round_kills.size():
			if int(round_kills[t]) > best:
				best = int(round_kills[t])
				w = t
			elif int(round_kills[t]) == best:
				w = -1  # ничья по уничтоженным
		_host_round_end(w, "time")


func _host_flag(t: int, state: String, carrier: int, pos: Vector2) -> void:
	flags[t]["state"] = state
	flags[t]["carrier"] = carrier
	flags[t]["pos"] = pos
	flags[t]["t"] = 0.0
	rpc_flag.rpc(t, state, carrier, pos)


@rpc("authority", "call_local", "reliable")
func rpc_flag(t: int, state: String, carrier: int, pos: Vector2) -> void:
	if flags.size() <= t:
		return
	var old: String = flags[t]["state"]
	flags[t]["state"] = state
	flags[t]["carrier"] = carrier
	flags[t]["pos"] = pos
	flags[t]["t"] = 0.0
	var me := multiplayer.get_unique_id()
	var mine := team_of(me) == t
	match state:
		"carried":
			var who: String = game._player_name(carrier)
			if carrier == me:
				game.flash_text("Флаг у вас — везите на базу!", 1.6)
			else:
				game.flash_text((tr("%s утащил ваш флаг!") if mine else tr("%s несёт вражеский флаг!")) % who, 1.6)
			Sfx.play("level", null, -6.0)
		"dropped":
			game.flash_text(tr("Флаг %s брошен") % (tr("ваш") if mine else tr("врага")), 1.0)
		"home":
			if old != "home":
				game.flash_text(tr("Флаг %s вернулся на базу") % (tr("ваш") if mine else tr("врага")), 1.0)
	if game.autotest and multiplayer.is_server():
		print("[siege] flag %d %s by %d" % [t, state, carrier])
	game.refresh_arena_hud()


func _host_capture(team: int, carrier: int) -> void:
	coins[carrier] = int(coins.get(carrier, 0)) + 15
	game.recap.on_objective(carrier)
	_host_round_end(team, "flag", carrier)


func wins_needed() -> int:
	return game.rules.lim("wins", WIN_ROUNDS)


func limit_hit() -> bool:
	return wins_needed() > 0 and (rounds_out() or team_wins.any(func(x): return int(x) >= wins_needed()))


var rounds_from := 0   # хост: раунд, после которого считаются раунды до конца матча (сдвигает «Продолжить»)


## Раунды кончились: при ничьих «по времени» матч до двух побед тянулся бы без конца, побеждает тот, кто впереди.
func rounds_out() -> bool:
	return _round_over and round_no - rounds_from >= maxi(2, team_wins.size() * (wins_needed() - 1) + 1)


## Хост: играем дальше после итогов — новый раунд с теми же базами, монетами и карточками.
func host_continue() -> void:
	if _round_over:
		round_no += 1
	arena._host_launch(arena._round_ids.duplicate(), arena._round_names.duplicate(), "siege")


func _host_round_end(winner: int, reason: String, carrier: int = 0) -> void:
	_round_over = true
	arena.active = false
	if winner >= 0:
		team_wins[winner] += 1
	for id in coins.keys():
		var bonus := 25
		if winner >= 0:
			bonus = 30 if team_of(int(id)) == winner else 40  # проигравшим чуть больше — догонять
		coins[id] = int(coins[id]) + bonus
	var final := limit_hit()
	rpc_round_end.rpc(winner, reason, team_wins, coins, final, carrier)
	var gen: int = game.world_gen
	await get_tree().create_timer(4.0).timeout
	if not on or gen != game.world_gen:
		return
	if final:
		arena.rpc_arena_over.rpc(arena.score, arena.kills)
	else:
		round_no += 1
		arena._host_launch(arena._round_ids.duplicate(), arena._round_names.duplicate(), "siege")


@rpc("authority", "call_local", "reliable")
func rpc_round_end(winner: int, reason: String, wins: Array, p_coins: Dictionary, final: bool, carrier: int = 0) -> void:
	if carrier != 0 and carrier == multiplayer.get_unique_id():
		game.progress.event("flag")
	team_wins = wins
	coins = p_coins
	_round_over = true
	arena.active = false
	game.phase = game.Phase.ROUND_END
	var head := "Ничья — время вышло"
	if winner >= 0:
		if solo and winner == team_of(multiplayer.get_unique_id()):
			head = "Вы привезли флаг!" if reason == "flag" else "Вы побеждаете по уничтоженным (время вышло)"
		elif solo:
			head = (tr("%s привёз флаг!") if reason == "flag" else tr("%s побеждает по уничтоженным (время вышло)")) % team_name(winner)
		else:
			head = (tr("%s привезли флаг!") if reason == "flag" else tr("%s победили по уничтоженным (время вышло)")) % tr(TEAM_NAMES[winner])
	var tail := "Итог матча — смотрите таблицу" if final else "Скоро стройка: тратьте монеты на базу и улучшения"
	game.center_label.text = "%s\n%s\n%s" % [head, wins_text(), tail]
	var me := multiplayer.get_unique_id()
	Sfx.play("victory" if winner >= 0 and team_of(me) == winner else "defeat", null, -4.0)
	if game.autotest:
		print("[siege] round end winner=%d reason=%s wins=%s coins=%s structs=%d" % [winner, reason, wins, p_coins, structs.size()])
	game.refresh_arena_hud()


## Смерть танка в «Штурме» (вызывает хост).
func host_on_death(victim: int, attacker: int) -> void:
	if structs.has(victim):
		var owner_team: int = int(structs[victim]["team"])
		if coins.has(attacker) and team_of(attacker) != owner_team:
			coins[attacker] = int(coins[attacker]) + STRUCT_KILL_COINS
			rpc_coins.rpc(coins, upgrades)
		var sid := victim
		get_tree().create_timer(0.8).timeout.connect(func() -> void:
			if on:
				rpc_struct_gone.rpc(sid))
		return
	var vt := team_of(victim)
	if attacker != victim and arena.kills.has(attacker):
		arena.kills[attacker] += 1
		arena.score[attacker] += 10
	if attacker != victim and game.teams.has(attacker) and team_of(attacker) != vt:
		round_kills[team_of(attacker)] += 1
	if coins.has(attacker) and attacker != victim:
		coins[attacker] = int(coins[attacker]) + KILL_COINS
		rpc_coins.rpc(coins, upgrades)
	elif structs.has(attacker):
		var ow: int = int(structs[attacker].get("owner", 0))
		if coins.has(ow):
			coins[ow] = int(coins[ow]) + 3
			rpc_coins.rpc(coins, upgrades)
	arena.rpc_scores.rpc(arena.score, arena.kills)
	if game.autotest:
		print("[siege] death %d by %d" % [victim, attacker])
		for f in flags:
			if int(f["carrier"]) == victim and f["state"] == "carried":
				# журнал для проверки ботов: сколько пронёс флаг и кто остановил
				print("[siege] carrier %d down t=%.0f from_flag=%d to_base=%d by=%s" % [victim, float(f["t"]), int(f["home"].distance_to(f["pos"])), int(BASES[vt].distance_to(f["pos"])), structs[attacker]["kind"] if structs.has(attacker) else "tank"])
	arena._respawn_at[victim] = arena.clock + RESPAWN


## Хост: блок стены разрушен.
func host_prop_destroyed(sid: int, attacker: int) -> void:
	if not structs.has(sid):
		return
	if coins.has(attacker) and team_of(attacker) != int(structs[sid]["team"]):
		coins[attacker] = int(coins[attacker]) + 1
		rpc_coins.rpc(coins, upgrades)


func local_prop_gone(sid: int) -> void:
	structs.erase(sid)


@rpc("authority", "call_local", "reliable")
func rpc_struct_gone(sid: int) -> void:
	structs.erase(sid)
	if game.tanks.has(sid):
		game.tanks[sid].queue_free()
		game.tanks.erase(sid)
	game.players.erase(sid)


## Своя команда не ломает свои стены.
func friendly_prop(sid: int, attacker: int) -> bool:
	return structs.has(sid) and game.teams.has(attacker) and team_of(attacker) == int(structs[sid]["team"])


# ---------- ИИ ----------

func _enemy_flag(from: Vector2, t: int, my_id: int) -> int:
	if BASES.size() == 2:
		return 1 - t
	# «своя база у каждого»: цель выбирается на весь заход случайно, иначе все идут на ближайшую базу
	var plan: Dictionary = _ai_plan.get(my_id, {})
	var picked := int(plan.get("target", -1))
	if picked >= 0 and flags[picked]["state"] != "carried":
		return picked
	var best := -1
	var bd := INF
	for x in flags.size():
		if x == t:
			continue
		var f: Dictionary = flags[x]
		var d := from.distance_to(f["pos"])
		if f["state"] == "carried":
			d += 2000.0
		if d < bd:
			bd = d
			best = x
	return best


func ai_goal(from: Vector2, my_id: int) -> Variant:
	var t := team_of(my_id)
	if structs.has(my_id):
		if structs[my_id]["kind"] == "turret":
			return null
		# мини-танк охраняет базу
		var foe: Node2D = game.get_enemy_tank(my_id, BASES[t])
		if foe and foe.position.distance_to(BASES[t]) < BASE_R + 160.0:
			return foe.position
		return BASES[t] + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(70, BASE_R - 40)
	if flags.size() < 2:
		return null
	for f0 in flags:
		if int(f0["carrier"]) == my_id:
			return _ai_carry_home(from, my_id, BASES[t])
	var e := _enemy_flag(from, t, my_id)
	var defender := (absi(my_id) % 3) == 0 and not solo
	if flags[t]["state"] == "carried":
		var thief: Node2D = game.tanks.get(int(flags[t]["carrier"]))
		if thief and (defender or from.distance_to(thief.position) < 700.0):
			return thief.position
	# свой несёт чужой флаг: прикрывают все, защитник выезжает навстречу
	if e >= 0 and flags[e]["state"] == "carried":
		var mate: Node2D = game.tanks.get(int(flags[e]["carrier"]))
		if mate and team_of(mate.peer_id) == t:
			# прикрываем сзади: держимся между носильщиком и чужой базой
			return mate.position + (BASES[e] - mate.position).normalized() * 110.0 + Vector2(randf_range(-60, 60), randf_range(-60, 60))
	if defender:
		var foe2: Node2D = game.get_enemy_tank(my_id, BASES[t])
		if foe2 and foe2.position.distance_to(BASES[t]) < BASE_R + 250.0:
			return foe2.position
		var coin: Variant = arena.nearest_orb(from)
		if coin != null and (coin as Vector2).distance_to(BASES[t]) < 900.0:
			return coin
		return BASES[t] + dir_in(t) * 240.0 + Vector2(randf_range(-200, 200), randf_range(-200, 200))
	if e < 0:
		return null
	var coin2: Variant = arena.nearest_orb(from)
	if coin2 != null and from.distance_to(coin2) < 180.0:
		return coin2
	return _ai_assault(from, my_id, e)


## Атака чужой базы: объехать середину карты с фланга, дождаться напарника у места сбора,
## с расстояния расчистить подход и только потом брать флаг. Напролом и поодиночке боты гибли
## на полпути или в первые секунды после того, как подбирали флаг.
func _ai_assault(from: Vector2, my_id: int, e: int) -> Vector2:
	var goal: Vector2 = flags[e]["pos"]
	var d := from.distance_to(goal)
	var t := team_of(my_id)
	var at_home := from.distance_to(BASES[t]) < BASE_R + 100.0
	if not _ai_plan.has(my_id) or (at_home and bool(_ai_plan[my_id]["left"])):
		_ai_plan[my_id] = {"side": _ai_pick_side(my_id), "stage": 0, "t": 0.0, "left": false, "target": _ai_pick_target(t) if solo else -1}
		if solo:
			e = int(_ai_plan[my_id]["target"])
			goal = flags[e]["pos"]
			d = from.distance_to(goal)
	var plan: Dictionary = _ai_plan[my_id]
	if not at_home:
		plan["left"] = true  # вернулся или возродился дома — новый заход
	if flags[e]["state"] == "dropped" and d < 1200.0:
		return goal
	if BASES.size() == 2 and int(plan["stage"]) == 0:
		var via := _lane_point(t, float(plan["side"]))
		if from.distance_to(via) > 160.0 and from.distance_to(BASES[t]) < BASES[0].distance_to(BASES[1]) * 0.45:
			return via
		plan["stage"] = 1
	if int(plan["stage"]) <= 1:
		var rally: Vector2 = _lane_point(e, float(plan["side"])) if BASES.size() == 2 else BASES[e] + (from - BASES[e]).normalized() * AI_RALLY_R
		if from.distance_to(rally) > 180.0 and d > AI_RALLY_R - 100.0:
			return rally
		if float(plan["t"]) == 0.0:
			plan["t"] = _t
		if _t - float(plan["t"]) < AI_RALLY_WAIT and _ai_mate_coming(my_id, goal):
			return rally + Vector2.RIGHT.rotated(_t * 0.8 + my_id) * 90.0
		plan["stage"] = 2
		plan["t"] = _t
	if d < 160.0:
		return goal
	var me: Node2D = game.tanks[my_id]
	if d < 600.0 and me.hp < 60.0:
		for id in coins:  # раненый уступает флаг целому напарнику и прикрывает его
			var m: Node2D = game.tanks.get(id)
			if int(id) != my_id and m and not m.dead and team_of(int(id)) == t and m.hp > me.hp and m.position.distance_to(goal) < 900.0:
				return goal + (from - goal).normalized() * 200.0
	var foe: Node2D = game.get_enemy_tank(my_id, from)
	if foe and _t - float(plan["t"]) < AI_CLEAR_TIME and foe.position.distance_to(goal) < BASE_R + 200.0 and from.distance_to(foe.position) < AI_STANDOFF + 90.0:
		var side := (from - foe.position).normalized().rotated(sin(_t * 0.5 + my_id) * 0.35)
		return foe.position + side * AI_STANDOFF  # кружим на дистанции, а не едем под турели
	return goal


func _ai_pick_target(t: int) -> int:
	var list: Array = range(BASES.size())
	list.erase(t)
	return int(list.pick_random())


## Точка на фланге перед базой b: side −1 — верхний край карты, 1 — нижний.
func _lane_point(b: int, side: float) -> Vector2:
	return BASES[b] + Vector2(dir_in(b).x * AI_LANE.x, side * AI_LANE.y)


## Фланг для нового захода: тот же, по которому уже едет напарник, иначе случайный.
func _ai_pick_side(my_id: int) -> float:
	for id in _ai_plan:
		var m: Node2D = game.tanks.get(id)
		if int(id) != my_id and m and not m.dead and team_of(int(id)) == team_of(my_id) and int(_ai_plan[id]["stage"]) < 2:
			return float(_ai_plan[id]["side"])
	return 1.0 if randf() < 0.5 else -1.0


## С флагом домой едем змейкой: по прямой догоняющие попадают почти каждым снарядом.
func _ai_carry_home(from: Vector2, my_id: int, base: Vector2) -> Vector2:
	var d := from.distance_to(base)
	if d < 350.0:
		return base
	var to := base
	if BASES.size() == 2 and d > 1300.0 and _ai_plan.has(my_id):
		to = _lane_point(team_of(my_id), float(_ai_plan[my_id]["side"]))  # домой тем же флангом
	var dir := (to - from).normalized()
	for id in game.tanks:  # врагов впереди объезжаем стороной, от догоняющих уходим
		var foe: Node2D = game.tanks[id]
		if foe.dead or team_of(id) == team_of(my_id):
			continue
		var gap := from.distance_to(foe.position)
		if gap < 850.0:
			dir += (from - foe.position).normalized() * (1.0 - gap / 850.0) * 1.3
	if dir.length() < 0.2:
		dir = (base - from).normalized().orthogonal()
	var goal := from + dir.normalized().rotated(sin(_t * 4.0 + my_id) * 0.45) * 300.0
	var w: Rect2 = arena.WORLD.grow(-70)
	return goal.clamp(w.position, w.end)


## Есть ли напарник, которого стоит подождать: жив, тоже атакует и ещё не доехал.
func _ai_mate_coming(my_id: int, goal: Vector2) -> bool:
	for id in coins:
		if int(id) == my_id or team_of(int(id)) != team_of(my_id) or not game.ai_driven(int(id)) or absi(int(id)) % 3 == 0:
			continue
		var m: Node2D = game.tanks.get(id)
		if m == null or m.dead or m.position.distance_to(goal) > AI_RALLY_R + 200.0:
			return true
	return false



# ---------- Ввод и отрисовка (у себя) ----------

func _unhandled_input(ev: InputEvent) -> void:
	if not on or not shop_open or tool == "" or not is_instance_valid(layer) or game.card_screen_open() or game.pause_open:
		return
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			var p: Vector2 = (layer.make_input_local(ev) as InputEventMouseButton).position
			request_build(tool, snap(tool, p, tool_vertical), tool_vertical)
			get_viewport().set_input_as_handled()
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			tool_vertical = not tool_vertical
			get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and ev.keycode == KEY_R:
		tool_vertical = not tool_vertical


## Куда ставим: мышь или курсор геймпада.
func aim_point() -> Vector2:
	if game.ControlsScript.touch and not game.ControlsScript.pad:
		return game.touch.build_point if game.touch.build_point != Vector2.INF else BASES[team_of(multiplayer.get_unique_id())] + dir_in(team_of(multiplayer.get_unique_id())) * 140.0
	return pad_cursor if game.ControlsScript.pad else layer.get_global_mouse_position()


## Геймпад: поставить выбранную постройку под курсором.
func pad_place() -> void:
	request_build(tool, snap(tool, pad_cursor, tool_vertical), tool_vertical)


## Левый стик двигает курсор стройки в пределах своей базы.
func _move_pad_cursor(delta: float) -> void:
	var base: Vector2 = BASES[team_of(multiplayer.get_unique_id())]
	if tool == "":
		pad_cursor = base + dir_in(team_of(multiplayer.get_unique_id())) * 140.0
		return
	var s: Vector2 = game.pad_nav.left_stick()
	if s.length() > 0.2:
		pad_cursor += s.limit_length(1.0) * 380.0 * delta
	pad_cursor = base + (pad_cursor - base).limit_length(BASE_R)


func _process(delta: float) -> void:
	if not on or layer == null or not is_instance_valid(layer):
		return
	if building and int(game.phase) == 3:
		building = false
		tool = ""
		game.refresh_siege_panel()
	var s_now := can_shop(multiplayer.get_unique_id())
	if s_now != shop_open:
		shop_open = s_now
		if not s_now:
			tool = ""
		game.refresh_siege_panel()
		game.refresh_arena_hud()
	if game.ControlsScript.pad and shop_open and game.pad_nav.root == null:
		_move_pad_cursor(delta)
	if last_deny_t > 0.0:
		last_deny_t -= delta
		if last_deny_t <= 0.0:
			last_deny = ""
			game.refresh_siege_panel()
	for t in flags.size():
		if flags[t]["state"] == "carried":
			var ct: Node2D = game.tanks.get(int(flags[t]["carrier"]))
			if ct:
				flags[t]["pos"] = ct.position
	layer.queue_redraw()


func _draw_layer() -> void:
	var font := ThemeDB.fallback_font
	var tt := Time.get_ticks_msec() / 1000.0
	for t in BASES.size():
		var b: Vector2 = BASES[t]
		var c: Color = TEAM_COLORS[t % TEAM_COLORS.size()]
		layer.draw_circle(b, BASE_R, Color(c, 0.07))
		if Art.enabled() and Art.has_part("siege_base"):
			Art.draw_part(layer, "siege_base", b, 0.0, 1.0, c)
		layer.draw_arc(b, BASE_R, 0, TAU, 96, Color(c, 0.45 if building else 0.25), 3.0)
		layer.draw_arc(b, CAPTURE_R, 0, TAU, 48, Color(c, 0.5), 2.0)
		layer.draw_string(font, b + Vector2(-120, -BASE_R + 26), tr("База: ") + (team_name(t) if solo else tr(TEAM_NAMES[t]).to_lower()), HORIZONTAL_ALIGNMENT_CENTER, 240, 16, Color(c, 0.7))
	for t in flags.size():
		var f: Dictionary = flags[t]
		var p: Vector2 = f["pos"]
		var c2: Color = TEAM_COLORS[t % TEAM_COLORS.size()]
		if f["state"] == "carried":
			p += Vector2(0, -34)
		if f["state"] != "home":
			layer.draw_circle(f["home"], 12, Color(c2, 0.25))  # пустая подставка
		if Art.enabled() and Art.has_part("siege_flag"):
			Art.draw_frame(layer, "siege_flag", p + Vector2(0, 14), 0.0, 1.4, int(tt * 6.0) + t, c2)
			if f["state"] == "dropped":
				var left0 := FLAG_RETURN_TIME - float(f["t"])
				layer.draw_arc(p, 30, -PI / 2, -PI / 2 + TAU * clampf(left0 / FLAG_RETURN_TIME, 0, 1), 32, Color(c2, 0.8), 3.0)
			continue
		var wave := sin(tt * 6.0 + t) * 3.0
		layer.draw_line(p + Vector2(0, 14), p + Vector2(0, -26), Color("e8e8e8"), 3.0)
		layer.draw_colored_polygon(PackedVector2Array([p + Vector2(1, -26), p + Vector2(26, -19 + wave), p + Vector2(1, -10)]), c2)
		layer.draw_polyline(PackedVector2Array([p + Vector2(1, -26), p + Vector2(26, -19 + wave), p + Vector2(1, -10)]), c2.darkened(0.4), 2.0)
		layer.draw_circle(p + Vector2(0, 14), 5, c2.darkened(0.3))
		if f["state"] == "dropped":
			var left := FLAG_RETURN_TIME - float(f["t"])
			layer.draw_arc(p, 30, -PI / 2, -PI / 2 + TAU * clampf(left / FLAG_RETURN_TIME, 0, 1), 32, Color(c2, 0.8), 3.0)
	# «призрак» постройки под мышью
	if shop_open and tool != "":
		var me := multiplayer.get_unique_id()
		var mp := snap(tool, aim_point(), tool_vertical)
		var err := can_place(team_of(me), tool, mp, tool_vertical)
		if err == "" and int(coins.get(me, 0)) < int(ITEMS[tool][1]):
			err = "Не хватает монет"
		var gc := Color(0.5, 1, 0.5, 0.45) if err == "" else Color(1, 0.35, 0.3, 0.45)
		var r := _rect_for(tool, mp, tool_vertical)
		if tool == "wall":
			layer.draw_rect(r, gc)
		else:
			layer.draw_circle(mp, 22, gc)
			layer.draw_line(mp, mp + Vector2(30, 0) * (1.0 if team_of(me) == 0 else -1.0), gc, 6.0)
			if tool == "turret":
				layer.draw_arc(mp, 504, 0, TAU, 96, Color(gc, 0.25), 2.0)
		layer.draw_string(font, mp + Vector2(-110, 44), err if err != "" else ITEMS[tool][0], HORIZONTAL_ALIGNMENT_CENTER, 220, 14, Color(1, 1, 1, 0.85))
