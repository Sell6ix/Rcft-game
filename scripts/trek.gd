extends Node
## «Поход» (под-режим арены): 1–3 игрока идут по карте с развилками. Бои, сундуки, магазины, привалы, босс в конце акта.
## Карточки, запчасти и здоровье копятся весь поход; погибли все и запасных танков нет — поход начинается заново.
##
## Весь поход — один матч: rpc_arena_start идёт один раз, а каждый бой строит свою карту (rpc_trek_fight).
## Хост решает всё и после каждого изменения рассылает состояние целиком (rpc_state): оно маленькое,
## зато у всех одинаковое, и вернувшемуся в матч хватает того же снимка.

const TrekMap := preload("res://scripts/trek_map.gd")
const OrbsScript := preload("res://scripts/orbs.gd")

const WORLD := Rect2(0, 0, 1700, 1150)
const TEAM_MAX := 3
const INSTANT := ["tk_repair", "tk_parts", "tk_spare", "tk_skip"]   # срабатывают сразу и в карточках танка не остаются
const SPARES_START := 1          # запасных танков в начале; одиночке на один больше — спасать его некому
const SPARES_MAX := 3
const BACK_TIME := 3.0           # через сколько возвращается запасной танк
const RESCUE_R := 95.0           # союзник рядом с подбитым танком…
const RESCUE_TIME := 3.0         # …поднимает его за столько секунд
const RESCUE_HP := 0.4
const DOWNED_HP := 0.35          # с чем выходит из боя тот, кого не подняли
const AFTER_FIGHT := 0.3        # ремонт после боя, доля полного здоровья
const VOTE_WAIT := 12.0          # после первого голоса остальным даётся столько
const PICK_WAIT := 45.0          # вместе: дольше никого не ждём
const SHOP_WAIT := 25.0          # после первого «Готово»
const RARES := 2                 # редких карточек на танк за поход (в других режимах — одна)
## Сила врагов на первой остановке и прибавка за каждую следующую (см. power). Подобрано прогонами ботов.
const HP_BASE := 0.62
const HP_STEP := 0.055
const DMG_BASE := 0.27
const DMG_STEP := 0.01
# С середины второго акта враги крепнут быстрее: к этому времени у танка набирается сборка.
const LATE_ROW := 3
const LATE_HP := 0.09
const LATE_DMG := 0.04
const BOSS_HP := 1.25
const BOSS_HP_ACT := 0.2          # и за каждый следующий акт
const BOSS_DMG := 0.6
const HOLD_TIME := 35.0
const BANNED := ["nova", "cls_hive"]   # «Последний довод» — взрыв при гибели, «Улей» — вагончики: в походе от них нет толку
const PRICE := {"card": 22, "ability": 20, "repair": 15, "armor": 18, "spare": 45, "reroll": 6}

var arena: Node
var game: Node
var view: Control                 # экран карты и магазина (trek_view.gd)
var on := false

# --- состояние похода (одинаково у всех, см. FIELDS) ---
const FIELDS := ["crew", "stage", "src", "act", "acts", "row", "col", "rows", "path", "parts", "spares", "hp", "votes", "left", "shop",
	"spent_phoenix", "fight_no", "won_fights", "deaths", "fight", "fight_t", "bosses_seen"]
var crew: Array = []              # кто идёт в поход: люди и боты-союзники
var stage := ""                   # pick — берут карточки, map — выбор пути, shop, fight, won, over
var src := ""                     # откуда карточки: kit, fight, elite, boss, chest, camp, deal
var act := 1
var acts := 3                     # сколько актов в этом походе, 0 — без конца
var row := -1                     # где стоим: -1 — перед первым рядом
var col := 0
var rows: Array = []
var path: Array = []              # [[ряд, номер], …] в этом акте
var parts: Dictionary = {}        # id -> запчасти
var spares := SPARES_START
var hp: Dictionary = {}           # id -> доля здоровья между боями
var votes: Dictionary = {}        # id -> остановка в следующем ряду
var left := 0.0                   # сколько ждём остальных, 0 — без отсчёта
var shop: Dictionary = {}         # id -> {"items": [[вещь, цена, продано]], "ready"}
var spent_phoenix: Array = []     # чей «Феникс» уже сработал в этом акте
var fight_no := 0
var won_fights := 0
var deaths := 0                   # сколько раз наши танки подбивали за поход
var fight: Dictionary = {}        # описание идущего боя
var fight_t := 0.0
var bosses_seen: Array = []
var rescue: Dictionary = {}       # id подбитого -> 0..1

# --- только у хоста ---
var _queue: Array = []            # волны, которые ещё не вышли
var _wave_t := 0.0
var _back: Dictionary = {}        # id -> когда вернётся на запасном танке
var _extra: Dictionary = {}       # id -> сколько карточек ещё предложить
var _nests: Array = []
var _boss_down := false
var _nest_t := 0.0
var _hold_t := 0.0
var _timer := 0.0                 # общий таймер ожидания; < 0 — не идёт
var _rescue_t := 0.0
var _was := ""                    # на чём остановились, если хост закончил матч сам
var _won_how := 0
var _marks: Node2D
var _seen := ""                   # последняя показанная остановка: новая ли она для самоигры
var log_on := OS.get_cmdline_user_args().has("--trek-log")   # замер баланса: ход похода в консоль
var debug_act := 0                # отладка: --trek-act=N
var debug_fight := ""             # отладка: --trek-fight=вид


# ---------- Начало ----------

func team() -> Array:
	return crew if on else []


func humans() -> Array:
	return team().filter(func(id): return not game.ai_driven(id))


func alive(id: int) -> bool:
	return game.tanks.has(id) and not game.tanks[id].dead


## У всех, в конце rpc_arena_start: чистый поход, танки стоят, бой не идёт.
func local_start(ids: Array, p_acts: int) -> void:
	on = true
	crew = ids.duplicate()
	acts = p_acts
	stage = ""
	src = ""
	act = 1
	row = -1
	col = 0
	rows = []
	path = []
	parts = {}
	hp = {}
	spares = SPARES_START + (1 if ids.size() == 1 else 0)
	votes = {}
	shop = {}
	spent_phoenix = []
	bosses_seen = []
	fight = {}
	fight_no = 0
	won_fights = 0
	deaths = 0
	fight_t = 0.0
	left = 0.0
	rescue = {}
	_seen = ""
	for id in ids:
		game.teams[id] = 0
		parts[id] = 0
		hp[id] = 1.0
	game.phase = game.Phase.PICK
	_music("expedition")
	_ensure_view()


