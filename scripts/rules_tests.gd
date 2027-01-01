extends Node
## Отладка: `--rules-test` — выключенные карточки, здоровье и число побед без запуска матча.

const RulesScript := preload("res://scripts/rules.gd")
var _fails := 0


func _check(what: String, ok: bool) -> void:
	if not ok:
		_fails += 1
	print("[rules-test] %s %s" % ["OK  " if ok else "FAIL", what])


func _ids(list: Array) -> Array:
	return list.map(func(c): return c["id"])


func _off(ids: Array) -> void:
	Cards.off = {}
	for id in ids:
		Cards.off[id] = true


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	Cards.mutator = ""
	var all: Array = _ids(Cards.CARDS)

	var listed: Array = []
	for s in RulesScript.SECTIONS:
		listed += RulesScript.cards_in(s[0])
	_check("в окне есть каждая карточка, и по одному разу", listed.size() == (Cards.CARDS + Cards.CLASSES + Cards.SYNERGIES).size())
	var loose: Array = all.filter(func(id): return RulesScript.section_of(id) == "gun" and not RulesScript.SECTION_CARDS["gun"].has(id))
	_check("у каждой карточки свой раздел %s" % [loose], loose.is_empty())
	var known: Array = []
	for s in RulesScript.SECTION_CARDS:
		known += RulesScript.SECTION_CARDS[s]
	_check("в разделах нет лишних id", known.all(func(id): return all.has(id)))
	_check("режимов столько же, сколько групп", RulesScript.MODE_GROUPS.size() == get_parent().MENU_MODES.size())

	for setup in [["дуэль", false, false], ["арена", true, false], ["гонки", false, true]]:
		Cards.arena_cards = setup[1]
		Cards.race_cards = setup[2]
		var pool: Array = all.filter(func(id): return Cards.get_card(id).get("race", false) == setup[2] and (setup[1] or not Cards.get_card(id).get("arena", false)))
		_off(pool.slice(0, pool.size() / 2))
		var clean := true
		for i in 300:
			var o: Array = Cards.random_options(3, rng, pool.slice(0, i % pool.size()), [])
			clean = clean and o.size() == 3 and o.all(func(id): return not Cards.off.has(id))
		_check("%s: выключенные не выпадают" % setup[0], clean)
		for left in [2, 1, 0]:
			_off(pool.slice(left))
			var full := true
			for i in 100:
				var o: Array = Cards.random_options(3, rng, pool.slice(0, i % pool.size()), [])
				full = full and o.size() == 3 and o[0] != o[1] and o[1] != o[2] and o[0] != o[2]
			_check("%s: включено %d — всё равно 3 разных варианта" % [setup[0], left], full)
	Cards.arena_cards = false
	Cards.race_cards = false

	_off([])
	var every: Array = _ids(Cards.CARDS)
	var rares := 0
	var one := true
	for i in 2000:
		var o: Array = Cards.random_options(5, rng, [], every, Cards.RARE_CHANCE)
		var n: int = o.filter(Cards.is_rare).size()
		rares += n
		one = one and n <= 1 and o.size() == 5
	_check("редкая — не больше одной и примерно в трети выборов из 5 (%d из 2000)" % rares, one and rares > 450 and rares < 800)
	var none := true
	for i in 500:
		none = none and not Cards.random_options(3, rng, [], every).any(Cards.is_rare)
	_check("без шанса редкие не выпадают (враги, «Штурм»)", none)
	_off(RulesScript.cards_in("rare"))
	none = true
	for i in 500:
		none = none and not Cards.random_options(5, rng, [], every, 1.0).any(Cards.is_rare)
	_check("раздел «Редкие» выключается", none)
	_off([])
	_check("синергия доступна", Cards.available_synergies(["poison", "fire"]).has("syn_toxblast"))
	_off(["syn_toxblast"])
	_check("выключенная синергия не выпадает", not Cards.available_synergies(["poison", "fire"]).has("syn_toxblast"))
	_off(Cards.class_ids())
	_check("все классы выключены — выбора класса нет", get_parent().class_pool_for(1).is_empty())
	_off([])

	Cards.hp_k = 0.5
	var s := Cards.base_stats()
	_check("здоровье 50", is_equal_approx(s["max_hp"], 50.0))
	for i in 5:
		for id in ["glass", "light", "phoenix"]:
			var before: float = s["max_hp"]
			Cards.apply(s, id)
			if i == 4:
				_check("«%s» не прибавляет здоровья" % id, s["max_hp"] <= before)
	Cards.hp_k = 1.5
	Cards.mutator = "glass"
	_check("мутатор умножает: 150 × 0.6 = 90", is_equal_approx(Cards.base_stats()["max_hp"], 90.0))
	Cards.mutator = ""
	Cards.hp_k = 1.0

	var c: Dictionary = RulesScript.clean({"wins": {"duel": 3, "нет": 9, "race": "x"}, "waves": {"coop": 10}, "hp": 5, "off": ["twin", "twin", "мусор", 7]})
	_check("мусор в профиле отбрасывается", c == {"wins": {"duel": 3}, "fights": {}, "start": {}, "time": {}, "waves": {"coop": 10}, "acts": {}, "danger": {}, "laps": {}, "tracks": {}, "pts": {}, "turn": {}, "picks": {}, "zone": {}, "hp": {}, "off": ["twin"]})

	for g in RulesScript.GROUPS:
		for key in RulesScript.GROUPS[g]["limits"]:
			_check("%s: обычный предел «%s» есть среди вариантов" % [g, key], RulesScript.LIMITS[key][1].has(RulesScript.GROUPS[g]["limits"][key]))
	var rules: Node = get_parent().rules
	Profile.rules = RulesScript.clean({"wins": {"duel": 2}, "hp": {"duel": 200}, "off": ["twin"]})
	rules.host_apply("duel")
	var id: int = rules.match_id
	_check("предел хоста действует", rules.lim("wins", 5) == 2 and id != 0)
	rules.host_extend("wins", 2)
	_check("продление: 2 → 4, матч тот же, остальные правила те же", rules.lim("wins", 5) == 4 and rules.match_id == id and is_equal_approx(Cards.hp_k, 2.0) and Cards.off.has("twin"))
	rules.host_extend("wins", 7)
	_check("продление считается от набранного: 7 → 9", rules.lim("wins", 5) == 9)
	rules.host_apply("duel")
	_check("новый матч — исходный предел и новый номер", rules.lim("wins", 5) == 2 and rules.match_id != id)
	rules.host_apply("duel", false)
	_check("обучение и быстрый онлайн — обычные правила", rules.lim("wins", 0) == 3 and rules.lim("fights", 0) == 2 and Cards.off.is_empty())
	rules.forced_limits = {"wins": 3}
	rules.host_apply("hill")
	_check("турнир: свой предел, остальное обычное", rules.lim("wins", 0) == 3 and rules.lim("pts", 0) == 20)
	rules.reset()

	# длинный матч: на руках почти вся колода
	var pool: Array = Cards.CARDS.filter(func(x): return not x.get("race", false) and not x.get("arena", false)).map(func(x): return x["id"])
	for have in [pool.size() - 4, pool.size() - 1, pool.size()]:
		var owned: Array = pool.slice(0, have)
		var three := true
		var dead := {}
		var st := Cards.base_stats()
		for x in owned:
			Cards.apply(st, x)
		for i in 300:
			var o: Array = Cards.random_options(3, rng, owned, [])
			three = three and o.size() == 3 and o[0] != o[1] and o[1] != o[2] and o[0] != o[2]
			for x in o:
				if owned.has(x) and not Cards._changes(st, x):
					dead[x] = true
		_check("взято %d из %d: три разных варианта, бесполезных повторов нет %s" % [have, pool.size(), dead.keys()], three and dead.is_empty())
	print("[rules-test] ошибок: %d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
