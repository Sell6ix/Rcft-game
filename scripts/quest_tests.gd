extends Node
## Проверка заданий и достижений (--quest-test): тройка дня собирается честно, события новых режимов
## засчитываются тому, кому нужно, и ровно один раз. Код выхода 1, если что-то не сошлось.

const MODES := ["", "coop", "trek", "siege", "poly", "football", "hill", "cannon", "race", "tour"]

var game: Node
var fails := 0
var checks := 0


func ok(name: String, cond: bool, note: String = "") -> void:
	checks += 1
	if not cond:
		fails += 1
	print("[quest] %s %s %s" % ["OK  " if cond else "FAIL", name, note])


func stat(kind: String) -> int:
	return int(Profile.stats.get(kind, 0))


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func fight() -> void:
	for i in 1200:
		if game.phase == game.Phase.FIGHT:
			return
		await get_tree().physics_frame


## Остальные танки не мешают: стоят без управления вдали от места проверки.
func freeze_others(keep: Array = []) -> void:
	for id in game.tanks:
		if not keep.has(id):
			game.tanks[id].set_physics_process(false)


func run() -> void:
	Profile.stats = {}
	Profile.achievements = []
	_lists()
	_rolls()
	_events()
	await _football()
	await _hill()
	await _race()
	await _cannon()
	_tournament()
	print("[quest] ИТОГ: проверок %d, ошибок %d" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _lists() -> void:
	var P: Node = game.progress
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/en.json"))
	var ids := {}
	var bad: Array = []
	var icons: Array = P.QUEST_ICONS.values()
	for q in P.QUESTS:
		ids[q[0]] = true
		if not en.has(q[1]) or not MODES.has(q[5]) or not P.QUEST_ICONS.has(q[5]):
			bad.append(q[0])
	for a in P.ACHIEVEMENTS:
		ids[a[0]] = true
		icons.append(a[5])
		if not en.has(a[1]) or not en.has(a[2]):
			bad.append(a[0])
	ok("у всех есть английский текст и режим", bad.is_empty(), str(bad))
	ok("id не повторяются", ids.size() == P.QUESTS.size() + P.ACHIEVEMENTS.size())
	var was: String = Art.style
	for st in ["cartoon", "pixel"]:
		Art.set_style(st)
		var no: Array = icons.filter(func(i): return Art.icon(i) == null)
		ok("картинки в стиле %s" % st, no.is_empty(), str(no))
	Art.set_style(was)
	ok("«Все режимы» достижимо", int(P.MODE_NAMES.size()) == 12 and P.MODE_NAMES.size() == game.MENU_MODES.size())


func _fair(list: Array) -> bool:
	var m: Array = list.map(func(q): return game.progress._quest_mode(q["id"]))
	return list.size() == 3 and m.has("") and m.all(func(x): return x == "" or m.count(x) == 1)


func _rolls() -> void:
	var P: Node = game.progress
	var bad := 0
	var seen := {}
	for i in 3000:
		var a: Array = P._roll(3, [])
		for q in a:
			seen[q["id"]] = true
		var keep: Array = a.slice(0, i % 3)
		var b: Array = keep + P._roll(3 - keep.size(), a.map(func(q): return q["id"]), keep)
		if not _fair(a) or not _fair(b) or b.slice(keep.size()).any(func(q): return a.any(func(o): return o["id"] == q["id"])):
			bad += 1
	ok("в тройке есть общее задание, режимы не повторяются", bad == 0, "плохих %d" % bad)
	ok("выпадают все задания", seen.size() == P.QUESTS.size())


func _events() -> void:
	var P: Node = game.progress
	Profile.quest_day = P.today()
	Profile.quests = [{"id": "q_goal", "progress": 0, "done": false}, {"id": "q_removed", "progress": 1, "done": false}, {"id": "q_win", "progress": 0, "done": false}]
	var xp: int = Profile.xp
	for i in 5:
		P.event("goal")
	ok("задание выполняется один раз", Profile.quests[0]["done"] and Profile.xp == xp + 60, "опыт +%d" % (Profile.xp - xp))
	P.open()
	P.panel.visible = false
	ok("неизвестное задание из другой версии не ломает окно", true)
	P.collect("cn_kinds", "ball")
	P.collect("cn_kinds", "ball")
	P.collect("cn_kinds", "mole")
	ok("коллекция считает разные", stat("cn_kinds") == 2)
	P.give(-5, "goal")
	P.give(777, "goal")
	ok("боту и вышедшему не достаётся", stat("goal") == 5)
	Profile.stats = {}


# ---------- Футбол ----------

func _kick(pos: Vector2, vel: Vector2) -> void:
	var f: Node2D = game.football
	f.bpos = pos
	f.bvel = vel


func _football() -> void:
	game._start_bot_football()
	await fight()
	freeze_others()
	var f: Node2D = game.football
	var me := 1
	var side: int = f.side_of(int(game.teams[me]))
	var foe: int = game.team_ids().filter(func(t): return t != int(game.teams[me]))[0]
	var foe_id: int = game.team_members(foe)[0]
	var own: Vector2 = f.goal_pos(side)
	var into := signf(own.x - f.WORLD.get_center().x)      # в сторону своих ворот
	for id in game.tanks:
		game.tanks[id].position = Vector2(f.WORLD.get_center().x + id % 7 * 5.0, 90.0)
	# мяч летит в мои ворота, я его отбиваю
	_kick(own - Vector2(into * 300.0, 0), Vector2(into * 600.0, 0))
	f._touched(foe_id, true)
	f._touched(me, false)
	f.bvel = Vector2(-into * 500.0, 0)
	await frames(45)
	ok("футбол: мяч отбит", stat("save") == 1, str(stat("save")))
	# коснулся, но мяч всё равно летит в ворота — это не спасение
	_kick(own - Vector2(into * 640.0, 0), Vector2(into * 560.0, 0))
	f._touched(foe_id, true)
	f._touched(me, false)
	await frames(33)
	ok("футбол: задел, но не отбил — не в счёт", stat("save") == 1)
	# мяч катится мимо ворот
	f._save = []
	_kick(own - Vector2(into * 300.0, 250), Vector2(into * 600.0, 0))
	f._touched(foe_id, true)
	f._touched(me, false)
	f.bvel = Vector2.ZERO
	await frames(45)
	ok("футбол: мяч мимо ворот — не в счёт", stat("save") == 1)
	# голы: выстрелом, корпусом, автогол соперника
	var their: Vector2 = f.goal_pos(1 - side)
	# [что, выстрел ли, кто, мяч при ударе на своей половине, всего голов, издалека, корпусом, подряд]
	for step in [["выстрелом издалека", true, me, true, 1, 1, 0, 1], ["корпусом", false, me, true, 2, 1, 1, 2], ["автогол соперника", true, foe_id, true, 2, 1, 1, 2], ["выстрелом вблизи", true, me, false, 3, 1, 1, 2]]:
		await fight()
		freeze_others()
		for id in game.tanks:
			game.tanks[id].position = Vector2(f.WORLD.get_center().x + id % 7 * 5.0, 90.0)
		_kick(their + Vector2(into * 60.0, 0), Vector2(-into * 700.0, 0))
		f._touched(step[2], step[1])
		if step[3]:
			f._touch_x = own.x - into * 300.0
		await frames(30)
		ok("футбол: гол, %s" % step[0], [stat("goal"), stat("goal_far"), stat("goal_push"), stat("best_goal_row")] == step.slice(4),
			"голов %d, издалека %d, корпусом %d, подряд %d" % [stat("goal"), stat("goal_far"), stat("goal_push"), stat("best_goal_row")])
		for i in 900:
			if game.phase != game.Phase.FIGHT and game.phase != game.Phase.ROUND_END:
				break
			await get_tree().physics_frame
	f.rpc_goal(1 - side, int(game.teams[me]), me)
	var row: int = f._row
	game.rules.match_id += 1
	f.rpc_goal(1 - side, int(game.teams[me]), me)
	ok("футбол: серия голов не переходит в новый матч", row == 2 and f._row == 1, "%d, %d" % [row, f._row])
	game._show_menu("")
	await frames(5)


# ---------- Царь горы ----------

func _hill() -> void:
	game._start_bot_hill()
	await fight()
	freeze_others()
	var hl: Node2D = game.hill
	var me := 1
	for id in game.tanks:
		game.tanks[id].protect_left = 0.0
		game.tanks[id].position = Vector2(120, 120 + absi(id) % 9 * 60) if id != me else hl.WORLD.get_center()
	await frames(60 * 4 + 5)
	ok("гора: очки идут в задание", stat("hill") == hl.pts(int(game.teams[me])) and stat("hill") >= 3, "%d из %d" % [stat("hill"), hl.pts(int(game.teams[me]))])
	ok("гора: держу подряд", stat("best_hold") in [3, 4], str(stat("best_hold")))
	var foe: int = game.tanks.keys().filter(func(i): return i != me)[0]
	game.tanks[foe].position = hl.WORLD.get_center() + Vector2(60, 0)
	var was := stat("hill")
	await frames(90)
	ok("гора: спорная гора очков не даёт", stat("hill") <= was + 1 and hl._my_hold == 0.0)
	game.host_damage(foe, 9999.0, me)
	await frames(3)
	ok("гора: сбил с горы", stat("hill_kill") == 1 and stat("kill") == 1, "%d %d" % [stat("hill_kill"), stat("kill")])
	var foe2: int = game.tanks.keys().filter(func(i): return i != me and i != foe)[0]
	game.host_damage(foe2, 9999.0, me)
	await frames(3)
	ok("гора: враг в стороне от горы — просто уничтожен", stat("hill_kill") == 1 and stat("kill") == 2)
	hl._my_pts = 0
	was = stat("hill")
	hl.rpc_hill(int(game.teams[me]), {int(game.teams[me]): 15})
	ok("гора: вернувшемуся в матч не засчитывают всё разом", stat("hill") <= was + 2)
	game._show_menu("")
	await frames(5)


# ---------- Гонки ----------

func _race() -> void:
	game.race_kind = 1   # заезды до побед: победа сразу на финише
	game._start_bot_race()
	await fight()
	freeze_others()
	var r: Node2D = game.race
	var me := 1
	var foe: int = game.tanks.keys().filter(func(i): return i != me)[0]
	ok("гонки: свой ключ режима", game.progress.mode_key() == "race")
	r._host_stun(foe, 1.0, me)
	r._host_stun(foe, 1.0, foe)
	game.tanks[foe].block_left = 5.0
	r._host_stun(foe, 1.0, me)
	ok("гонки: оглушение засчитано хозяину предмета, щит — нет", stat("race_hit") == 1, str(stat("race_hit")))
	# все ушли на последний круг, я — последним
	for id in game.tanks:
		if id != me:
			r.lap[id] = r.laps - 1
			r.next_cp[id] = 2
	r.lap[me] = r.laps - 2
	r.next_cp[me] = 0
	game.tanks[me].position = r.cp_pos(0)
	await frames(3)
	ok("гонки: последний на последнем круге", r._tail.get(me, false))
	r.lap[me] = r.laps - 1
	r.next_cp[me] = 0
	await frames(3)
	ok("гонки: победа из хвоста", stat("race_win") == 1 and stat("race_tail") == 1)
	# Гран-при: заезд засчитывается, когда доехали все или вышло время
	game._show_menu("")
	await frames(5)
	game.race_kind = 0
	game._start_bot_race()
	await fight()
	r._finished = [me]
	r._tail = {me: true}
	r._host_gp_end()
	ok("Гран-при: победа из хвоста", stat("race_win") == 2 and stat("race_tail") == 2, "%d %d" % [stat("race_win"), stat("race_tail")])
	game._show_menu("")
	await frames(5)


# ---------- Канонада ----------

func _cannon() -> void:
	game.cannon_salvo = false
	game._start_bot_cannon()
	await fight()
	var c: Node2D = game.cannon
	c.set_physics_process(false)
	var me := 1
	var foe: int = game.tanks.keys().filter(func(i): return i != me)[0]
	var ground: PackedInt32Array = c.h.duplicate()
	var flat := PackedInt32Array()
	flat.resize(c.Sim.N)
	flat.fill(600)
	c.h = flat
	game.tanks[me].put(300.0, 600.0)
	game.tanks[foe].put(1100.0, 600.0)
	c._note_shot("ball")
	ok("канонада: на ровном месте враг виден", c._behind.is_empty())
	c.Sim.pile(flat, Vector2i(700, 600), 80)
	c.h = flat
	c._note_shot("ball")
	ok("канонада: невысокий бугор не в счёт", c._behind.is_empty())
	c.Sim.pile(flat, Vector2i(700, 600), 200)
	c.h = flat
	c._note_shot("ball")
	ok("канонада: за холмом спрятан", c._behind.has(foe))
	var at: Vector2 = game.tanks[foe].position
	c._credit([1, "boom", at, me, 40, {foe: 20}, "ball"])
	c._credit([2, "boom", at, me, 40, {foe: 20}, "ball"])
	ok("канонада: один выстрел — одно попадание", stat("cn_hit") == 1 and stat("cn_behind") == 1 and stat("cn_kinds") == 1)
	c._credit([3, "fall", foe, 10])
	ok("канонада: враг упал из-за меня", stat("cn_fall") == 1)
	c._note_shot("mole")
	c._credit([1, "boom", at, foe, 40, {foe: 20}, "ball"])
	c._credit([1, "fall", foe, 10])
	c._credit([1, "boom", game.tanks[me].position, me, 40, {me: 20}, "mole"])
	ok("канонада: чужой взрыв и выстрел в себя не в счёт", stat("cn_hit") == 1 and stat("cn_fall") == 1)
	c._note_shot("")
	c._credit([1, "boom", at, me, 90, {foe: 60}, "clock"])
	ok("канонада: «Будильник» взорвался позже — засчитан", stat("cn_hit") == 2 and stat("cn_kinds") == 2 and stat("cn_behind") == 1)
	c.h = ground
	game._show_menu("")
	await frames(5)


# ---------- Турнир ----------

func _tournament() -> void:
	var t: Node = game.tour
	t.ids = [1, -100]
	t.points = {1: 6, -100: 0}
	t.firsts = {1: 2, -100: 0}
	t.tid = 11
	t.idx = 2
	t._count_final()
	ok("турнир: оборван после двух матчей — не в счёт", stat("tour") == 0)
	t.idx = 3
	t.firsts = {1: 3, -100: 0}
	t._count_final()
	ok("турнир: засчитан", stat("tour") == 1 and stat("tour_win") == 1 and stat("tour_clean") == 1)
	t.idx = 6
	t._count_final()
	ok("турнир: «Ещё 3 матча» — тот же турнир", stat("tour") == 1 and stat("tour_win") == 1)
	# хост меняет state до рассылки — ему турнир тоже должен засчитаться
	t.tid = 13
	t.on = true
	t.idx = 3
	t.plan = [9, 9, 9]
	t.names = {1: "Я", -100: "Бот"}
	t.hist = [{1: 2, -100: 0}, {1: 2, -100: 0}, {1: 2, -100: 0}]
	t.state = "final"
	t.broadcast()
	t.broadcast()
	ok("турнир: у хоста засчитан один раз", stat("tour") == 2 and stat("tour_win") == 2)
	t.stop()
	t.ids = [1, -100]
	t.tid = 12
	t.points = {1: 2, -100: 6}
	t._count_final()
	ok("турнир: проигран", stat("tour") == 3 and stat("tour_win") == 2 and stat("win") == 0)