## Своя музыка похода; пока её файла в сборке нет — обычная боевая.
func _music(key: String) -> void:
	Sfx.play_music(key if ResourceLoader.exists(Sfx.MUSIC_DIR + key + "_loop.ogg") else "battle")


func _ready() -> void:
	arena.boss.defeated.connect(func(_kind: String) -> void: _boss_down = true)


func _ensure_view() -> void:
	if view == null:
		view = load("res://scripts/trek_view.gd").new()
		view.trek = self
		view.game = game
		game.ui.add_child(view)


## Карта или магазин закрывают поле.
func showing() -> bool:
	return view != null and view.visible


func host_begin() -> void:
	_queue.clear()
	_back.clear()
	_extra.clear()
	_timer = -1.0
	act = maxi(1, debug_act)
	_new_act()
	for id in team():
		if debug_act > 1:
			_debug_cards(id)
		_extra[id] = 1
	src = "kit"
	stage = "pick"
	_offer_all()


## Отладка: старт с позднего акта — выдаём то, что успели бы набрать.
func _debug_cards(id: int) -> void:
	for i in TrekMap.depth(act, 0):
		var o := card_options(id, 1)
		if not o.is_empty():
			arena.rpc_arena_card.rpc(id, o[0])


func stop() -> void:
	on = false
	stage = ""
	if view != null:
		view.visible = false


func _new_act() -> void:
	row = -1
	col = 0
	path = []
	spent_phoenix = []
	# первый босс — из тех, кого проще понять; за поход никто не повторяется
	var all: Array = arena.boss.FIRST if act == 1 else arena.boss.KINDS.keys()
	var pool: Array = all.filter(func(k): return not bosses_seen.has(k))
	if pool.is_empty():
		bosses_seen = []
		pool = all.duplicate()
	var boss: String = pool[arena.rng.randi_range(0, pool.size() - 1)]
	bosses_seen.append(boss)
	rows = TrekMap.make_act(act, boss, arena.rng)


func boss_text(kind: String) -> Array:
	var b: Dictionary = arena.boss.KINDS.get(kind, {})
	return [str(b.get("name", "Босс")), str(b.get("hint", ""))]


# ---------- Состояние ----------

func pack() -> Dictionary:
	var d := {}
	for f in FIELDS:
		d[f] = get(f)
	return d


func _send() -> void:
	rpc_state.rpc(pack())


@rpc("authority", "call_local", "reliable")
func rpc_state(d: Dictionary) -> void:
	if not on:
		return
	for f in d:
		set(f, d[f].duplicate(true) if d[f] is Dictionary or d[f] is Array else d[f])
	if stage in ["pick", "map", "shop"]:
		game.phase = game.Phase.PICK
	view.refresh()
	game.refresh_arena_hud()
	var now := "%s/%d/%d" % [stage, act, row]
	if now != _seen and game.autopilot:
		_autopilot()
	_seen = now


## Самоигра: голосуем, закупаемся и едем дальше. Карточки берёт arena.rpc_offer.
func _autopilot() -> void:
	var was := [stage, act, row]
	await get_tree().create_timer(0.4).timeout
	if not on or was != [stage, act, row]:
		return
	var me := multiplayer.get_unique_id()
	if stage == "map":
		var o := options()
		vote(_bot_choice(o))
	elif stage == "shop":
		if shop.has(me):
			_bot_shopping_plan(me, func(i: int) -> void: buy(i))
		ready_shop()


# ---------- Карта ----------

## Номера остановок в следующем ряду, куда можно ехать.
func options() -> Array:
	if row >= TrekMap.ROWS or rows.is_empty():
		return []
	if row < 0:
		return range(rows[0].size())
	return rows[row][col]["to"].duplicate()


func node_now() -> Dictionary:
	return rows[row][col] if row >= 0 and row < rows.size() else {}


## Куда свернул бы осторожный игрок: побитым — на привал, целым — за добычей.
func _bot_choice(o: Array) -> int:
	var worst := 1.0
	for id in team():
		worst = minf(worst, float(hp.get(id, 1.0)))
	var best: int = o[0]
	var bw := -INF
	for c in o:
		var k: String = rows[row + 1][c]["k"]
		var w: float = {"fight": 1.0, "elite": 1.6 if worst > 0.75 else -2.0, "chest": 1.5, "shop": 1.4, "camp": 0.4 + 3.0 * (1.0 - worst), "deal": 0.9}.get(k, 1.0)
		w += arena.rng.randf() * 0.8
		if w > bw:
			bw = w
			best = c
	return best


func vote(c: int) -> void:
	rpc_vote.rpc_id(1, c)


@rpc("any_peer", "call_local", "reliable")
func rpc_vote(c: int) -> void:
	var id := _sender()
	if not multiplayer.is_server() or not on or stage != "map" or not team().has(id) or not options().has(c):
		return
	votes[id] = c
	var wait: Array = humans().filter(func(h): return not votes.has(h))
	if wait.is_empty():
		_go()
		return
	if _timer < 0.0:
		_timer = VOTE_WAIT
	left = _timer
	_send()


func _sender() -> int:
	var s := multiplayer.get_remote_sender_id()
	return s if s != 0 else multiplayer.get_unique_id()


## Голоса собраны: едем туда, куда больше; поровну — решает случай.
func _go() -> void:
	var o := options()
	var n := {}
	for id in votes:
		n[votes[id]] = int(n.get(votes[id], 0)) + 1
	var top: int = n.values().max() if not n.is_empty() else 0
	var best: Array = o.filter(func(c): return int(n.get(c, 0)) == top)
	_timer = -1.0
	left = 0.0
	votes = {}
	row += 1
	col = best[arena.rng.randi_range(0, best.size() - 1)]
	path.append([row, col])
	var k: String = node_now()["k"]
	if game.autotest or log_on:
		print("[trek] акт %d ряд %d: %s %s hp=%s запчасти=%s запас=%d" % [act, row, k, node_now()["v"], hp.values().map(func(h): return snappedf(h, 0.01)), parts.values(), spares])
	match k:
		"fight", "elite", "boss":
			_launch()
		"shop":
			_open_shop()
		_:
			src = k
			stage = "pick"
			for id in team():
				_extra[id] = 1
			_offer_all()


