extends Node

## Версия игры: у всех игроков в лобби должна совпадать (иначе хост не пустит).
## Повышать при каждой новой сборке: X.Y.Z — Y для новых режимов/механик, Z для правок.
const GAME_VERSION := "0.29.0"
const ANDROID_BUILD := 10            # номер пробной сборки для телефона; вместе с version/code в export_presets.cfg
const BUILD_DATE := "01.01.2027"
var sent_version := GAME_VERSION   # отладка: --fake-version=X


## На Steam Deck экран 7 дюймов: интерфейс боя по умолчанию крупнее (Steam ставит эту переменную сам).
static func default_ui_scale() -> float:
	if on_phone():
		return 1.1
	return 1.2 if OS.get_environment("SteamDeck") == "1" else 1.0


## Телефон: первый запуск — с упрощёнными эффектами и 60 кадрами, чтобы не грелся (меняется в настройках).
static func on_phone() -> bool:
	return OS.has_feature("mobile")


func version_text() -> String:
	return "v%s (%s)" % [GAME_VERSION, BUILD_DATE] + (" · Android, проба %d" % ANDROID_BUILD if on_phone() else "")

## Локальный профиль: ник, цвет, раскраска, опыт и открытые карточки/классы/раскраски.
## Хранится в user://profile.cfg.

const PATH := "user://profile.cfg"
const XP_PER_LEVEL := 100
const COLORS := ["ff8a3d", "3dd6ff", "a3ff6b", "ff5ad1", "ffe066", "c9a0ff", "ff6b6b", "9ad0c2", "f2f2f2", "4a7bff",
	"e0353f", "ffb020", "3fbf4f", "12b5a6", "8a4dff", "ffb3d1", "c98f5a", "b7c94a", "7fb2e6", "8f96a8"]
const ACCENTS := COLORS + ["1c1f26", "8a6a3a", "1f3a6e", "1f5a3a", "6e1f3a", "fff3c4"]
## что открывается на каком уровне профиля
# Карточки открыты все сразу (Иван: «одни и те же попадаются»); уровень открывает классы и раскраски.
const UNLOCKS := {
	2: ["camo"],
	4: ["digital", "cls_buckshot"],
	3: ["cls_mortar", "tiger"],
	5: ["hex", "skull"],
	6: ["cls_hive", "flame", "rainbow"],
	7: ["cls_phantom", "arctic"],
	8: ["gold"],
	10: ["crown", "wing"],
}
const SKINS := [
	{"id": "plain", "name": "Обычная"},
	{"id": "stripes", "name": "Полосы"},
	{"id": "camo", "name": "Камуфляж"},
	{"id": "digital", "name": "Пиксели"},
	{"id": "flame", "name": "Пламя"},
	{"id": "gold", "name": "Золото"},
	{"id": "tiger", "name": "Тигр"},
	{"id": "hex", "name": "Соты"},
	{"id": "checker", "name": "Шахматка"},
	{"id": "zigzag", "name": "Молнии"},
	{"id": "dots", "name": "Горох"},
	{"id": "arctic", "name": "Арктика"},
	{"id": "racing", "name": "Гоночная"},
	{"id": "split", "name": "Пополам"},
	{"id": "plaid", "name": "Клетка"},
	{"id": "scales", "name": "Чешуя"},
	{"id": "waves", "name": "Волны"},
	{"id": "tris", "name": "Треугольники"},
	{"id": "stars", "name": "Звёзды"},
	{"id": "hearts", "name": "Сердечки"},
	{"id": "web", "name": "Паутина"},
	{"id": "dazzle", "name": "Осколки"},
	{"id": "topo", "name": "Карта высот"},
	{"id": "circuit", "name": "Микросхема"},
	{"id": "cow", "name": "Корова"},
	{"id": "leopard", "name": "Леопард"},
	{"id": "splash", "name": "Брызги"},
	{"id": "gradient", "name": "Переход"},
	{"id": "lightning", "name": "Разряд"},
	{"id": "brick", "name": "Кирпич"},
]
## Эмблема на башне, цвет выхлопа, вымпел — рисуются вторым цветом.
const EMBLEMS := [["none", "Нет"], ["star", "Звезда"], ["bolt", "Молния"], ["heart", "Сердце"], ["skull", "Череп"],
	["crown", "Корона"], ["paw", "Лапа"], ["target", "Мишень"], ["wing", "Крылья"],
	["moon", "Луна"], ["radiation", "Радиация"], ["diamond", "Алмаз"], ["smile", "Смайлик"], ["clover", "Клевер"], ["chevron", "Шевроны"], ["own", "Свой рисунок"]]
