extends Node
## Итоги матча: урон, уничтожения, гибели, карточки и лучшие моменты каждого игрока.
## Считает хост, в конце матча рассылает всем (rpc_recap), экран показывает main.
## По ходу матча счёт уходит клиентам для таблицы на Tab (rpc_live, scoreboard.gd).

var game: Node
var ids: Array = []          # участники (люди и боты, без построек и волн)
var dmg: Dictionary = {}
var kills: Dictionary = {}
var deaths: Dictionary = {}
var obj: Dictionary = {}     # id → забитые голы («Футбол») или привезённые флаги («Штурм»)
var best_hit: Dictionary = {}   # id → [урон, жертва]
var streak: Dictionary = {}     # id → [число, время последнего]
var best_streak: Dictionary = {}
var data: Dictionary = {}       # что пришло от хоста
var match_id := 0               # чей счёт (rules.match_id): раунды одного матча складываются
var _t := 0.0
var _send_t := 0.0
var _sent: Array = []           # хост: что клиенты уже знают

const SEND_EVERY := 0.5
## Что переносится из раунда в раунд там, где раунд начинается заново («Арена» раундами, «Штурм»).
const CARRY := ["dmg", "kills", "deaths", "obj", "best_hit", "best_streak"]


func reset(p_ids: Array) -> void:
	ids = p_ids.duplicate()
	dmg.clear()
	kills.clear()
	deaths.clear()
	obj.clear()
	_sent = []
	best_hit.clear()
	streak.clear()
	best_streak.clear()
	data = {}
	game.match_winners = []


## Счёт матча перед перезапуском раунда…
func pack() -> Dictionary:
	var out := {}
	for f in CARRY:
		out[f] = get(f).duplicate(true)
	return out


## …и обратно после reset(). Тех, кого в матче больше нет, забываем.
func restore(d: Dictionary) -> void:
	for f in CARRY:
		for id in d[f]:
			if ids.has(id):
				get(f)[id] = d[f][id]


func _process(delta: float) -> void:
	_t += delta
	_send_t += delta
	if _send_t < SEND_EVERY:
		return
	_send_t = 0.0
	if Net.is_online() and multiplayer.is_server() and not ids.is_empty() and not game.phase in [game.Phase.MENU, game.Phase.WAITING]:
		var whole := {}
		for id in dmg:
			whole[id] = int(round(float(dmg[id])))
		var now := [kills, deaths, whole, obj]
		if now != _sent:
			_sent = now.duplicate(true)
			rpc_live.rpc(kills, deaths, whole, obj)


@rpc("authority", "reliable")
func rpc_live(k: Dictionary, d: Dictionary, dm: Dictionary, o: Dictionary) -> void:
	kills = k
	deaths = d
	dmg = dm
	obj = o


## Гол или привезённый флаг (вызывает хост).
func on_objective(id: int) -> void:
	if ids.has(id):
		obj[id] = int(obj.get(id, 0)) + 1


func on_damage(attacker: int, victim: int, amount: float) -> void:
	if amount <= 0.0 or attacker == victim or not ids.has(attacker):
		return
	dmg[attacker] = float(dmg.get(attacker, 0.0)) + amount
	if amount > float(best_hit.get(attacker, [0.0])[0]):
		best_hit[attacker] = [amount, victim]


func on_kill(attacker: int, victim: int) -> void:
	if game.mode == "arena" and game.arena.submode == "siege" and game.arena.siege.is_struct(victim):
		return   # сломанная постройка — не уничтоженный танк
	if ids.has(victim):
		deaths[victim] = int(deaths.get(victim, 0)) + 1
	if attacker == victim or not ids.has(attacker):
		return
	kills[attacker] = int(kills.get(attacker, 0)) + 1
	var s: Array = streak.get(attacker, [0, -100.0])
	var n: int = s[0] + 1 if _t - float(s[1]) < 4.0 else 1   # серия: уничтожения с разрывом < 4 с
	streak[attacker] = [n, _t]
	best_streak[attacker] = maxi(int(best_streak.get(attacker, 0)), n)