func _to_map() -> void:
	stage = "map"
	src = ""
	votes = {}
	_timer = -1.0
	left = 0.0
	_send()


# ---------- Карточки и находки ----------

func card_options(id: int, n: int) -> Array:
	var pool: Array = game.card_pool_for(id)
	if pool.is_empty():
		pool = Cards.CARDS.map(func(c): return c["id"])
	pool = pool.filter(func(c): return not BANNED.has(c))
	return Cards.random_options(n, arena.rng, game.cards_taken.get(id, []), pool).filter(func(c): return not BANNED.has(c))


func _ability_options(id: int, n: int) -> Array:
	var ab: Array = Cards.enabled(Cards.CARDS.map(func(c): return str(c["id"])).filter(func(c): return c.begins_with("ab_") and c.substr(3) != str(game.stats[id].get("ability", ""))))
	return _some(ab, n)


func _some(list: Array, n: int) -> Array:
	var from := list.duplicate()
	var out: Array = []
	while out.size() < n and not from.is_empty():
		out.append(from.pop_at(arena.rng.randi_range(0, from.size() - 1)))
	return out


## Что предложить игроку на этой остановке.
func _make_offer(id: int) -> Array:
	var owned: Array = game.cards_taken.get(id, [])
	match src:
		"kit":
			var cls: Array = game.class_pool_for(id).filter(func(c): return not BANNED.has(c))
			if not cls.is_empty() and game.stats[id]["class"] == "":
				return cls
		"boss":
			var rares: Array = Cards.CARDS.map(func(c): return str(c["id"])).filter(func(c): return Cards.is_rare(c) and not owned.has(c) and not Cards.off.has(c))
			if owned.filter(Cards.is_rare).size() < RARES and not rares.is_empty():
				return _some(rares, 3)
		"chest":
			return _ability_options(id, 1) + card_options(id, 1) + (["tk_spare"] if spares < SPARES_MAX and arena.rng.randf() < 0.35 else ["tk_parts"])
		"camp":
			return ["tk_repair", "tk_armor", "tk_parts"]
		"deal":
			return ["tk_pact", "tk_loan", "tk_skip"]
	return card_options(id, game.pick_count())


func _offer(id: int) -> void:
	_extra[id] = int(_extra.get(id, 0)) - 1
	var opts := _make_offer(id)
	if opts.is_empty():
		return
	if game.ai_driven(id):
		var c: String = opts[arena.rng.randi_range(0, opts.size() - 1)]
		if c == "tk_parts" and float(hp.get(id, 1.0)) < 0.6 and opts.has("tk_repair"):
			c = "tk_repair"
		arena.rpc_arena_card.rpc(id, c)
		return
	arena.pending[id].append(opts)
	if id == multiplayer.get_unique_id():
		arena.rpc_offer(opts)
	else:
		arena.rpc_offer.rpc_id(id, opts)


func _offer_all() -> void:
	_timer = PICK_WAIT if humans().size() > 1 else -1.0
	left = 0.0
	_send()   # сначала экран карты, потом карточки поверх него
	for id in team():
		_offer(id)
	_check_picked()


## Кто ещё выбирает карточку.
func picking() -> Array:
	return arena.pending.keys().filter(func(id): return not arena.pending[id].is_empty())


func _check_picked() -> void:
	if stage != "pick":
		return
	for id in team():
		while int(_extra.get(id, 0)) > 0 and arena.pending[id].is_empty():
			_offer(id)
			if arena.pending[id].is_empty() and not game.ai_driven(id):
				break
	if not picking().is_empty():
		_send()
		return
	if row >= TrekMap.ROWS:
		act += 1
		_new_act()
	_to_map()


## У всех: игрок взял карточку или находку. Обычные карточки уже применены (arena.rpc_arena_card).
func take(id: int, card: String) -> void:
	match card:
		"tk_repair": hp[id] = minf(1.0, float(hp.get(id, 1.0)) + 0.6)
		"tk_skip": hp[id] = minf(1.0, float(hp.get(id, 1.0)) + 0.15)
		"tk_parts": parts[id] = int(parts.get(id, 0)) + 25
		"tk_loan": parts[id] = int(parts.get(id, 0)) + 60
		"tk_spare": spares = mini(SPARES_MAX, spares + 1)
		"tk_pact": _extra[id] = int(_extra.get(id, 0)) + 2
	if multiplayer.is_server() and stage == "pick":
		if card == "tk_pact":
			src = "deal_cards"
		_check_picked.call_deferred()


func pick_title() -> String:
	var first := "" if arena.my_offers.is_empty() else str(arena.my_offers[0][0])
	if first.begins_with("cls_"):
		return "Поход начинается: выберите танк"
	if first == "tk_pact":
		return "Сделка: чем платить и что взять"
	if first != "" and Cards.is_rare(first):
		return "Босс повержен: редкая карточка"
	return {"chest": "Сундук: возьмите одно", "camp": "Привал: на что потратить время", "elite": "Элита разбита: добыча"}.get(src, "Новая карточка")


# ---------- Магазин ----------

func _open_shop() -> void:
	stage = "shop"
	src = ""
	shop = {}
	for id in team():
		shop[id] = {"items": _shop_items(id, true), "ready": false}
	_timer = -1.0
	left = 0.0
	_send()
	for id in team():
		if game.ai_driven(id):
			_bot_shopping_plan(id, func(i: int) -> void: _buy(id, i))
			shop[id]["ready"] = true
	_send()


func _shop_items(id: int, services: bool) -> Array:
	var out: Array = []
	for c in card_options(id, 4):
		out.append([c, int(PRICE["card"]) + arena.rng.randi_range(-3, 6), false])
	for c in _ability_options(id, 1):
		out.append([c, int(PRICE["ability"]) + arena.rng.randi_range(-2, 5), false])
	if services:
		out.append_array([["tk_repair", PRICE["repair"], false], ["tk_armor", PRICE["armor"], false], ["tk_spare", PRICE["spare"], false], ["reroll", PRICE["reroll"], false]])
	return out


