extends Node2D
## «Гонки»: боевой заезд по трассе. Круги и чекпоинты, стрелять можно.
## Режим — вариант раундов (mode "duel", каждый сам за себя): первый на финише выигрывает заезд,
## остальные берут карточки. Павший возвращается на последний пройденный чекпоинт.
## Прогресс считает хост и рассылает всем.

var game: Node
var on := false
var laps := 2
const WINS := 3
const REACH := 190.0        # радиус засчёта чекпоинта
const RESPAWN_DELAY := 1.5
const SPEED_K := 1.3         # на трассе всё быстрее

## Трассы: мир, стены-острова, чекпоинты по порядку (0 — старт/финиш), стартовая решётка.
const TRACKS := [
	{"name": "Кольцо", "size": Vector2(2600, 1600),
	 "walls": [Rect2(420, 420, 1760, 760), Rect2(900, 20, 60, 220), Rect2(1600, 200, 60, 220), Rect2(1300, 1180, 60, 200)],
	 "wp": [Vector2(560, 220), Vector2(900, 330), Vector2(1250, 220), Vector2(1630, 110), Vector2(2050, 220),
		Vector2(2390, 330), Vector2(2390, 800), Vector2(2390, 1280), Vector2(1800, 1380), Vector2(1330, 1480),
		Vector2(800, 1380), Vector2(210, 1280), Vector2(210, 800), Vector2(210, 330)]},
	{"name": "Шпилька", "size": Vector2(2600, 1600),
	 "walls": [Rect2(420, 420, 630, 760), Rect2(1550, 420, 630, 760), Rect2(1050, 420, 500, 180), Rect2(1270, 800, 60, 780)],
	 "wp": [Vector2(560, 220), Vector2(1300, 220), Vector2(2050, 220), Vector2(2390, 350), Vector2(2390, 1250),
		Vector2(1900, 1380), Vector2(1440, 1300), Vector2(1440, 700), Vector2(1160, 700), Vector2(1160, 1300),
		Vector2(700, 1380), Vector2(210, 1250), Vector2(210, 350)]},
	{"name": "Зигзаг", "size": Vector2(2800, 1600),
	 "walls": [Rect2(420, 420, 1960, 760), Rect2(820, 20, 60, 230), Rect2(1380, 190, 60, 230), Rect2(1940, 20, 60, 230),
		Rect2(1100, 1180, 60, 230), Rect2(1700, 1350, 60, 230)],
	 "wp": [Vector2(560, 220), Vector2(850, 335), Vector2(1110, 220), Vector2(1410, 105), Vector2(1680, 220),
		Vector2(1970, 335), Vector2(2380, 300), Vector2(2590, 800), Vector2(2400, 1300), Vector2(1730, 1265),
		Vector2(1400, 1380), Vector2(1130, 1495), Vector2(700, 1380), Vector2(210, 1250), Vector2(210, 350)]},
]
const GRID := [Vector2(430, 140), Vector2(430, 300), Vector2(300, 140), Vector2(300, 300),
	Vector2(170, 140), Vector2(170, 300)]

var track := 0
var next_wp: Dictionary = {}    # id → номер следующего чекпоинта
var lap: Dictionary = {}        # id → пройдено кругов
var finished: Array = []
var _t0 := 0.0


func wins_needed() -> int:
	return WINS


func cur() -> Dictionary:
	return TRACKS[track]


func wps() -> Array:
	return TRACKS[track]["wp"]


## Начало заезда (у всех). Строит трассу и ставит танки на старт.
func build_round(rnum: int, p_track: int) -> void:
	track = p_track % TRACKS.size()
	var t: Dictionary = cur()
	var sz: Vector2 = t["size"]
	game.set_world(Rect2(Vector2.ZERO, sz), [])
	for r in t["walls"]:
		_add_barrier(r)
	next_wp.clear()
	lap.clear()
	finished.clear()
	# стартовая решётка: порядок сдвигается каждый заезд
	var ids: Array = game.players.duplicate()
	for i in ids.size():
		var id: int = ids[(i + rnum) % ids.size()]
		next_wp[id] = 1
		lap[id] = 0
		game.spawn_tank(id, GRID[i % GRID.size()] + Vector2(-260 * (i / GRID.size()), 0), 0.0)
	game.camera.zoom = Vector2(0.78, 0.78)
	_t0 = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not on or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if game.phase != game.Phase.FIGHT or game.round_over_sent:
		return
	_t0 += delta
	var w := wps()
	for id in game.tanks:
		var tk: Node2D = game.tanks[id]
		if tk.dead or not next_wp.has(id):
			continue
		var n: int = next_wp[id]
		if tk.position.distance_to(w[n]) < REACH:
			if n == 0:
				lap[id] = int(lap[id]) + 1
				if int(lap[id]) >= laps:
					rpc_race_cp.rpc(id, 1, lap[id])
					_host_finish(id)
					return
				rpc_race_cp.rpc(id, 1, lap[id])
			else:
				rpc_race_cp.rpc(id, (n + 1) % w.size(), lap[id])


