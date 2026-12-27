extends Node
## Проверка (--hud-test): каждый режим запускается после каждого другого — сразу (как в рулетке
## и турнире), через меню и через лобби, — и на экране не должно быть ничего от прошлого.
## Эталон — что видно в режиме, пока «грязных» режимов ещё не было. Код выхода 1, если что-то осталось.

const MODES := ["Раунды", "Арена", "Оборона", "Дуэль", "2 на 2", "Полигон", "Штурм", "Гонки", "Футбол", "Царь горы", "Канонада", "Поход"]
const POLY := 5
const SIEGE := 6
const ORDER := [11, 10, 7, 8, 9, 3, 4, 0, 1, 2, SIEGE, POLY]   # режимы со своими панелями — последними
const ROUTES := ["сразу", "меню", "лобби"]

var game: Node
var fails := 0
var checks := 0


func ok(name: String, cond: bool, note: String = "") -> void:
	checks += 1
	if not cond:
		fails += 1
		print("[hud] FAIL %s %s" % [name, note])


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func start(mi: int) -> void:
	game.call(game.MENU_MODES[mi][4])
	await frames(4)


## Доводит режим до боя и пачкает экран всем, что в нём бывает.
func dirty(mi: int) -> void:
	game.countdown = 0.0
	await frames(4)
	var arena: Node = game.arena
	if mi == POLY:
		arena.level[1] = 20   # есть очки, которые можно вложить
		game.refresh_arena_hud()
		ok("%s: панель прокачки видна в бою" % MODES[mi], game.poly_panel.visible)
	elif mi == SIEGE:
		arena.siege.on = true
		arena.siege.shop_open = true
		arena.siege.tool = "wall"
		arena.siege.last_deny = "проверка"
		game.refresh_siege_panel()
		ok("%s: панель стройки видна" % MODES[mi], game.siege_panel.visible)
	for id in game.stats:   # и карточка «Зажигалка» у всех: огонь не должен перейти в следующий матч
		game.cards_taken[id] = ["fire"]
		Cards.apply(game.stats[id], "fire")
	if game.mode == "arena":
		game.arena_tab_open = true
		game.offer_hint.text = "проверка"
		game.level_label.text = "проверка"
	game.center_label.text = "проверка"
	game.death_label.text = "проверка"


## Всё видимое на экране боя: путь элемента, у надписей HUD — ещё и пустые они или нет.
func seen() -> Array:
	var out: Array = []
	_walk(game.hud, "hud", out)
	if game.arena.trek.showing():
		out.append("trek.view")
	for w in ["pick_panel", "round_panel", "over_panel", "recap_panel", "menu_panel", "lobby_panel", "pause_panel"]:
		var c: Control = game.get(w)
		if c != null and c.visible:
			out.append(w)
	if game.arena_tab_open:
		out.append("arena_tab_open")
	if game.arena.siege.tool != "":
		out.append("siege.tool")
	return out


func _walk(n: Node, path: String, out: Array) -> void:
	if not (n is CanvasItem) or not n.visible:
		return
	out.append(path + ("=текст" if n is Label and n.text != "" else ""))
	for i in n.get_child_count():
		_walk(n.get_child(i), "%s/%d" % [path, i], out)


func label(path: String) -> String:
	var i := int(path.trim_prefix("hud/").get_slice("/", 0).get_slice("=", 0))
	for v in ["poly_panel", "siege_panel", "minimap", "board_label", "level_label", "offer_row", "offer_hint", "center_label", "death_label", "score_label", "cards_left", "cards_right"]:
		if path.begins_with("hud/") and game.hud.get_child(i) == game.get(v):
			return "%s (%s)" % [v, path]
	return path


func run() -> void:
	await frames(5)
	var base := {}
	for mi in ORDER:
		await start(mi)
		base[mi] = seen()
	for a in ORDER:
		for b in ORDER:
			for r in ROUTES:
				await start(a)
				await dirty(a)
				match r:
					"меню": game._back_to_menu("")
					"лобби": game.rpc_back_to_lobby()
				await frames(1)
				await start(b)
				var now := seen()
				var extra: Array = now.filter(func(x): return not base[b].has(x)).map(label)
				var lost: Array = base[b].filter(func(x): return not now.has(x)).map(label)
				ok("%s → %s (%s)" % [MODES[a], MODES[b], r], extra.is_empty() and lost.is_empty(),
						"лишнее: %s, пропало: %s" % [extra, lost])
				# в «Штурме» бот сам покупает карточку в начале стройки, и это может быть «Зажигалка»
				var hot: Array = game.stats.keys().filter(func(id): return float(game.stats[id].get("burn", 0.0)) > 0.0 and (b != SIEGE or id > 0))
				ok("%s → %s (%s): никто не поджигает без карточек" % [MODES[a], MODES[b], r], hot.is_empty() and Cards.mutator == "", str([hot, Cards.mutator]))
				ok("%s → %s (%s): панели" % [MODES[a], MODES[b], r],
						game.poly_panel.visible == (b == POLY) and game.siege_panel.visible == (b == SIEGE))
	# запоздалое нажатие прокачки, когда уже идёт другой режим
	await start(POLY)
	await dirty(POLY)
	ok("прокачка в «Полигоне» работает", game.arena.poly._host_stat_up(1, 0))
	await start(10)
	ok("прокачка в «Канонаде» не работает", not game.arena.poly._host_stat_up(1, 0))
	print("[hud] ИТОГО: %d проверок, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)