## Что купит бот: сначала ремонт, потом случайные карточки, пока хватает.
func _bot_shopping_plan(id: int, do: Callable) -> void:
	var items: Array = shop[id]["items"]
	var money := int(parts.get(id, 0))
	var order: Array = range(items.size())
	order.sort_custom(func(a, b): return hash([items[a][0], fight_no]) < hash([items[b][0], fight_no]))
	order.sort_custom(func(a, b): return int(items[a][0] == "tk_repair") > int(items[b][0] == "tk_repair"))
	for i in order:
		var it: Array = items[i]
		if it[2] or it[0] == "reroll" or int(it[1]) > money or why_not(id, i) != "":
			continue
		if it[0] == "tk_repair" and float(hp.get(id, 1.0)) > 0.7:
			continue
		money -= int(it[1])
		do.call(i)


## Почему эту вещь сейчас не купить ("" — можно).
func why_not(id: int, i: int) -> String:
	if not shop.has(id) or i < 0 or i >= shop[id]["items"].size():
		return "Нет в продаже"
	var it: Array = shop[id]["items"][i]
	if it[2]:
		return "Куплено"
	if it[0] == "tk_repair" and float(hp.get(id, 1.0)) >= 0.995:
		return "Танк цел"
	if it[0] == "tk_spare" and spares >= SPARES_MAX:
		return "Больше не увезти"
	if int(it[1]) > int(parts.get(id, 0)):
		return "Не хватает запчастей"
	return ""


func buy(i: int) -> void:
	var me := multiplayer.get_unique_id()
	if why_not(me, i) == "":
		rpc_buy.rpc_id(1, i, str(shop[me]["items"][i][0]))


@rpc("any_peer", "call_local", "reliable")
func rpc_buy(i: int, what: String) -> void:
	var id := _sender()
	# вещь сверяем с прилавком: пока шла покупка, он мог обновиться
	if not multiplayer.is_server() or not on or stage != "shop" or why_not(id, i) != "" or str(shop[id]["items"][i][0]) != what:
		return
	_buy(id, i)
	_send()


func _buy(id: int, i: int) -> void:
	var it: Array = shop[id]["items"][i]
	parts[id] = int(parts[id]) - int(it[1])
	if it[0] == "reroll":
		var rest: Array = shop[id]["items"].filter(func(x): return str(x[0]).begins_with("tk_") or x[0] == "reroll")
		rest[-1] = ["reroll", int(it[1]) + 4, false]
		shop[id]["items"] = _shop_items(id, false) + rest
		return
	it[2] = it[0] != "tk_armor"
	if it[0] == "tk_armor":
		it[1] = int(it[1]) + 10   # укреплять можно сколько угодно, но каждый раз дороже
	arena.rpc_arena_card.rpc(id, it[0])


func ready_shop() -> void:
	rpc_ready.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func rpc_ready() -> void:
	var id := _sender()
	if not multiplayer.is_server() or not on or stage != "shop" or not shop.has(id):
		return
	shop[id]["ready"] = true
	if _timer < 0.0:
		_timer = SHOP_WAIT
	left = _timer
	_check_shop()


func _check_shop() -> void:
	if stage != "shop":
		return
	if humans().all(func(h): return shop.get(h, {"ready": true})["ready"]):
		shop = {}
		_to_map()
	else:
		_send()


# ---------- Бой ----------

func _launch() -> void:
	var n := node_now()
	var rng: RandomNumberGenerator = arena.rng
	var seed := randi()
	var v: String = n["v"] if debug_fight == "" or n["k"] == "boss" else debug_fight
	fight_no += 1
	var def := {"k": n["k"], "v": v, "seed": seed, "no": fight_no, "ids": team(), "live": _live_def(v, rng), "goal": 0.0}
	if v == "hold" and n["k"] != "boss":
		def["goal"] = HOLD_TIME
	fight = def
	stage = "fight"
	src = ""
	fight_t = 0.0
	_back.clear()
	_nests.clear()
	_queue.clear()
	_boss_down = false
	rescue = {}
	# точки появления: команда рядом, слева; враги выйдут с другой стороны
	arena.WORLD = WORLD
	arena.wall_rects = _walls(def)
	var spawns := {}
	for i in def["ids"].size():
		spawns[def["ids"][i]] = _free_near(Vector2(220, WORLD.size.y / 2.0 + (i - (def["ids"].size() - 1) / 2.0) * 110.0), def)
	def["spawns"] = spawns
	rpc_trek_fight.rpc(def, pack())
	_plan(def)


## Механизмы живых карт: порталы или ленты со стальными стенами.
func _live_def(v: String, rng: RandomNumberGenerator) -> Dictionary:
	var w := WORLD.size
	match TrekMap.FIGHTS.get(v, {}).get("live", ""):
		"gates":
			var j := rng.randf_range(-60.0, 60.0)
			return {"sym": "rot", "belts": [], "movers": [], "gates": [
				[Vector2(420, 230 + j), Vector2(w.x - 420, w.y - 230 - j)],
				[Vector2(420, w.y - 230 + j), Vector2(w.x - 420, 230 - j)]]}
		"works":
			var d := 1.0 if rng.randf() < 0.5 else -1.0
			return {"sym": "rot", "gates": [], "belts": [
				[Rect2(450, 250, 800, 90), Vector2(d, 0)], [Rect2(450, w.y - 340, 800, 90), Vector2(-d, 0)]],
				"movers": [
				{"r": Rect2(620, 430, 40, 130), "to": Vector2(0, 160), "t": 5.0, "ph": 0.0},
				{"r": Rect2(w.x - 660, 430, 40, 130), "to": Vector2(0, 160), "t": 5.0, "ph": 0.5}]}
	return {}