@rpc("authority", "call_local", "reliable")
func rpc_race_cp(id: int, n: int, l: int) -> void:
	var new_lap: bool = l > int(lap.get(id, 0))
	next_wp[id] = n
	lap[id] = l
	if id == multiplayer.get_unique_id():
		if new_lap and l < laps:
			game.flash_text("Круг %d / %d" % [l + 1, laps] + ("  — последний!" if l + 1 == laps else ""), 1.0)
			Sfx.play("level", null, -6.0)
		else:
			Sfx.play("card_pick", null, -14.0)
	queue_redraw()


func _host_finish(id: int) -> void:
	if game.autotest:
		var info: Array = []
		for i in standing():
			info.append("%d:круг%d/чп%d" % [i, lap[i], next_wp[i]])
		print("[race] %s финиш %d за %.1f с  %s" % [cur()["name"], id, _t0, " ".join(info)])
	game.rpc_float.rpc(game.tanks[id].position + Vector2(0, -40), "ФИНИШ!", Color(1, 0.9, 0.3))
	game._host_finish_round(int(game.teams[id]))


## Место в заезде: круги, чекпоинты, расстояние до следующего.
func standing() -> Array:
	var w := wps()
	var ids: Array = next_wp.keys().filter(func(i): return game.tanks.has(i))
	var score := {}
	for id in ids:
		var n: int = next_wp[id]
		var done := int(lap[id]) * w.size() + (n - 1 if n > 0 else w.size() - 1)
		score[id] = done * 10000.0 - game.tanks[id].position.distance_to(w[n])
	ids.sort_custom(func(a, b): return score[a] > score[b])
	return ids


func host_on_death(id: int) -> void:
	if not next_wp.has(id):
		return
	var tm := get_tree().create_timer(RESPAWN_DELAY)
	tm.timeout.connect(func() -> void:
		if not on or not game.tanks.has(id) or game.round_over_sent or game.phase != game.Phase.FIGHT:
			return
		var w := wps()
		var n: int = next_wp[id]
		var prev: Vector2 = w[(n - 1 + w.size()) % w.size()]
		var pos := _free_spot(prev)
		rpc_race_respawn.rpc(id, pos, (w[n] - pos).angle()))


func _free_spot(p: Vector2) -> Vector2:
	for k in 8:
		var cand := p + Vector2.RIGHT.rotated(k * TAU / 8.0) * (0.0 if k == 0 else 60.0)
		var ok := true
		for id in game.tanks:
			if not game.tanks[id].dead and game.tanks[id].position.distance_to(cand) < 50.0:
				ok = false
		if ok:
			return cand
	return p


@rpc("authority", "call_local", "reliable")
func rpc_race_respawn(id: int, pos: Vector2, rot: float) -> void:
	if not game.tanks.has(id):
		return
	game.clear_effects(id)
	var t: Node2D = game.tanks[id]
	t.reset_state(game.stats[id], pos, rot)
	t.protect_left = 1.5
	game.spawn_fx(pos, 40.0, t.color, 0.4, false)


