extends Node
## Статистика полного матча «Полигона» (только для разработки): `-- --autotest-poly --poly-len=600 --poly-record`.
## Своих способов играть нет: боты прокачиваются и берут классы как в обычном матче, танк игрока качается наугад (новичок).
## `--poly-force=ram,phantom` — эти сборки есть в каждом матче.
## Строки: [ptank] сборка место уровень убийств смертей урон_тараном урон_прочий;
## [pram] сборка уровень уровень_жертвы урон доля_здоровья_жертвы умер; [pkill] сборка уровень уровень_жертвы секунд_от_первого_попадания доля_тарана здоровье_жертвы.

const CHAIN := 4.0      # пауза без урона от этого врага, после которой бой считается новым
var game: Node
var clock := 0.0
var dealt: Dictionary = {}    # id -> [тараном, прочее]
var deaths: Dictionary = {}
var chains: Dictionary = {}   # "кто>кого" -> [начало, последнее, тараном, всего]
var done := false


func build(id: int) -> String:
	return game.arena.poly._bot_builds.get(id, "новичок")


func on_hit(id: int, victim: int, dmg: float, ram: bool, died: bool) -> void:
	if id == victim or not game.arena.poly.total.has(id) or dmg <= 0.0:
		return
	if not dealt.has(id):
		dealt[id] = [0.0, 0.0]
	dealt[id][0 if ram else 1] += dmg
	var key := "%d>%d" % [id, victim]
	var c: Array = chains.get(key, [clock, clock, 0.0, 0.0])
	if clock - float(c[1]) > CHAIN:
		c = [clock, clock, 0.0, 0.0]
	c[1] = clock
	c[2] += dmg if ram else 0.0
	c[3] += dmg
	chains[key] = c
	var lv: Dictionary = game.arena.level
	var full := float(game.tanks[victim].st["max_hp"])
	if ram:
		print("[pram] %s %d %d %.0f %.2f %d" % [build(id), lv.get(id, 1), lv.get(victim, 1), dmg, dmg / full, int(died)])
	if died:
		deaths[victim] = int(deaths.get(victim, 0)) + 1
		print("[pkill] %s %d %d %.2f %.2f %.0f %s" % [build(id), lv.get(id, 1), lv.get(victim, 1), clock - float(c[0]), c[2] / c[3], full, build(victim)])
		for k in chains.keys():
			if k.ends_with(">%d" % victim):
				chains.erase(k)


func _physics_process(delta: float) -> void:
	var a: Node = game.arena
	if game.phase != game.Phase.FIGHT or not a.active:
		return
	clock += delta
	if done or a.time_left > 1.0:
		return
	done = true
	var place := 0
	for id in a.ranking():
		place += 1
		var d: Array = dealt.get(id, [0.0, 0.0])
		print("[ptank] %s %d %d %d %d %.0f %.0f" % [build(id), place, a.level.get(id, 1), a.kills.get(id, 0), deaths.get(id, 0), d[0], d[1]])