func _reserved(def: Dictionary) -> Array:
	var out: Array = []
	for g in def["live"].get("gates", []):
		for p in g:
			out.append(Rect2(p - Vector2.ONE * 60.0, Vector2.ONE * 120.0))
	for b in def["live"].get("belts", []):
		out.append(b[0])
	for m in def["live"].get("movers", []):
		var r: Rect2 = m["r"]
		out.append(r.merge(Rect2(r.position + m["to"], r.size)).grow(50.0))
	return out


## Стены боя: общие для всех, от seed. Старт команды и механизмы свободны.
func _walls(def: Dictionary) -> Array:
	var keep := _reserved(def)
	keep.append(Rect2(120, WORLD.size.y / 2.0 - 220, 220, 440))
	return arena._gen_walls(int(def["seed"]), 13).filter(func(w): return not keep.any(func(k): return k.intersects(w.grow(24.0))))


func _free_near(p: Vector2, def: Dictionary) -> Vector2:
	var keep := _reserved(def)
	for i in 12:
		var q: Vector2 = arena._near_free_point(p).clamp(Vector2(60, 60), WORLD.size - Vector2(60, 60))
		if not keep.any(func(k): return k.has_point(q)):
			return q
	return p


## Все: новая карта, свои танки на местах, отсчёт.
@rpc("authority", "call_local", "reliable")
func rpc_trek_fight(def: Dictionary, st: Dictionary) -> void:
	if not on:
		return
	for f in st:
		set(f, st[f].duplicate(true) if st[f] is Dictionary or st[f] is Array else st[f])
	fight = def.duplicate(true)
	var ids: Array = def["ids"]
	arena.my_offers.clear()
	game.close_card_screen()
	view.refresh()
	_clear_enemies()
	game._clear_world()
	game.players = ids.duplicate()
	game.round_num = int(def["no"])
	arena.round_no = act           # по акту меняется пол
	arena.WORLD = WORLD
	arena.wall_rects = _walls(def)
	arena.meteors.clear()
	arena._meteor_left = 0.0
	arena._ram_cd.clear()
	arena._respawn_at.clear()
	arena._crate_timer = INF       # ящики в походе только выпадают из врагов
	game.set_world(WORLD, arena.wall_rects)
	if not def["live"].is_empty():
		game.live._build(def["live"])
	_new_ground()
	var spots: Array = def["spawns"].values()
	game.spawn_props(int(def["seed"]) + 1, 20, 9, WORLD.grow(-60), arena.wall_rects + _reserved(def), spots)
	for id in ids:
		game.spawn_tank(id, def["spawns"][id], 0.0)
		arena._apply_perm(id)
		var t: Node2D = game.tanks[id]
		t.hp = maxf(1.0, float(t.st["max_hp"]) * float(hp.get(id, 1.0)))
		t.phoenix_used = spent_phoenix.has(id)
	arena.active = true
	fight_t = 0.0
	rescue = {}
	_music("boss" if def["k"] == "boss" else "expedition")
	game.start_countdown(2.6)
	game.refresh_arena_hud()


func _clear_enemies() -> void:
	arena.bosses.clear()
	arena.boss.reset()
	for id in game.teams.keys():
		if game.teams[id] != 0:
			game.teams.erase(id)
			game.stats.erase(id)
			game.cards_taken.erase(id)
			game.names.erase(id)


func _new_ground() -> void:
	arena.orbs_node = OrbsScript.new()
	arena.orbs_node.name = "Orbs"
	arena.orbs_node.arena = arena
	game.world.add_child(arena.orbs_node)
	game.world.move_child(arena.orbs_node, 1)
	_marks = Node2D.new()
	_marks.name = "TrekMarks"
	game.world.add_child(_marks)
	_marks.draw.connect(_draw_marks)


## Заголовок боя для отсчёта и верхней строки.
func fight_title() -> String:
	if fight.is_empty():
		return tr("Поход")
	if fight["k"] == "boss":
		return tr(boss_text(fight["v"])[0])
	var t: String = tr(TrekMap.FIGHTS[fight["v"]]["name"])
	return t if fight["k"] == "fight" else tr("Элита: %s") % t


func fight_hint() -> String:
	if fight.is_empty():
		return ""
	return tr(boss_text(fight["v"])[1]) if fight["k"] == "boss" else tr(TrekMap.FIGHTS[fight["v"]]["hint"])


## Сила врагов растёт с каждой остановкой; одному игроку легче: спасти его некому.
func power() -> float:
	return float(TrekMap.depth(act, maxi(0, row)))


func _enemy(type: String, hp_k := 1.0) -> Array:
	var d := power()
	var size := team().size()
	var s := Cards.base_stats()
	var late := maxf(0.0, d - TrekMap.depth(2, LATE_ROW))
	s["max_hp"] *= (HP_BASE + HP_STEP * d + LATE_HP * late) / Cards.hp_k * hp_k
	s["damage"] *= DMG_BASE + DMG_STEP * d + LATE_DMG * late
	if size == 1:
		s["max_hp"] *= 0.85
		s["damage"] *= 0.8
	s["speed"] *= 0.85
	s["cooldown"] *= 1.4
	s["reload"] *= 1.3
	match type:
		"Рой":
			s["max_hp"] *= 0.4
			s["speed"] *= 1.3
			s["damage"] *= 0.6
		"Трутень":
			s["max_hp"] *= 0.35
			s["speed"] *= 1.15
			s["damage"] *= 0.5
			s["cooldown"] *= 1.4
			s["bullet_size"] = 4.0
		"Командир":
			s["max_hp"] *= 2.6
			s["damage"] *= 1.15
			s["shots"] = 2
			s["ammo"] = 4
		"Гнездо":
			s["max_hp"] *= 1.7
			s["speed"] = 0.0
			s["turn_speed"] = 0.0
			s["ammo"] = 0
			s["ability"] = "none"
			s["nest"] = 1
		_:
			arena._type_stats(s, type)
	if not type in ["Гнездо", "Трутень", "Рой"]:
		var pool: Array = Cards.enabled(arena.ENEMY_CARDS)
		var owned: Array = []
		for i in (act - 1 + (1 + act if type == "Командир" else 0) if not pool.is_empty() else 0):
			var c: Array = Cards.random_options(1, arena.rng, owned, pool)
			if not c.is_empty():
				owned.append(c[0])
				Cards.apply(s, c[0])
	arena._enemy_counter += 1
	return [game.BOT_ID + 100 + arena._enemy_counter, _spawn_spot(), s, false, type]