const EXHAUSTS := [["fire", "Огонь"], ["blue", "Плазма"], ["green", "Кислота"], ["purple", "Фиолет"], ["rainbow", "Радуга"], ["pink", "Розовый"], ["white", "Пар"], ["smoke", "Копоть"]]
const LOOK_SLOTS := 3
const Look := preload("res://scripts/look.gd")
const ShopItems := preload("res://scripts/shop_items.gd")

var nickname := ""
var color := "ff8a3d"
var skin := "plain"
var cos: Dictionary = {}    # второй и третий цвет, детали, наклейки, эффекты — ключи см. look.gd
var looks: Array = []        # комплекты гаража: [{color, skin, cos}], текущий обновляется при сохранении
var look_slot := 0
var xp := 0
var tokens := ShopItems.START   # жетоны магазина
var owned: Array = []          # купленное: «ключ/деталь» из shop_items.gd
var granted: Array = []        # выдано извне (например, дополнение Steam); в файл не пишется
var gfx_style := "pop"       # pop | comic | table | cartoon | pixel | neon | classic
var music_on := true
# настройки
var vol_master := 0.9
var vol_music := 0.7
var vol_sfx := 0.9
var binds: Dictionary = {}       # действие -> physical_keycode основной клавиши
var hints_on := true
var tutorial_done := false
var design_offered := false   # при первом входе спросили, какой дизайн нравится
var last_mode := 0           # режим большой кнопки «В бой!»
var mutator_on := false    # включают сами: иначе огонь или ракеты без карточек кажутся ошибкой
var rules := {"wins": {}, "fights": {}, "start": {}, "time": {}, "waves": {}, "acts": {}, "danger": {}, "laps": {}, "tracks": {}, "pts": {}, "turn": {}, "picks": {}, "zone": {}, "hp": {}, "off": []}   # свои правила в лобби, см. rules.gd
var lang := "ru"            # ru | en
var fps_cap := 0            # 0 — без ограничения
var vsync := true
var fx_low := false         # упрощённые эффекты (для слабых ПК)
var shake_on := true
var show_fps := false
var emotes_on := true       # показывать фразы и смайлики других игроков
var stick_k := 1.0          # телефон: размер стиков
var vibro_on := true        # телефон: вибрация кнопок
var stick_float := true     # телефон: стик появляется под пальцем (иначе стоит на месте)
var aim_auto := true        # телефон: справа кнопка огня, танк целится сам (иначе стик прицела)
var direct_on := true       # игра по коду: соединяться с игроками напрямую (меньше задержка)
var colorblind := false     # режим для дальтоников: палитра Окабэ–Ито + значки-фигуры над танками
var ui_scale := 1.0         # размер игрового интерфейса (HUD, ники над танками), 0.8–1.3
var rating := 1000.0        # рейтинг Эло (матчи против живых игроков)
var friends: Dictionary = {} # ник → {rt, m, w, k, lv, seen, together, beat, lost}      # мутатор недели в своих матчах   # обучение пройдено или пропущено
var hints_seen: Array = []       # режимы, для которых уже показали подсказку
# задания, достижения, статистика
var stats: Dictionary = {}       # счётчики за всё время (матчи, победы, уничтожено, флаги…)
var achievements: Array = []     # id полученных достижений
var quests: Array = []           # задания дня: [{id, goal, progress, done}]
var quest_day := ""
var reroll_day := ""
var persist := true
var bot_lv := {}               # сложность ботов «авто»: режим -> {lv, run}, см. progress.gd
var tour := {}                 # настройки турнира, см. tournament.gd
var roulette := {}             # настройки рулетки режимов, там же
var fav_modes: Array = []       # любимые режимы (номера main.MENU_MODES), в порядке добавления
var race_best: Dictionary = {}   # «Гонки» на время: трасса → {t, s, sig, g, v}; g — сжатый призрак (~1–3 КБ)
var uid := ""                  # тайная метка: по ней хост узнаёт вернувшегося в матч (другим игрокам не показываем)
var last_result: Dictionary = {}  # последний засчитанный матч: {id, xp} — продолжение не считается вторым матчем
var last_match: Dictionary = {}   # куда вернуться после обрыва (см. rejoin.gd)
var link_exe := ""                # Windows: какой Rcft.exe открывает ссылки rcft:// (см. invite.gd)