## Ограждение трассы: только столкновение, рисуем сами (газон с бордюром).
func _add_barrier(r: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = r.get_center()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	cs.shape = shape
	body.add_child(cs)
	game.wall_layer.add_child(body)


func _curb(r: Rect2) -> void:
	# бордюр: красно-белые полосы по краю
	var k := 0
	var step := 28.0
	var x := r.position.x
	while x < r.end.x:
		var wdt := minf(step, r.end.x - x)
		var c := Color("d8443a") if k % 2 == 0 else Color("f2f2f2")
		draw_rect(Rect2(x, r.position.y, wdt, 9), c)
		draw_rect(Rect2(x, r.end.y - 9, wdt, 9), c)
		x += step
		k += 1
	k = 0
	var y := r.position.y
	while y < r.end.y:
		var hgt := minf(step, r.end.y - y)
		var c2 := Color("d8443a") if k % 2 == 0 else Color("f2f2f2")
		draw_rect(Rect2(r.position.x, y, 9, hgt), c2)
		draw_rect(Rect2(r.end.x - 9, y, 9, hgt), c2)
		y += step
		k += 1


## Подсказка боту: куда ехать.
func ai_target(id: int, from: Vector2) -> Vector2:
	var w := wps()
	var n: int = next_wp.get(id, 1)
	var p: Vector2 = w[n]
	# подрезаем: если до чекпоинта близко — смотрим уже на следующий
	if from.distance_to(p) < REACH * 1.4:
		p = p.lerp(w[(n + 1) % w.size()], 0.35)
	return p


func hud_text() -> String:
	var me := multiplayer.get_unique_id()
	var st: Array = standing()
	var place := st.find(me) + 1
	var parts: Array = []
	for t in game.team_ids():
		parts.append("%s %d" % [game._team_name(t), int(game.wins.get(t, 0))])
	var head: String = "%s · круг %d/%d · место %d/%d" % [cur()["name"], mini(int(lap.get(me, 0)) + 1, laps), laps, place, st.size()] if place > 0 else cur()["name"]
	return head + "     победы: " + ", ".join(parts) + " (до %d)" % WINS


func _process(_delta: float) -> void:
	if on:
		queue_redraw()


func _draw() -> void:
	if not on or game.mode != "duel":
		return
	var w := wps()
	var sz: Vector2 = cur()["size"]
	# асфальт и газон внутри ограждений
	draw_rect(Rect2(Vector2.ZERO, sz), Color("3a3d44"))
	for gx in range(0, int(sz.x), 160):
		draw_line(Vector2(gx, 0), Vector2(gx, sz.y), Color(1, 1, 1, 0.025), 2.0)
	for r in cur()["walls"]:
		draw_rect(r, Color("2f5a33"))
		draw_rect(r.grow(-9), Color("3c6e3f"))
		_curb(r)
	# пунктир по середине трассы
	for i in w.size():
		var a: Vector2 = w[i]
		var b: Vector2 = w[(i + 1) % w.size()]
		var segs := int(a.distance_to(b) / 60.0)
		for j in segs:
			if j % 2 == 0:
				draw_line(a.lerp(b, float(j) / segs), a.lerp(b, float(j + 1) / segs), Color(1, 1, 1, 0.12), 4.0)
	# линия старта/финиша — шахматка поперёк коридора
	var f: Vector2 = w[0]
	for i in 20:
		for j in 2:
			var c := Color(0.95, 0.95, 0.95, 0.8) if (i + j) % 2 == 0 else Color(0.08, 0.08, 0.1, 0.8)
			draw_rect(Rect2(f.x - 20 + j * 20, 20 + i * 20, 20, 20), c)
	# чекпоинты: тусклые кольца, следующий для меня — ярко
	var me := multiplayer.get_unique_id()
	var mine: int = next_wp.get(me, -1)
	for i in w.size():
		if i == 0:
			continue
		var col := Color(1, 1, 1, 0.08)
		if i == mine:
			col = Color(1.0, 0.85, 0.3, 0.55)
		draw_arc(w[i], REACH * 0.55, 0, TAU, 32, col, 4.0 if i == mine else 2.0)
	# стрелка от моего танка к следующему чекпоинту
	if mine >= 0 and game.tanks.has(me) and not game.tanks[me].dead:
		var tp: Vector2 = game.tanks[me].position
		var d: Vector2 = (w[mine] - tp)
		if d.length() > 140.0:
			var dir := d.normalized()
			var a := tp + dir * 62.0
			var pts := PackedVector2Array([a + dir * 16.0, a + dir.orthogonal() * 9.0, a - dir.orthogonal() * 9.0])
			draw_colored_polygon(pts, Color(1.0, 0.85, 0.3, 0.85))