func _spawn_spot() -> Vector2:
	var best := Vector2(WORLD.size.x - 200, WORLD.size.y / 2.0)
	var bd := -1.0
	for i in 6:
		var p: Vector2 = _free_near(arena.find_spawn(0), fight)
		var d := INF
		for id in team():
			if alive(id):
				d = minf(d, p.distance_to(game.tanks[id].position))
		if d > bd:
			bd = d
			best = p
	return best


func _mix(n: int, types: Array, hp_k := 1.0) -> Array:
	var out: Array = []
	for i in n:
		out.append([types[arena.rng.randi_range(0, types.size() - 1)], hp_k])
	return out


## Что выйдет в этом бою: список волн, волна — список [тип, запас прочности].
func _plan(def: Dictionary) -> void:
	var d := power()
	var size := team().size()
	# n — сколько врагов выходит разом; волн обычно три, следующая выходит, когда от прошлой остался один
	var n := int(round(2.0 + d * 0.16 + (size - 1) * 1.1))
	var some: Array = ["Враг", "Враг", "Скаут"]
	if d >= 3: some.append("Штурмовик")
	if d >= 6: some.append("Подрывник")
	if d >= 8: some.append("Снайпер")
	_wave_t = 0.0
	_nest_t = 2.0
	_hold_t = 0.0
	if def["k"] == "boss":
		_queue = [[["БОСС", 1.0]]]
		return
	match str(def["v"]):
		"swarm":
			_queue = [_mix(n + 1, ["Рой"]), _mix(n + 2, ["Рой"]), _mix(n + 3, ["Рой"])]
		"nests":
			_queue = [_mix(2 if d < 6 and size < 3 else 3, ["Гнездо"]) + _mix(maxi(1, n - 1), some)]
		"hold":
			_queue = []
		"snipers":
			_queue = [_mix(maxi(1, n - 1), ["Снайпер"]), _mix(maxi(1, n - 1), ["Снайпер"]) + _mix(1, ["Скаут"]), _mix(maxi(1, n - 2), ["Снайпер"]) + _mix(2, ["Скаут"])]
		"bombers":
			_queue = [_mix(maxi(1, n - 1), ["Подрывник"]) + _mix(1, ["Враг"]), _mix(n, ["Подрывник"]), _mix(maxi(1, n - 1), ["Подрывник"]) + _mix(1, ["Скаут"])]
		"armor":
			_queue = [_mix(maxi(1, n - 1), ["Штурмовик"], 1.2), _mix(maxi(2, n - 1), ["Штурмовик"], 1.2)]
		"meteors":
			_queue = [_mix(n, some), _mix(n, some), _mix(n, some)]
			arena._meteor_left = 90.0
		_:
			_queue = [_mix(n, some), _mix(n, some), _mix(n + 1, some)]
	if def["k"] == "elite":
		_queue[-1].append(["Командир", 1.0])


func _spawn(list: Array) -> void:
	var out: Array = []
	for e in list:
		if e[0] == "БОСС":
			arena.boss.host_spawn(fight["v"], act * 2 - 1, team().size(), Vector2(WORLD.size.x - 300, WORLD.size.y / 2.0), {"hp": BOSS_HP + BOSS_HP_ACT * (act - 1), "dmg": BOSS_DMG})
			continue
		var x := _enemy(e[0], e[1])
		if e[0] == "Гнездо":
			x[1] = _nest_spot(_nests.size())
			_nests.append(x[0])
		out.append(x)
	if not out.is_empty():
		arena.rpc_add_enemies.rpc(out)


## Гнёзда далеко друг от друга и не у старта.
func _nest_spot(i: int) -> Vector2:
	var spots := [Vector2(WORLD.size.x - 230, 230), Vector2(WORLD.size.x - 230, WORLD.size.y - 230), Vector2(WORLD.size.x * 0.52, WORLD.size.y * 0.5)]
	return _free_near(spots[i % 3], fight)


func enemies_left() -> int:
	return arena._coop_enemies_alive()


func _process(delta: float) -> void:
	if not on:
		return
	if left > 0.0:
		left = maxf(0.0, left - delta)
	if is_instance_valid(_marks):
		_marks.queue_redraw()


func _physics_process(delta: float) -> void:
	if not on or not arena.active:
		return
	if game.phase == game.Phase.FIGHT and stage == "fight":
		fight_t += delta
	if not multiplayer.is_server() or _timer < 0.0 or not stage in ["pick", "map", "shop"]:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = -1.0
	match stage:
		"map":
			_go()
		"shop":
			shop = {}
			_to_map()
		"pick":
			_pick_for_slow()


## Время вышло: тем, кто не успел, достаётся случайная карточка.
func _pick_for_slow() -> void:
	for id in picking():
		for opts in arena.pending[id].duplicate():
			arena.rpc_arena_card.rpc(id, opts[arena.rng.randi_range(0, opts.size() - 1)])
		arena.pending[id] = []
		arena._send_offers(id)
	_timer = PICK_WAIT
	_check_picked()


## Хост, каждый кадр боя (зовёт arena).
func host_tick(delta: float) -> void:
	if stage != "fight":
		return
	_wave_t -= delta
	var n := enemies_left()
	if not _queue.is_empty() and (n == 0 or (n <= 1 and _wave_t <= 0.0 and _nests.is_empty())):
		_spawn(_queue.pop_front())
		_wave_t = 6.0
		return
	arena._host_meteors(delta)
	_tick_nests(delta)
	_tick_hold(delta)
	_tick_back()
	_tick_rescue(delta)
	if _is_won():
		_win()


func _tick_nests(delta: float) -> void:
	if _nests.is_empty():
		return
	_nest_t -= delta
	if _nest_t > 0.0:
		return
	_nest_t = maxf(2.6, 5.0 - 0.15 * power())
	if enemies_left() >= 6 + team().size() * 2:
		return
	var live: Array = _nests.filter(func(id): return alive(id))
	if live.is_empty():
		return
	var from: int = live[arena.rng.randi_range(0, live.size() - 1)]
	var e := _enemy("Трутень")
	e[1] = _free_near(game.tanks[from].position + Vector2.RIGHT.rotated(arena.rng.randf() * TAU) * 80.0, fight)
	arena.rpc_add_enemies.rpc([e])