func _ready() -> void:
	if on_phone():
		fps_cap = 60
		fx_low = true
		ui_scale = default_ui_scale()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		nickname = cfg.get_value("p", "nickname", "")
		color = cfg.get_value("p", "color", color)
		skin = cfg.get_value("p", "skin", skin)
		# до 0.23.0 второй цвет, эмблема, выхлоп и вымпел лежали отдельно
		cos = cfg.get_value("p", "cos", {"accent": cfg.get_value("p", "accent", ""), "emblem": cfg.get_value("p", "emblem", "none"),
			"exhaust": cfg.get_value("p", "exhaust", "fire"), "rear": "pennant" if cfg.get_value("p", "pennant", false) else "none"})
		looks = cfg.get_value("p", "looks", [])
		look_slot = clampi(int(cfg.get_value("p", "look_slot", 0)), 0, LOOK_SLOTS - 1)
		xp = cfg.get_value("p", "xp", 0)
		tokens = maxi(0, int(cfg.get_value("shop", "tokens", ShopItems.START + mini(xp, ShopItems.OLD_XP_MAX))))
		owned = cfg.get_value("shop", "owned", [])
		# «Сочная» стала основной: один раз включаем её всем, дальше уважаем выбор из настроек
		if cfg.get_value("p", "pop_offered", false):
			gfx_style = cfg.get_value("p", "gfx_style", gfx_style)
		design_offered = cfg.get_value("p", "design_offered", false)
		last_mode = int(cfg.get_value("p", "last_mode", 0))
		music_on = cfg.get_value("p", "music_on", music_on)
		vol_master = cfg.get_value("s", "vol_master", vol_master)
		vol_music = cfg.get_value("s", "vol_music", vol_music)
		vol_sfx = cfg.get_value("s", "vol_sfx", vol_sfx)
		binds = cfg.get_value("s", "binds", {})
		hints_on = cfg.get_value("s", "hints_on", true)
		tutorial_done = cfg.get_value("s", "tutorial_done", false)
		mutator_on = cfg.get_value("s", "mutator_opt", false)   # старый ключ mutator_on был включён у всех сам по себе
		rules = load("res://scripts/rules.gd").clean(cfg.get_value("s", "rules", {}))
		lang = str(cfg.get_value("s", "lang", "ru"))
		fps_cap = int(cfg.get_value("s", "fps_cap", fps_cap))
		vsync = bool(cfg.get_value("s", "vsync", true))
		fx_low = bool(cfg.get_value("s", "fx_low", fx_low))
		shake_on = bool(cfg.get_value("s", "shake_on", true))
		show_fps = bool(cfg.get_value("s", "show_fps", false))
		emotes_on = bool(cfg.get_value("s", "emotes_on", true))
		stick_k = clampf(float(cfg.get_value("s", "stick_k", 1.0)), 0.8, 1.4)
		vibro_on = bool(cfg.get_value("s", "vibro_on", true))
		stick_float = bool(cfg.get_value("s", "stick_float", true))
		aim_auto = bool(cfg.get_value("s", "aim_auto", true))
		direct_on = bool(cfg.get_value("s", "direct_on", true))
		colorblind = bool(cfg.get_value("s", "colorblind", false))
		ui_scale = clampf(float(cfg.get_value("s", "ui_scale", default_ui_scale())), 0.8, 1.3)
		rating = float(cfg.get_value("s", "rating", 1000.0))
		friends = cfg.get_value("s", "friends", {})
		hints_seen = cfg.get_value("s", "hints_seen", [])
		stats = cfg.get_value("q", "stats", {})
		achievements = cfg.get_value("q", "achievements", [])
		quests = cfg.get_value("q", "quests", [])
		quest_day = cfg.get_value("q", "quest_day", "")
		reroll_day = cfg.get_value("q", "reroll_day", "")
		bot_lv = cfg.get_value("q", "bot_lv", {})
		tour = load("res://scripts/tournament.gd").clean_cfg(cfg.get_value("s", "tour", {}))
		roulette = load("res://scripts/tournament.gd").clean_cfg(cfg.get_value("s", "roulette", {}), true)
		fav_modes = cfg.get_value("s", "fav_modes", [])   # чистит main: там известно, сколько режимов
		race_best = clean_race_best(cfg.get_value("s", "race_best", {}))
		uid = str(cfg.get_value("n", "uid", ""))
		last_result = cfg.get_value("n", "last_result", {})
		last_match = cfg.get_value("n", "last_match", {})
		link_exe = str(cfg.get_value("n", "link_exe", ""))
	cos = Look.clean(cos)
	_strip_unowned()
	if uid == "":
		uid = Crypto.new().generate_random_bytes(16).hex_encode()
		if nickname != "":
			save()
	if nickname == "":
		nickname = Net.steam_name() if Net.steam_name() != "" else tr("Танкист %d") % (randi() % 900 + 100)
		save()
	setup_lang()


