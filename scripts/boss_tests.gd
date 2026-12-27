extends Node
## Проверки боссов (см. bosses.gd).
## --boss-test                 правила: фазы, щиты, оглушение, снимок для вернувшегося, уборка поля
## --boss-lab=КТО:tier:людей:боёв[:карта+карта]   боты против босса: сколько длится бой и кто побеждает
##     (быстро: --headless --fixed-fps 10)
## --boss-shots=КТО:стиль:папка   снимки приёмов для просмотра (нужен экран и --fixed-fps 60)

var game: Node
var boss: Node
var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("[boss-test] ОШИБКА: %s" % what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _start(kind: String, tier: int, humans: int, spawn := true) -> Array:
	boss = game.arena.boss
	Net.leave()
	game.names = {1: game.my_name()}
	game.profiles = {1: Profile.public_info()}
	game.arena.debug_start_wave = 0
	game.arena.host_start([1], "coop", humans - 1)
	game.phase = game.Phase.FIGHT
	game.arena._wave_pending = true   # волны сами не идут: на поле только босс
	await _frames(2)
	if not spawn:
		return []
	var ids: Array = boss.host_spawn(kind, tier, humans)
	await _frames(2)
	return ids


func _wait_act(id: int, acts: Array, sec: float) -> bool:
	for i in int(sec * 60):
		if boss.act(id) in acts:
			return true
		await get_tree().physics_frame
	return false


# ---------- Правила ----------

func run() -> void:
	game.autopilot = true
	for kind in game.arena.boss.KINDS:
		await _rules(kind)
	await _special()
	print("[boss-test] проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _rules(kind: String) -> void:
	game.debug_god = true
	var ids: Array = await _start(kind, 2, 2)
	ok(ids.size() == (2 if kind == "twins" else 1), kind + ": танков")
	var got := []
	var cb := func(k: String) -> void: got.append(k)
	boss.defeated.connect(cb)
	for id in ids:
		ok(game.tanks.has(id) and game.teams[id] == 1 and boss.owns(id), kind + ": на поле")
		await _wait_act(id, [""], 4.0)
	var id: int = ids[0]
	var t: Node2D = game.tanks[id]
	# лёд, контузия и толчки босса не запирают
	game.rpc_status.rpc(id, 0.85, 3.0, 0.0, Vector2(5000, 0))
	ok(t.slow_amt <= boss.SLOW_MAX + 0.001, kind + ": замедление ограничено")
	ok(t.push.length() <= boss.PUSH_MAX + 1.0, kind + ": толчок ограничен")
	# огромный урон не проскакивает фазы, но бой кончается
	var seen := {}
	var spent := 0.0
	var f0: float = game._fx_clock
	while got.is_empty() and game._fx_clock - f0 < 240.0:
		for x in boss.info.keys():
			if game.tanks.has(x) and not game.tanks[x].dead:
				if ids.has(x):
					seen[int(boss.info[x]["phase"])] = true
				game.host_damage(x, 60.0, 1)
		await _frames(6)
	spent = game._fx_clock - f0
	ok(not got.is_empty(), kind + ": побеждён")
	ok(got.size() == 1 and got[0] == kind, kind + ": сигнал один раз (%s)" % [got])
	ok(seen.size() == 3, "%s: все фазы (%s)" % [kind, seen.keys()])
	ok(spent > 6.0, "%s: под градом урона держится %.1f с" % [kind, spent])
	print("[boss-test] %s: 600 урона в секунду — %.1f с" % [kind, spent])
	await _frames(90)
	ok(boss.marks.filter(func(m): return ids.has(int(m["own"]))).is_empty() and boss.beams.is_empty(), kind + ": предупреждения убраны")
	for x in boss.info:
		ok(not boss.info[x].has("own"), kind + ": помощники убраны")
	boss.defeated.disconnect(cb)


func _special() -> void:
	# Бульдозер: лоб держит, корма нет
	var ids: Array = await _start("dozer", 1, 1)
	var id: int = ids[0]
	var t: Node2D = game.tanks[id]
	var front: Vector2 = t.position + Vector2.RIGHT.rotated(t.rotation) * 80.0
	var back: Vector2 = t.position - Vector2.RIGHT.rotated(t.rotation) * 80.0
	ok(boss.blocks(id, front) and not boss.blocks(id, back), "бульдозер: лоб закрыт, корма открыта")
	boss.info[id]["phase"] = 2
	ok(not boss.blocks(id, front), "бульдозер: без отвала открыт")
	# Тесла: столбы
	ids = await _start("tesla", 1, 1)
	id = ids[0]
	for i in 600:
		if boss.shielded(id):
			break
		await get_tree().physics_frame
	ok(boss.shielded(id), "тесла: подняла столбы")
	var hp: float = game.tanks[id].hp
	ok(not game.host_damage(id, 50.0, 1) and game.tanks[id].hp == hp, "тесла: щит держит")
	for x in boss._minions(id, "pylon"):
		game.host_damage(x, 9999.0, 1)
	ok(not boss.shielded(id), "тесла: без столбов щита нет")
	ok(await _wait_act(id, ["stun"], 1.0), "тесла: оглушена")
	# Близнецы: упал один — второй держит; не добили — встаёт
	ids = await _start("twins", 1, 1)
	await _wait_act(ids[0], [""], 4.0)
	game.tanks[ids[0]].hp = 5.0
	game.host_damage(ids[0], 60.0, 1)
	ok(boss.act(ids[0]) == "down" and not game.tanks[ids[0]].dead, "близнецы: первый упал, не погиб")
	ok(not game.host_damage(ids[0], 60.0, 1), "близнецы: лежачего не бьют")
	ok(await _wait_act(ids[0], [""], boss.DOWN_TIME * 1.75 + 2.0), "близнецы: поднялся")
	ok(game.tanks[ids[0]].hp > 40.0, "близнецы: со здоровьем")
	# Мираж: двойник лопается, настоящий жив
	ids = await _start("mirage", 1, 1)
	for i in 900:
		if not boss._minions(ids[0], "mirage").is_empty():
			break
		await get_tree().physics_frame
	var fakes: Array = boss._minions(ids[0], "mirage")
	ok(fakes.size() == 2, "мираж: двойников два")
	if not fakes.is_empty():
		ok(absf(boss.hp_share(fakes[0], 0.0) - game.tanks[ids[0]].hp / game.tanks[ids[0]].st["max_hp"]) < 0.01, "мираж: полоска двойника как у настоящего")
		game.host_damage(fakes[0], 30.0, 1)
		ok(game.tanks[fakes[0]].dead and not game.tanks[ids[0]].dead, "мираж: двойник лопнул")
	# Бур под землёй недосягаем
	ids = await _start("drill", 1, 1)
	ok(await _wait_act(ids[0], ["under"], 12.0), "бур: ушёл под землю")
	ok(not game.host_damage(ids[0], 50.0, 1) and game.get_enemy_tank(1) == null, "бур: под землёй недосягаем")
	ok(await _wait_act(ids[0], ["stun"], 12.0), "бур: вылез и открыт")
	# новый матч начинается чистым
	await _start("drill", 1, 1, false)
	ok(boss.info.is_empty() and boss.marks.is_empty() and boss.link.is_empty(), "новый бой: поле чистое")
	# «Оборона»: боссы не повторяются, пока не пройдут все
	var kinds := {}
	boss._group_n = 0
	var first: String = boss.next_kind()
	kinds[first] = true
	for i in boss.KINDS.size() - 1:
		kinds[boss.next_kind()] = true
	ok(kinds.size() == boss.KINDS.size() and first in boss.FIRST, "оборона: все боссы без повторов")
	# названия и подсказки переведены
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/en.json"))
	for k in boss.KINDS:
		ok(en.has(boss.KINDS[k]["name"]) and en.has(boss.KINDS[k]["hint"]), "перевод: " + k)


# ---------- Замеры ----------

func lab(arg: String) -> void:
	var p := arg.split(":")
	var kinds: Array = Array(p[0].split(",")) if p[0] != "all" else game.arena.boss.KINDS.keys()
	var tier := int(p[1]) if p.size() > 1 else 1
	var hum := int(p[2]) if p.size() > 2 else 1
	var n := int(p[3]) if p.size() > 3 else 5
	var build: Array = Array(p[4].split("+")) if p.size() > 4 and p[4] != "" else []
	game.autopilot = true
	game.arena.boss.lab_dodge = true
	for kind in kinds:
		var times: Array = []
		var wins := 0
		var hurt := 0.0
		var lost_at: Array = []
		for i in n:
			var ids: Array = await _start(kind, tier, hum)
			var got := []
			var cb := func(k: String) -> void: got.append(k)
			boss.defeated.connect(cb)
			var team: Array = game.arena._coop_humans()
			for id in team:
				if build.is_empty():
					for c in tier * 5 - 1:
						var o: Array = Cards.random_options(1, game.arena.rng, game.cards_taken.get(id, []), game.card_pool_for(id))
						if not o.is_empty() and not str(o[0]).begins_with("cls_"):
							game.arena.rpc_arena_card.rpc(id, o[0])
				else:
					for c in build:
						game.arena.rpc_arena_card.rpc(id, c)
				game.arena.rpc_heal_full.rpc(id)
			var f0: float = game._fx_clock
			while got.is_empty() and game.arena.active and game._fx_clock - f0 < 240.0:
				await get_tree().physics_frame
			var dt: float = game._fx_clock - f0
			if not got.is_empty():
				wins += 1
				times.append(dt)
				for id in team:
					if game.tanks.has(id):
						hurt += 1.0 - maxf(0.0, game.tanks[id].hp) / float(game.tanks[id].st["max_hp"])
			else:
				var hp := 0.0
				var mx := 0.0
				for id in ids:
					if game.tanks.has(id):
						hp += maxf(0.0, game.tanks[id].hp)
						mx += float(game.tanks[id].st["max_hp"])
				lost_at.append("%d%%/%dс" % [int(100.0 * hp / maxf(1.0, mx)), int(dt)])
			boss.defeated.disconnect(cb)
		times.sort()
		print("[lab] %s tier=%d людей=%d побед %d/%d время %s потеря здоровья %.0f%% поражения %s" % [kind, tier, hum, wins, n,
			"%.0f–%.0f, середина %.0f с" % [times[0], times[-1], times[times.size() / 2]] if not times.is_empty() else "—", 100.0 * hurt / maxi(1, wins * hum), lost_at])
	get_tree().quit()


# ---------- Снимки ----------

const SHOTS := {
	"dozer": [["wind", 0.6], ["charge", 0.2], ["stun", 0.5]], "drill": [["under", 0.9], ["emerge", 0.7], ["stun", 0.4]],
	"tesla": [["beam", 2.4], ["stun", 0.5]], "twins": [["aim", 0.7], ["wind", 0.6], ["down", 1.0]], "mirage": [["", 1.6]],
	"brute": [["slam", 0.9]], "hive": [["", 2.0]], "fortress": [["spiral", 0.6], ["", 1.5]],
}


func shots(arg: String) -> void:
	var p := arg.split(":")
	Profile.gfx_style = p[1]
	Art.set_style(p[1])
	game.apply_graphics()
	game.autopilot = true
	game.debug_god = true
	var kind := p[0]
	RenderingServer.render_loop_enabled = false   # рисуем только сами снимки; поэтому нужен --fixed-fps 60
	var ids: Array = await _start(kind, 2, 1)
	for ph in 3:
		for s in SHOTS[kind]:
			var hit: int = 0
			if s[0] == "down" and ph == 2 and game.tanks.has(ids[0]):
				game.tanks[ids[0]].hp = 1.0
				game.host_damage(ids[0], 60.0, 1)
			for i in 900:
				if s[0] == "spiral" and ph < 2:
					break   # спираль бывает только в последней фазе
				for id in ids:
					if game.tanks.has(id) and boss.act(id) != "down":   # бот не должен добить босса раньше снимка
						game.tanks[id].hp = maxf(game.tanks[id].hp, float(game.tanks[id].st["max_hp"]) * (0.9 - 0.33 * ph))
					if boss.act(id) == s[0] and (kind != "mirage" or not boss._minions(id, "mirage").is_empty()):
						hit = id
				if hit != 0 or not boss.info.has(ids[0]):
					break
				await get_tree().physics_frame
			if hit != 0:
				await _frames(int(s[1] * 60))
				RenderingServer.render_loop_enabled = true
				await _frames(4)
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d_%s.png" % [p[2], kind, p[1], ph, s[0] if s[0] != "" else "go"])
				RenderingServer.render_loop_enabled = false
		var edge: int = ph + 1
		for i in 2000:
			var all := true
			for id in ids:
				if boss.info.has(id) and int(boss.info[id]["phase"]) < edge:
					all = false
					game.host_damage(id, 40.0, 1)
			if all or edge > 2:
				break
			await get_tree().physics_frame
			for x in boss._minions(ids[0], "pylon"):
				game.host_damage(x, 9999.0, 1)
	get_tree().quit()