func _tick_hold(delta: float) -> void:
	if float(fight["goal"]) <= 0.0:
		return
	_hold_t -= delta
	if _hold_t > 0.0:
		return
	_hold_t = 1.6
	if enemies_left() < 2 + team().size() + int(power() / 5.0) and fight_t < float(fight["goal"]) - 3.0:
		_spawn(_mix(1, ["Враг", "Скаут"] + (["Штурмовик"] if power() > 7 else []), 0.75))


func _is_won() -> bool:
	if not _queue.is_empty() or fight_t < 1.0:
		return false
	if float(fight["goal"]) > 0.0:
		return fight_t >= float(fight["goal"])
	if fight["k"] == "boss":
		return _boss_down
	if fight["v"] == "nests":
		return not _nests.any(func(id): return alive(id))
	return enemies_left() == 0


## Урон вне боя ничего не решает: враг добит, а его снаряд ещё летит.
func safe() -> bool:
	return stage != "fight"


func _win() -> void:
	var k: String = fight["k"]
	stage = "won"
	won_fights += 1
	_nests.clear()
	_back.clear()
	arena._meteor_left = 0.0
	for id in team():
		var t: Node2D = game.tanks[id]
		var share: float = DOWNED_HP if t.dead else minf(1.0, t.hp / float(t.st["max_hp"]) + AFTER_FIGHT)
		hp[id] = 1.0 if k == "boss" else share
		parts[id] = int(parts.get(id, 0)) + TrekMap.parts_for(k, act)
		if t.phoenix_used and k != "boss" and not spent_phoenix.has(id):
			spent_phoenix.append(id)
		_extra[id] = 2 if k == "elite" else 1
	if game.autotest or log_on:
		print("[trek] бой %d выигран за %.0f с: %s, подбито %d" % [fight_no, fight_t, fight["v"], deaths])
	if k == "boss":
		spares = mini(SPARES_MAX, spares + 1)   # новый акт — новый запасной
	rpc_won.rpc(pack())
	var gen: int = game.world_gen
	await get_tree().create_timer(1.6).timeout
	if not on or gen != game.world_gen or stage != "won":
		return
	_after_win(k)


func _after_win(k: String) -> void:
	if k == "boss" and act >= acts and acts > 0:
		_was = "won"
		_over(1)
		return
	src = k
	stage = "pick"
	_offer_all()


## Все: бой выигран — оставшаяся мелочь разбегается.
@rpc("authority", "call_local", "reliable")
func rpc_won(st: Dictionary) -> void:
	for f in st:
		set(f, st[f].duplicate(true) if st[f] is Dictionary or st[f] is Array else st[f])
	for id in game.teams.keys():
		if game.teams[id] != 0 and game.tanks.has(id):
			if not game.tanks[id].dead:
				game.spawn_fx(game.tanks[id].position, 40.0, Color("ffb347"), 0.4, true)
			arena.rpc_remove_enemy(id)
	arena.meteors.clear()
	var k: String = fight["k"]
	game.progress.event("trek_fight")
	if k == "boss":
		game.progress.event("trek_boss")
	game.flash_text((tr("Акт %d пройден!") % act if k == "boss" else tr("Бой выигран!")) + tr("   Запчасти: +%d") % TrekMap.parts_for(k, act), 1.5)
	Sfx.play("level", null, -4.0)


# ---------- Гибель и спасение ----------

func host_on_death(victim: int, attacker: int) -> void:
	if game.teams.get(victim, -1) == 1:
		if arena.kills.has(attacker):
			arena.kills[attacker] += 1
			arena.score[attacker] += 30 if arena.bosses.has(victim) and not arena.boss.is_fake(victim) else 5
		arena.boss.host_on_death(victim, attacker)
		if stage == "fight" and not arena.boss.info.has(victim) and arena.rng.randf() < 0.12:
			arena.crate_counter += 1
			arena.rpc_crate_add.rpc(arena.crate_counter, game.tanks[victim].position, "repair" if arena.rng.randf() < 0.6 else "overdrive")
		arena.rpc_scores.rpc(arena.score, arena.kills)
		var gen: int = game.world_gen
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if arena.active and gen == game.world_gen:
				arena.rpc_remove_enemy.rpc(victim))
		return
	if stage != "fight":
		return
	deaths += 1
	if spares > 0:
		spares -= 1
		_back[victim] = arena.clock + BACK_TIME
		_send()
		return
	_send()
	if team().any(func(id): return alive(id) or _back.has(id)):
		return
	stage = "won"   # до экрана итогов бой уже ничего не решает
	var gen2: int = game.world_gen
	await get_tree().create_timer(1.2).timeout
	if on and gen2 == game.world_gen:
		_over(0)


## Вернётся ли этот танк сам.
func returns(id: int) -> bool:
	return _back.has(id)


func _tick_back() -> void:
	for id in _back.keys():
		if arena.clock < float(_back[id]):
			continue
		_back.erase(id)
		var p := Vector2(200, WORLD.size.y / 2.0)
		var mates: Array = team().filter(func(m): return alive(m))
		if not mates.is_empty():
			p = game.tanks[mates[0]].position
		rpc_revive.rpc(id, _free_near(p, fight) if not mates.is_empty() else _spawn_spot(), 1.0)


func _tick_rescue(delta: float) -> void:
	var was := rescue.duplicate()
	for id in team():
		if alive(id) or _back.has(id):
			rescue.erase(id)
			continue
		var near: bool = team().any(func(m): return m != id and alive(m) and game.tanks[m].position.distance_to(game.tanks[id].position) < RESCUE_R)
		rescue[id] = clampf(float(rescue.get(id, 0.0)) + (delta / RESCUE_TIME if near else -delta / RESCUE_TIME), 0.0, 1.0)
		if rescue[id] >= 1.0:
			rescue.erase(id)
			rpc_revive.rpc(id, game.tanks[id].position, RESCUE_HP)
	_rescue_t -= delta
	if was.keys() != rescue.keys() or (_rescue_t <= 0.0 and was != rescue):
		_rescue_t = 0.15
		rpc_rescue.rpc(rescue)