## Хост: собрать итоги и разослать.
func host_send() -> void:
	if not multiplayer.is_server():
		return
	var rows: Array = []
	for id in ids:
		var names: Array = []
		for c in game.cards_taken.get(id, []):
			var cd: Dictionary = Cards.get_card(str(c))
			names.append(str(cd.get("name", c)))
		var bh: Array = best_hit.get(id, [0.0, 0])
		rows.append({"id": id, "name": _nm(id), "dmg": int(round(float(dmg.get(id, 0.0)))),
			"kills": int(kills.get(id, 0)), "deaths": int(deaths.get(id, 0)), "cards": names,
			"hit": int(round(float(bh[0]))), "hit_on": _nm(int(bh[1])) if int(bh[0]) > 0 else "",
			"streak": int(best_streak.get(id, 0)), "wins": _wins_of(id)})
	var hl: Array = []
	var top: Dictionary = _top(rows, "dmg")
	if not top.is_empty() and int(top["dmg"]) > 0:
		hl.append(tr("Больше всех урона: %s — %d") % [top["name"], top["dmg"]])
	top = _top(rows, "kills")
	if not top.is_empty() and int(top["kills"]) > 0:
		hl.append(tr("Главный охотник: %s — %s") % [top["name"], _pl(int(top["kills"]), "уничтожение", "уничтожения", "уничтожений")])
	top = _top(rows, "hit")
	if not top.is_empty() and int(top["hit"]) > 0:
		hl.append(tr("Лучший выстрел: %s — %d урона по «%s»") % [top["name"], top["hit"], top["hit_on"]])
	top = _top(rows, "streak")
	if not top.is_empty() and int(top["streak"]) >= 2:
		hl.append(tr("Серия: %s — %s подряд") % [top["name"], _pl(int(top["streak"]), "уничтожение", "уничтожения", "уничтожений")])
	var most_cards: Dictionary = {}
	for r in rows:
		if most_cards.is_empty() or r["cards"].size() > most_cards["cards"].size():
			most_cards = r
	if not most_cards.is_empty() and most_cards["cards"].size() > 0:
		hl.append(tr("Коллекционер: %s — %s") % [most_cards["name"], _pl(most_cards["cards"].size(), "карточка", "карточки", "карточек")])
	rpc_recap.rpc({"rows": rows, "hl": hl, "mode": _mode_name()})


func _wins_of(id: int) -> int:
	if game.mode == "duel" and game.teams.has(id):
		return int(game.wins.get(game.teams[id], 0))
	if game.mode == "arena":
		return int(game.arena.round_wins.get(id, 0))
	return 0


func _nm(id: int) -> String:
	return str(game.names.get(id, "Бот" if game.is_bot(id) else "Игрок"))


func _pl(n: int, one: String, few: String, many: String) -> String:
	var m10 := n % 10
	var m100 := n % 100
	var w := many
	if m10 == 1 and m100 != 11:
		w = one
	elif m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14):
		w = few
	if TranslationServer.get_locale().begins_with("en"):
		w = one if n == 1 else many
	return "%d %s" % [n, tr(w)]


func _top(rows: Array, key: String) -> Dictionary:
	var best: Dictionary = {}
	for r in rows:
		if best.is_empty() or int(r[key]) > int(best[key]):
			best = r
	return best


func _mode_name() -> String:
	if game.mode == "duel":
		if game.race.on:
			return "Гонки"
		if game.score_mode():
			return game.score_mode().mode_name()
		return "Раунды" if game.is_ffa() else ("2 на 2" if game.players.size() > 2 else "Дуэль")
	match str(game.arena.submode):
		"coop": return "Оборона"
		"trek": return "Поход"
		"poly": return "Полигон"
		"siege": return "Штурм"
	return "Арена"


@rpc("authority", "call_local", "reliable")
func rpc_recap(d: Dictionary) -> void:
	data = d
	if game.autotest:
		print("[recap] ", d["mode"], " ", d["hl"])
	if not game.tour.on:   # в турнире сразу после матча — таблица очков, итоги матча по кнопке
		game.show_recap.call_deferred()   # после экрана итогов: на нём видно, может ли игрок начать реванш
