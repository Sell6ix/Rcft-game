extends Node
## Локальный профиль: ник, цвет, раскраска, опыт и открытые карточки/классы/раскраски.
## Хранится в user://profile.cfg.

const PATH := "user://profile.cfg"
const XP_PER_LEVEL := 100
const COLORS := ["ff8a3d", "3dd6ff", "a3ff6b", "ff5ad1", "ffe066", "c9a0ff", "ff6b6b", "9ad0c2", "f2f2f2", "4a7bff"]
## что открывается на каком уровне профиля
# Карточки открыты все сразу (Иван: «одни и те же попадаются»); уровень открывает классы и раскраски.
const UNLOCKS := {
	2: ["camo"],
	3: ["cls_mortar"],
	4: ["digital", "cls_buckshot"],
	6: ["cls_hive", "flame"],
	7: ["cls_phantom"],
	8: ["gold"],
}
const SKINS := [
	{"id": "plain", "name": "Обычная"},
	{"id": "stripes", "name": "Полосы"},
	{"id": "camo", "name": "Камуфляж"},
	{"id": "digital", "name": "Пиксели"},
	{"id": "flame", "name": "Пламя"},
	{"id": "gold", "name": "Золото"},
]

var nickname := ""
var color := "ff8a3d"
var skin := "plain"
var xp := 0
var gfx_style := "cartoon"   # cartoon | pixel | classic
var music_on := true
# настройки
var vol_master := 0.9
var vol_music := 0.7
var vol_sfx := 0.9
var binds: Dictionary = {}       # действие -> physical_keycode основной клавиши
var hints_on := true
var hints_seen: Array = []       # режимы, для которых уже показали подсказку
# задания, достижения, статистика
var stats: Dictionary = {}       # счётчики за всё время (матчи, победы, уничтожено, флаги…)
var achievements: Array = []     # id полученных достижений
var quests: Array = []           # задания дня: [{id, goal, progress, done}]
var quest_day := ""
var reroll_day := ""
var persist := true


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		nickname = cfg.get_value("p", "nickname", "")
		color = cfg.get_value("p", "color", color)
		skin = cfg.get_value("p", "skin", skin)
		xp = cfg.get_value("p", "xp", 0)
		gfx_style = cfg.get_value("p", "gfx_style", gfx_style)
		music_on = cfg.get_value("p", "music_on", music_on)
		vol_master = cfg.get_value("s", "vol_master", vol_master)
		vol_music = cfg.get_value("s", "vol_music", vol_music)
		vol_sfx = cfg.get_value("s", "vol_sfx", vol_sfx)
		binds = cfg.get_value("s", "binds", {})
		hints_on = cfg.get_value("s", "hints_on", true)
		hints_seen = cfg.get_value("s", "hints_seen", [])
		stats = cfg.get_value("q", "stats", {})
		achievements = cfg.get_value("q", "achievements", [])
		quests = cfg.get_value("q", "quests", [])
		quest_day = cfg.get_value("q", "quest_day", "")
		reroll_day = cfg.get_value("q", "reroll_day", "")
	if nickname == "":
		nickname = Net.steam_name() if Net.steam_name() != "" else "Танкист %d" % (randi() % 900 + 100)
		save()


func save() -> void:
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("p", "nickname", nickname)
	cfg.set_value("p", "color", color)
	cfg.set_value("p", "skin", skin)
	cfg.set_value("p", "xp", xp)
	cfg.set_value("p", "gfx_style", gfx_style)
	cfg.set_value("p", "music_on", music_on)
	cfg.set_value("s", "vol_master", vol_master)
	cfg.set_value("s", "vol_music", vol_music)
	cfg.set_value("s", "vol_sfx", vol_sfx)
	cfg.set_value("s", "binds", binds)
	cfg.set_value("s", "hints_on", hints_on)
	cfg.set_value("s", "hints_seen", hints_seen)
	cfg.set_value("q", "stats", stats)
	cfg.set_value("q", "achievements", achievements)
	cfg.set_value("q", "quests", quests)
	cfg.set_value("q", "quest_day", quest_day)
	cfg.set_value("q", "reroll_day", reroll_day)
	cfg.save(PATH)


func level() -> int:
	return 1 + xp / XP_PER_LEVEL


func is_unlocked(id: String) -> bool:
	for lvl in UNLOCKS:
		if UNLOCKS[lvl].has(id):
			return level() >= lvl
	return true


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
			return "раскраска «%s»" % s["name"]
	var c: Dictionary = Cards.get_card(id)
	if c.is_empty():
		return id
	return ("класс «%s»" if id.begins_with("cls_") else "карточка «%s»") % c["name"]


## Что отправляем хосту при входе в игру.
func public_info() -> Dictionary:
	return {"name": nickname, "color": color, "skin": skin, "cards": card_pool(), "classes": class_pool()}
