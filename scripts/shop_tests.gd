extends Node
## `--shop-test` — магазин: список и цены, покупка, примерка, начисление за матч, сохранение, перевод.
## Профиль на диске не меняется: проверка файла идёт через временную копию.

const Items := preload("res://scripts/shop_items.gd")
const Look := preload("res://scripts/look.gd")
## Что игроки уже могли носить в 0.21.3. Продавать это нельзя.
const RELEASED := {
	"skin": ["plain", "stripes", "camo", "digital", "flame", "gold", "tiger", "hex", "checker", "zigzag", "dots", "arctic", "racing", "split"],
	"emblem": ["none", "star", "bolt", "heart", "skull", "crown", "paw", "target", "wing"],
	"exhaust": ["fire", "blue", "green", "purple", "rainbow"],
	"rear": ["none", "pennant"],
}
var game: Node
var fails := 0


func ok(what: String, cond: bool, extra := "") -> void:
	if not cond:
		fails += 1
	print("[shop] %s %s %s" % ["OK  " if cond else "FAIL", what, extra])


func run() -> void:
	Profile.persist = false
	Profile.owned = []
	Profile.granted = []
	Profile.set_look({"color": "ff8a3d"})
	_list()
	await _buying()
	_earning()
	_saving()
	_translation()
	print("[shop] DONE fails=%d" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _list() -> void:
	var shown: Array = []
	for t in game.shop.TABS:
		shown += t[1].map(func(s): return s[1])
	var bad: Array = []
	for item in Items.ITEMS:
		var key: String = item.get_slice("/", 0)
		var id: String = item.get_slice("/", 1)
		var all: Array = Items.list(key).map(func(e): return e[0])
		if not all.has(id) or all[0] == id or not Profile.is_unlocked(id) or not shown.has(key) or RELEASED.get(key, []).has(id) or int(Items.ITEMS[item]) <= 0:
			bad.append(item)
	ok("всё в списке существует, видно в магазине, не заперто уровнем и не было бесплатным в 0.21.3", bad.is_empty(), str(bad))
	var poor: Array = []
	var free := 0
	for key in Look.SLOTS.keys() + ["skin", "emblem", "exhaust"]:
		var n: int = Items.list(key).filter(func(e): return Profile.owns(key + "/" + e[0])).size()
		free += n
		if n < 3:
			poor.append(key)
	var total: int = Items.ITEMS.values().reduce(func(a, b): return a + b)
	ok("в каждом разделе остаётся хотя бы три бесплатных варианта", poor.is_empty(), "%s; бесплатных %d, в магазине %d на %d жетонов" % [poor, free, Items.ITEMS.size(), total])


func _buying() -> void:
	var s: Node = game.shop
	Profile.tokens = 250
	s.open("pal/cat")
	ok("открылся нужный отдел с деталью", s.panel.visible and s.chosen == "pal/cat" and s._tiles.has("pal/cat") and not game.menu_panel.visible)
	ok("примерка не меняет профиль", s._preview.look["cos"]["pal"] == "cat" and Profile.cos["pal"] == "none")
	s._buy.pressed.emit()
	ok("куплено и надето", Profile.owned == ["pal/cat"] and Profile.tokens == 50 and Profile.cos["pal"] == "cat" and s._buy.disabled)
	s._on_buy()
	ok("второй раз не списывается", Profile.owned == ["pal/cat"] and Profile.tokens == 50)
	s._select("pal/ufo")
	ok("на дорогое не хватает: кнопка не нажимается", s._buy.disabled and not Profile.buy("pal/ufo") and Profile.tokens == 50)
	s._on_buy()
	ok("в обход кнопки тоже не купить и не надеть", Profile.cos["pal"] == "cat" and Profile.tokens == 50)
	Profile.granted = ["pal/ufo"]
	s._select("pal/ufo")
	ok("выданное извне можно надеть бесплатно", not s._buy.disabled)
	s._on_buy()
	ok("и оно не попадает в купленное", Profile.cos["pal"] == "ufo" and Profile.owned == ["pal/cat"] and Profile.tokens == 50)
	Profile.granted = []
	Profile.set_look({"color": "ff8a3d", "skin": "web", "cos": {"pal": "ufo", "deco": "ears", "body": "hover", "emblem": "radiation"}})
	ok("некупленное снимается, остальное остаётся", Profile.skin == "plain" and Profile.cos["pal"] == "none" and Profile.cos["body"] == "std" and Profile.cos["emblem"] == "none" and Profile.cos["deco"] == "ears")
	Profile.tokens = 100
	s._select("emblem/radiation")
	s._on_buy()
	ok("купленная эмблема не спрятана под украшением", Profile.cos["emblem"] == "radiation" and Profile.cos["deco"] == "none")
	s.close()
	ok("назад в меню", game.menu_panel.visible and not s.panel.visible)
	# из гаража: нажатие на некупленное ведёт в магазин, а не надевает
	game.garage.tab = game.GarageScript.TABS.map(func(t): return t[0]).find("Украшения")
	game.garage.open()
	var tile: Button
	for b in game.garage_rows.find_children("*", "Button", true, false):
		if b.get("_id") == "ufo":
			tile = b
	tile.pressed.emit()
	ok("из гаража в магазин", s.panel.visible and s.chosen == "pal/ufo" and Profile.cos["pal"] == "none" and not game.garage_panel.visible)
	s.close()
	ok("и обратно в гараж", game.garage_panel.visible and not game.menu_panel.visible)
	await get_tree().process_frame
	game.garage_panel.visible = false
	game.menu_panel.visible = true
	var worn: Array = []
	for i in 300:
		var r: Dictionary = Look.random_look()
		for key in r["cos"]:
			if not Profile.owns("%s/%s" % [key, r["cos"][key]]):
				worn.append(key)
		if not Profile.owns("skin/" + r["skin"]):
			worn.append("skin")
	ok("случайный вид — только из своего", worn.is_empty(), str(worn))


func _earning() -> void:
	ok("за матч не больше, чем за время", Items.for_match(2200, 600.0) == 80 and Items.for_match(45, 600.0) == 45 and Items.for_match(45, 2.0) == 0 and Items.for_match(-5, 600.0) == 0)
	Profile.tokens = 0
	game.shop.play_s = 600.0
	ok("награда начислена, продолжение считает новое время", game.shop.match_tokens(500) == 80 and game.shop.match_tokens(500) == 0 and Profile.tokens == 80)
	var P: Node = game.progress
	Profile.quest_day = P.today()
	Profile.achievements = P.ACHIEVEMENTS.map(func(a): return a[0])
	Profile.quests = [{"id": "q_win", "progress": 0, "done": false}, {"id": "q_goal", "progress": 0, "done": false}, {"id": "q_hill", "progress": 0, "done": false}]
	P.event("win")
	P.event("win")
	ok("задание дня платит один раз", Profile.tokens == 150, str(Profile.tokens))
	Profile.achievements.erase("a_win1")
	P._check_achievements()
	ok("достижение платит", Profile.tokens == 150 + P.ACH_XP, str(Profile.tokens))


## Настоящий файл профиля сохраняется, проверяется и возвращается как был.
func _saving() -> void:
	var had := FileAccess.file_exists(Profile.PATH)
	var bytes := FileAccess.get_file_as_bytes(Profile.PATH) if had else PackedByteArray()
	Profile.owned = ["pal/cat"]
	Profile.tokens = 77
	Profile.set_look({"color": "ff8a3d", "cos": {"pal": "cat"}})
	Profile.persist = true
	Profile.save()
	Profile.persist = false
	var p: Node = load("res://scripts/profile.gd").new()
	p.persist = false
	p._ready()
	ok("покупки и жетоны переживают перезапуск", p.owned == ["pal/cat"] and p.tokens == 77 and p.cos["pal"] == "cat")
	var cfg := ConfigFile.new()
	cfg.load(Profile.PATH)
	cfg.erase_section("shop")
	for c in [[0, 100], [340, 440], [50000, 1000]]:
		cfg.set_value("p", "xp", c[0])
		cfg.save(Profile.PATH)
		var old: Node = load("res://scripts/profile.gd").new()
		old.persist = false
		old._ready()
		ok("профиль до магазина с опытом %d получает %d" % c, old.tokens == c[1] and old.owned.is_empty() and old.cos["pal"] == "none", str(old.tokens))
		old.free()
	p.free()
	if had:
		var f := FileAccess.open(Profile.PATH, FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
	else:
		DirAccess.remove_absolute(Profile.PATH)


func _translation() -> void:
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/en.json"))
	var need: Array = []
	for t in game.shop.TABS:
		need.append(t[0])
		need += t[1].map(func(s): return s[0])
	for f in ["shop.gd", "progress.gd"]:
		var re := RegEx.create_from_string("(?:text = |tr\\()\"([^\"]*[а-яё][^\"]*)\"")
		for m in re.search_all(FileAccess.get_file_as_string("res://scripts/" + f)):
			need.append(m.get_string(1).c_unescape())
	need += ["Уже на танке", "Надеть", " · жетоны: +%d"]
	var miss: Array = need.filter(func(x): return not en.has(x))
	ok("магазин переведён на английский", miss.is_empty(), str(miss))