## Языки: русский (исходный) и английский (lang/en.json: русская строка → английская).
## Надписи на кнопках и метках переводятся сами, строки с %d — через tr().
func setup_lang() -> void:
	var f := FileAccess.open("res://lang/en.json", FileAccess.READ)
	if f:
		var data = JSON.parse_string(f.get_as_text())
		if typeof(data) == TYPE_DICTIONARY:
			var t := Translation.new()
			t.locale = "en"
			for k in data:
				t.add_message(k, str(data[k]))
			TranslationServer.add_translation(t)
	var use := lang
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			use = a.substr(7)   # отладка: не сохраняется в профиль
	TranslationServer.set_locale("en" if use == "en" else "ru")


func save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("p", "nickname", nickname)
	cfg.set_value("p", "color", color)
	cfg.set_value("p", "skin", skin)
	_store_look()
	cfg.set_value("p", "cos", cos)
	cfg.set_value("p", "looks", looks)
	cfg.set_value("p", "look_slot", look_slot)
	cfg.set_value("p", "xp", xp)
	cfg.set_value("shop", "tokens", tokens)
	cfg.set_value("shop", "owned", owned)
	cfg.set_value("p", "gfx_style", gfx_style)
	cfg.set_value("p", "pop_offered", true)
	cfg.set_value("p", "design_offered", design_offered)
	cfg.set_value("p", "last_mode", last_mode)
	cfg.set_value("p", "music_on", music_on)
	cfg.set_value("s", "vol_master", vol_master)
	cfg.set_value("s", "vol_music", vol_music)
	cfg.set_value("s", "vol_sfx", vol_sfx)
	cfg.set_value("s", "binds", binds)
	cfg.set_value("s", "hints_on", hints_on)
	cfg.set_value("s", "tutorial_done", tutorial_done)
	cfg.set_value("s", "mutator_opt", mutator_on)
	cfg.set_value("s", "rules", rules)
	cfg.set_value("s", "tour", tour)
	cfg.set_value("s", "roulette", roulette)
	cfg.set_value("s", "fav_modes", fav_modes)
	cfg.set_value("s", "race_best", race_best)
	for k in ["lang", "fps_cap", "vsync", "fx_low", "shake_on", "show_fps", "emotes_on", "colorblind", "ui_scale", "stick_k", "vibro_on", "stick_float", "aim_auto", "direct_on"]:
		cfg.set_value("s", k, get(k))
	cfg.set_value("s", "rating", rating)
	cfg.set_value("s", "friends", friends)
	cfg.set_value("s", "hints_seen", hints_seen)
	cfg.set_value("q", "stats", stats)
	cfg.set_value("q", "achievements", achievements)
	cfg.set_value("q", "quests", quests)
	cfg.set_value("q", "quest_day", quest_day)
	cfg.set_value("q", "reroll_day", reroll_day)
	cfg.set_value("q", "bot_lv", bot_lv)
	cfg.set_value("n", "uid", uid)
	cfg.set_value("n", "last_match", last_match)
	cfg.set_value("n", "link_exe", link_exe)
	cfg.set_value("n", "last_result", last_result)
	cfg.save(PATH)


func level() -> int:
	return 1 + xp / XP_PER_LEVEL


func is_unlocked(id: String) -> bool:
	for lvl in UNLOCKS:
		if UNLOCKS[lvl].has(id):
			return level() >= lvl
	return true


## Деталь можно надеть: уровень открыт, и она бесплатная или куплена. id повторяются в разных разделах, поэтому нужен ключ.
func can_use(key: String, id: String) -> bool:
	return is_unlocked(id) and owns(key + "/" + id)


func owns(item: String) -> bool:
	return not ShopItems.ITEMS.has(item) or owned.has(item) or granted.has(item)


