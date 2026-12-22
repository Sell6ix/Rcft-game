extends Node
## Стенд «Полигона» (только для разработки): `-- --poly-lab=N[:сборка,сборка][:уровень]`.
## Два бота с готовыми сборками дерутся в чистом поле, каждый с каждым по N боёв.
## Печатает таблицу побед. `--lab-shard=I/N` — считать только часть пар, `--lab-class=pc_a+pc_b` —
## всем один и тот же набор классов (сравнить чистую прокачку).

const TIMEOUT := 60.0
## `--lab-stats`: вместо сборок ботов — чистые наборы прокачки (классы одни на всех из --lab-class).
const STAT_SETS := {
	"fire": [[5, 7], [6, 7], [3, 7], [4, 5]],
	"armor": [[1, 7], [0, 7], [5, 7], [6, 5]],
	"hpfire": [[1, 7], [5, 7], [6, 7], [0, 5]],
	"ram": [[2, 7], [7, 7], [1, 7], [0, 5]],
	"speed": [[7, 7], [5, 7], [6, 7], [3, 5]],
	"pierce": [[4, 7], [5, 7], [1, 7], [3, 5]],
	"poke": [[3, 7], [5, 7], [7, 7], [0, 5]],
	"even": [[0, 3], [1, 3], [2, 3], [3, 3], [4, 3], [5, 4], [6, 4], [7, 3]],
}

## сборка: [прокачка (реген, корпус, таран, скорость снаряда, пробитие, урон, перезарядка, ход), классы]
var builds: Dictionary = {}
var game: Node
var pairs: Array = []
var per := 20
var idx := 0
var played := 0
var wins := [0, 0]
var timeouts := 0
var length := 0.0
var clock := 0.0
var fighting := false
var level := 45


func start(n: int, only: Array, lvl: int) -> void:
	per = n
	level = lvl
	builds = game.arena.poly.BUILDS.duplicate(true)
	if OS.get_cmdline_user_args().has("--lab-stats"):
		builds = {}
		for k in STAT_SETS:
			builds[k] = [STAT_SETS[k], [], {"poke": 600.0, "speed": 420.0}.get(k, 300.0)]
	var shard := [0, 1]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lab-shard="):
			shard = Array(arg.substr(12).split("/")).map(func(v): return int(v))
		elif arg.begins_with("--lab-class="):
			for k in builds:
				builds[k][1] = Array(arg.substr(12).split("+", false))
	var names: Array = builds.keys().filter(func(k): return only.is_empty() or only.has(k))
	var all: Array = []
	for i in names.size():
		for j in range(i + 1, names.size()):
			all.append([names[i], names[j]])
	for i in all.size():
		if i % shard[1] == shard[0]:
			pairs.append(all[i])
	game.world.visible = false
	game.killcam.set_process(false)
	game.arena.poly.lab = self
	game.arena.host_start([1], "poly", 1)
	await get_tree().create_timer(0.5).timeout
	game.phase = game.Phase.FIGHT
	_next()


func _next() -> void:
	var arena: Node = game.arena
	arena.time_left = 9999.0
	arena._respawn_at.clear()
	for b in game.bullet_layer.get_children():
		b.queue_free()
	var ids: Array = [1, game.BOT_ID + 1]
	var ang := randf() * TAU
	for k in 2:
		var id: int = ids[k]
		var b: Array = builds[pairs[idx][k if played % 2 == 0 else 1 - k]]
		arena.level[id] = level
		arena.pending[id] = []
		arena.poly.total[id] = 5000
		arena.poly.classes[id] = b[1].duplicate()
		arena.poly.stat_lv[id] = arena.poly.fit_build(b[0], level)
		arena.poly._bot_builds[id] = pairs[idx][k if played % 2 == 0 else 1 - k]
		arena.poly.recompute(id)
		arena.rpc_arena_respawn(id, Vector2(2100, 1500) + Vector2.RIGHT.rotated(ang + PI * k) * 330.0, false)
		game.tanks[id].protect_left = 0.0
		game.tanks[id].stamina = 2.0
		if played == 0:
			var s: Dictionary = game.stats[id]
			var n := int(s["shots"])
			var mag := maxf(int(s["ammo"]) * float(s["cooldown"]), (int(s["ammo"]) - 1) * float(s["cooldown"]) + float(s["reload"]))
			print("[stat] %-9s hp %3d броня %.1f залп %d×%d пауза %.2f урон/с %3d пробой %.2f дальность %4d снаряд %4d ход %3d реген %.0f таран %d ваг %d×%.0f/с" % [arena.poly._bot_builds[id], s["max_hp"], s.get("armor", 0.0), n, s["damage"], s["cooldown"], n * float(s["damage"]) * int(s["ammo"]) / mag, s["armor_pierce"], arena.poly.shot_range(s), s["bullet_speed"], s["speed"], s["regen"], s["ram_dmg"], s["wagon_extra"], float(s["damage"]) * 0.4 * float(s["wagon_dmg"]) * float(s["wagon_rate"]) / 1.6])
	clock = 0.0
	fighting = true


func on_death(victim: int) -> void:
	if fighting:
		_done(1 if victim == 1 else 0)


func _physics_process(delta: float) -> void:
	if not fighting:
		return
	clock += delta
	if clock > TIMEOUT:
		timeouts += 1
		var a: Node2D = game.tanks[1]
		var b: Node2D = game.tanks[game.BOT_ID + 1]
		_done(0 if a.hp / float(a.st["max_hp"]) > b.hp / float(b.st["max_hp"]) else 1)


func _done(side: int) -> void:
	fighting = false
	length += clock
	wins[side if played % 2 == 0 else 1 - side] += 1
	played += 1
	if played >= per:
		print("[lab] %s %s %d %d %d %.1f" % [pairs[idx][0], pairs[idx][1], wins[0], wins[1], timeouts, length / per])
		idx += 1
		played = 0
		wins = [0, 0]
		timeouts = 0
		length = 0.0
		if idx >= pairs.size():
			print("[lab] DONE")
			get_tree().quit()
			return
	_next.call_deferred()