@rpc("authority", "call_remote", "reliable")
func rpc_rescue(d: Dictionary) -> void:
	rescue = d


@rpc("authority", "call_local", "reliable")
func rpc_revive(id: int, pos: Vector2, share: float) -> void:
	if not game.tanks.has(id):
		return
	var used: bool = game.tanks[id].phoenix_used
	arena.rpc_arena_respawn(id, pos, false)
	var t: Node2D = game.tanks[id]
	t.hp = maxf(1.0, float(t.st["max_hp"]) * share)
	t.phoenix_used = used or spent_phoenix.has(id)
	t.protect_left = 2.5
	rescue.erase(id)
	game.spawn_fx(pos, 60.0, Color("7ee081"), 0.5, false)
	Sfx.play("crate", pos)
	if id == multiplayer.get_unique_id():
		game.flash_text("Запасной танк в строю!" if share >= 1.0 else "Вас подняли!")


## Куда ехать боту-союзнику: спасать подбитого, если он недалеко.
func ai_goal(from: Vector2, id: int) -> Variant:
	if game.teams.get(id, 0) != 0:
		return null
	for d in rescue:
		if d != id and game.tanks.has(d) and from.distance_to(game.tanks[d].position) < 900.0:
			return game.tanks[d].position
	return null


func death_text() -> String:
	var me := multiplayer.get_unique_id()
	if stage != "fight" or not game.tanks.has(me) or not game.tanks[me].dead:
		return ""
	if rescue.has(me):
		return tr("Танк подбит. Союзник рядом поднимет вас за 3 секунды") if float(rescue[me]) <= 0.0 else tr("Вас поднимают… %d%%") % int(float(rescue[me]) * 100.0)
	if team().size() > 1 or spares > 0 or fight_t > 0.0:
		return tr("Танк подбит. Возвращаетесь на запасном…") if multiplayer.is_server() and _back.has(me) or not multiplayer.is_server() else tr("Танк подбит")
	return ""


func level_text() -> String:
	var me := multiplayer.get_unique_id()
	var cls := str(game.stats.get(me, {}).get("class", ""))
	return tr("Запчасти %d   карточек %d   %s") % [int(parts.get(me, 0)), game.cards_taken.get(me, []).size(), tr(Cards.get_card(cls)["name"]) if cls != "" else ""]


func hud_text() -> String:
	var t := tr("Акт %d   %s") % [act, fight_title()]
	if stage == "fight":
		if float(fight.get("goal", 0.0)) > 0.0:
			t += tr("   продержаться: %d с") % int(ceil(maxf(0.0, float(fight["goal"]) - fight_t)))
		elif fight.get("v", "") == "nests" and fight["k"] == "fight":
			t += tr("   гнёзд: %d") % game.teams.keys().filter(func(id): return game.teams[id] == 1 and alive(id) and int(game.stats[id].get("nest", 0)) > 0).size()
		else:
			t += tr("   врагов: %d") % enemies_left()
	return t + tr("   запасных танков: %d") % spares


## Круг вокруг подбитого союзника: видно, где встать и сколько осталось.
func _draw_marks() -> void:
	for id in rescue:
		if not game.tanks.has(id):
			continue
		var p: Vector2 = game.tanks[id].position
		var k: float = float(rescue[id])
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
		_marks.draw_circle(p, RESCUE_R, Color(0.5, 0.9, 0.55, 0.08 + 0.05 * pulse))
		_marks.draw_arc(p, RESCUE_R, 0, TAU, 48, Color(0.5, 0.9, 0.55, 0.55), 2.0)
		if k > 0.0:
			_marks.draw_arc(p, RESCUE_R, -PI / 2.0, -PI / 2.0 + TAU * k, 48, Color("7ee081"), 7.0)
		_marks.draw_line(p + Vector2(-11, -44), p + Vector2(11, -44), Color("7ee081"), 6.0)
		_marks.draw_line(p + Vector2(0, -55), p + Vector2(0, -33), Color("7ee081"), 6.0)


# ---------- Конец ----------

## how: 0 — погибли все, 1 — поход пройден, 2 — матч закончил хост.
func _over(how: int) -> void:
	if log_on:
		print("[trek] ", ["погибли все", "ПОХОД ПРОЙДЕН", "закончен хостом"][how], ", карточек ", team().map(func(id): return game.cards_taken[id].size()))
	_won_how = how
	_timer = -1.0
	rpc_over.rpc(how, arena.score, arena.kills, pack())


func host_finish() -> void:
	_was = stage
	_over(2)


@rpc("authority", "call_local", "reliable")
func rpc_over(how: int, s: Dictionary, k: Dictionary, st: Dictionary) -> void:
	for f in st:
		set(f, st[f].duplicate(true) if st[f] is Dictionary or st[f] is Array else st[f])
	stage = "over"
	arena.score = s
	arena.kills = k
	arena.active = false
	arena.my_offers.clear()
	game.close_card_screen()
	view.refresh()
	game.show_trek_over(how)


## Сколько актов пройдено целиком.
func acts_done(how: int) -> int:
	return act if how == 1 else act - 1


## Хост: «Продолжить» — ещё акт после победы или с того же места, если матч закончили раньше.
func host_continue() -> void:
	if _won_how == 1 and acts > 0:
		game.rules.host_extend("acts", act)
		acts = maxi(act + 1, game.rules.lim("acts", act + 3))
	rpc_go_on.rpc()
	game.rejoin.host_resume_waiting()
	if _won_how == 1:
		_after_win("boss")
	elif _was in ["fight", "won"]:
		_launch()
	else:
		stage = _was
		_send()
		for id in humans():
			arena._send_offers(id)
		_check_picked()


@rpc("authority", "call_local", "reliable")
func rpc_go_on() -> void:
	if game.phase != game.Phase.MATCH_OVER:
		return
	game.close_over()
	arena.active = true
	game.phase = game.Phase.PICK


## Вернувшийся в матч: состояние уже скопировано, осталось показать экран.
func on_resume() -> void:
	_ensure_view()
	view.refresh()
