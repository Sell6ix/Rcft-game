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

	var c: Dictionary = RulesScript.clean({"wins": {"duel": 3, "нет": 9, "race": "x"}, "hp": 5, "off": ["twin", "twin", "мусор", 7]})
	_check("мусор в профиле отбрасывается", c == {"wins": {"duel": 3}, "hp": {}, "off": ["twin"]})
	print("[rules-test] ошибок: %d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