func buy(item: String) -> bool:
	if owns(item) or tokens < int(ShopItems.ITEMS[item]):
		return false
	tokens -= int(ShopItems.ITEMS[item])
	owned.append(item)
	save()
	return true


func wears(key: String, id: String) -> bool:
	return (skin if key == "skin" else str(cos[key])) == id


func wear(key: String, id: String) -> void:
	if key == "skin":
		skin = id
	else:
		cos[key] = id
	save()


## Текущий вид с одной заменённой деталью: {color, skin, cos}.
func look_with(key: String, id: String) -> Dictionary:
	var l := {"color": color, "skin": skin, "cos": cos.duplicate()}
	if key == "skin":
		l["skin"] = id
	else:
		l["cos"][key] = id
		if key == "emblem":
			l["cos"]["deco"] = "none"   # украшение закрыло бы эмблему
	return l


## Некупленное (правленый файл, комплект с чужими деталями) заменяется обычным.
func _strip_unowned() -> void:
	if not owns("skin/" + skin):
		skin = "plain"
	for key in cos:
		if not owns("%s/%s" % [key, cos[key]]):
			cos[key] = "none" if key == "emblem" else str(Look.SLOTS[key][0][0])


func unlock_level(id: String) -> int:
	for lvl in UNLOCKS:
		if UNLOCKS[lvl].has(id):
			return lvl
	return 1


func card_pool() -> Array:
	var out: Array = []
	for c in Cards.CARDS:
		if is_unlocked(c["id"]):
			out.append(c["id"])
	return out


func class_pool() -> Array:
	var out: Array = []
	for c in Cards.CLASSES:
		if is_unlocked(c["id"]):
			out.append(c["id"])
	return out


## Начисляет опыт за матч, возвращает список названий того, что открылось.
func add_xp(amount: int) -> Array:
	var before := level()
	xp += amount
	save()
	var opened: Array = []
	for lvl in range(before + 1, level() + 1):
		for id in UNLOCKS.get(lvl, []):
			opened.append(display_name(id))
	return opened


func display_name(id: String) -> String:
	for s in SKINS:
		if s["id"] == id:
			return tr("раскраска «%s»") % tr(s["name"])
	for e in EMBLEMS + EXHAUSTS:
		if e[0] == id:
			return "«%s»" % tr(e[1])
	var c: Dictionary = Cards.get_card(id)
	if c.is_empty():
		return id
	return (tr("класс «%s»") if id.begins_with("cls_") else tr("карточка «%s»")) % tr(str(c["name"]))


## Что отправляем хосту при входе в игру.
func public_info() -> Dictionary:
	return {"name": nickname, "color": color, "skin": skin, "cards": card_pool(), "classes": class_pool(), "ver": sent_version, "cos": cosmetics(),
		"rt": int(round(rating)), "st": {"m": int(stats.get("match", 0)), "w": int(stats.get("win", 0)), "k": int(stats.get("kill", 0)), "lv": level()}}


## Внешний вид для других игроков (передаётся в лобби).
func cosmetics() -> Dictionary:
	var c := cos.duplicate()
	if c["emblem"] != "own":
		c["own"] = ""   # не показан — незачем и отправлять
	return c


func _store_look() -> void:
	while looks.size() < LOOK_SLOTS:
		looks.append({})
	looks[look_slot] = {"color": color, "skin": skin, "cos": cos.duplicate()}


## Другой комплект; пустой начинается с текущего вида.
func use_look(i: int) -> void:
	_store_look()
	look_slot = i
	if not looks[i].is_empty():
		set_look(looks[i])
	save()


func set_look(l: Dictionary) -> void:
	color = str(l.get("color", color))
	skin = str(l.get("skin", skin))
	cos = Look.clean(l.get("cos", {}))
	_strip_unowned()


## Рекорды заезда на время из файла: только понятные записи, призрак не больше 64 КБ.
static func clean_race_best(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in raw:
		var r: Variant = raw[k]
		if typeof(r) != TYPE_DICTIONARY or not (typeof(r.get("t")) in [TYPE_FLOAT, TYPE_INT]) or float(r["t"]) <= 0.0:
			continue
		var g: String = str(r.get("g", ""))
		out[str(k)] = {"t": float(r["t"]), "s": (r.get("s", []) if typeof(r.get("s")) == TYPE_ARRAY else []), "sig": int(r.get("sig", 0)),
			"g": g if g.length() < 65536 else "", "v": int(r.get("v", 0))}
	return out
