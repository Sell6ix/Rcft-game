extends "res://scripts/score_mode.gd"
## «Царь горы»: очко в секунду тому, кто один держит круг в центре карты.
## Если на горе танки разных команд — она спорная и очков не даёт никому.

const WINS := 3
var TARGET := 20.0           # очков на победу в раунде (правило хоста)
var TIME := 120.0            # потом побеждает лидер, при равенстве — играем до первого отрыва
const R := 135.0             # радиус горы
const NOBODY := -1
const CONTESTED := -2

## Карты: разрушаемые стены, симметричные относительно центра. Сама гора открыта.
const MAPS := [
	{"name": "Крест", "walls": [Rect2(780, 130, 40, 150), Rect2(780, 620, 40, 150), Rect2(400, 430, 180, 40), Rect2(1020, 430, 180, 40)]},
	{"name": "Бастионы", "walls": [Rect2(560, 210, 160, 40), Rect2(880, 210, 160, 40), Rect2(560, 650, 160, 40), Rect2(880, 650, 160, 40),
		Rect2(480, 300, 40, 110), Rect2(1080, 300, 40, 110), Rect2(480, 490, 40, 110), Rect2(1080, 490, 40, 110)]},
	{"name": "Коридоры", "walls": [Rect2(330, 270, 280, 40), Rect2(990, 270, 280, 40), Rect2(330, 590, 280, 40), Rect2(990, 590, 280, 40)]},
	{"name": "Вертушка", "walls": [Rect2(600, 170, 40, 170), Rect2(960, 560, 40, 170), Rect2(960, 230, 200, 40), Rect2(440, 630, 200, 40)]},
]
const SPAWNS := [Vector2(120, 120), Vector2(1480, 780), Vector2(1480, 120), Vector2(120, 780)]

var score: Dictionary = {}    # команда → очки (у клиентов — целые, приходят от хоста)
var holder := NOBODY          # кто держит: команда, NOBODY или CONTESTED
var _sent: Dictionary = {}
var _overtime := false
var _my_pts := 0              # сколько своих очков уже засчитано заданиям
var _my_hold := 0.0           # сколько держу гору без перерыва


func mode_name() -> String:
	return "Царь горы"


func hint_key() -> String:
	return "hill"


func wins_needed() -> int:
	return WINS


func reset_round() -> void:
	super()
	score.clear()
	_sent.clear()
	holder = NOBODY
	_overtime = false
	_my_pts = 0
	_my_hold = 0.0


func build_round(rnum: int, seed: int) -> void:
	reset_round()
	TARGET = float(game.rules.lim("pts", 20))
	TIME = maxf(60.0, TARGET * 6.0)
	var m: Dictionary = MAPS[posmod(seed, MAPS.size())]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hill-map="):
			m = MAPS[posmod(int(a.substr(11)), MAPS.size())]
	game.set_world(WORLD, m["walls"])
	set_camera()
	var center := WORLD.get_center()
	game.spawn_props(seed, 10, 4, WORLD.grow(-70), m["walls"], SPAWNS + [center, center + Vector2(90, 0), center - Vector2(90, 0)])
	var tids: Array = game.team_ids()
	for i in tids.size():
		score[tids[i]] = 0.0
		var ids: Array = game.team_members(tids[i])
		for k in ids.size():
			var p: Vector2 = SPAWNS[(i + rnum) % SPAWNS.size()] + Vector2(0, 70.0 * k)
			game.spawn_tank(ids[k], p, (center - p).angle())
	queue_redraw()


## Возрождаемся в углу, который дальше всего от живых врагов.
func spawn_point(id: int) -> Vector2:
	var best: Vector2 = SPAWNS[0]
	var bd := -1.0
	for s in SPAWNS:
		var d := 9999.0
		for o in game.tanks:
			var t: Node2D = game.tanks[o]
			if o != id and not t.dead:
				d = minf(d, s.distance_to(t.position) * (1.0 if not game.same_team(o, id) else 3.0))
		if d > bd:
			bd = d
			best = s
	return best


# ---------- Хост: кто на горе ----------

func on_hill(p: Vector2) -> bool:
	return p.distance_to(WORLD.get_center()) <= R


func _physics_process(delta: float) -> void:
	if not live():
		return
	tick(delta)
	_track_hold(delta)
	if not is_host() or game.round_over_sent:
		return
	var here := {}
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if not t.dead and on_hill(t.position):
			here[game.teams[id]] = true
	var h := NOBODY
	if here.size() == 1:
		h = here.keys()[0]
		score[h] = float(score.get(h, 0.0)) + delta
	elif here.size() > 1:
		h = CONTESTED
	var whole := {}
	for t in score:
		whole[t] = int(score[t])
	if h != holder or whole != _sent:
		_sent = whole
		rpc_hill.rpc(h, whole)
	var win := _winner()
	if win != NOBODY:
		if game.autotest:
			print("[hill] раунд за %.0f с, счёт %s, победила %d" % [clock, whole, win])
		game._host_finish_round(win)


func _winner() -> int:
	var lead := NOBODY
	var top := -1.0
	var second := -1.0
	for t in score:
		var v: float = score[t]
		if v > top:
			second = top
			top = v
			lead = t
		elif v > second:
			second = v
	if top >= TARGET:
		return lead
	# по времени — у кого больше целых очков: ровно то, что видно на экране
	if clock >= TIME and int(top) > int(second):
		return lead
	return NOBODY


@rpc("authority", "call_local", "reliable")
func rpc_hill(h: int, s: Dictionary) -> void:
	var mine: int = game.teams.get(multiplayer.get_unique_id(), NOBODY)
	if h != holder:
		if h == mine and h >= 0:
			Sfx.play("level", null, -10.0)
		elif holder == mine and holder >= 0:
			Sfx.play("ram", null, -10.0)
	holder = h
	if not is_host():
		score = s
	var now := int(s.get(mine, 0))
	if now > _my_pts:
		game.progress.event("hill", mini(now - _my_pts, 2))   # вернувшемуся в матч не отдаём всё набранное разом
		_my_pts = now


## Рекорд: сколько секунд подряд гора была только моей.
func _track_hold(delta: float) -> void:
	if holder < 0 or holder != int(game.teams.get(multiplayer.get_unique_id(), NOBODY)):
		_my_hold = 0.0
		return
	_my_hold += delta
	game.progress.record("best_hold", int(_my_hold))


# ---------- Боты ----------

## Бот едет на гору и, пока держит её, кружит внутри, а не стоит мишенью.
func ai_goal(_from: Vector2) -> Vector2:
	return WORLD.get_center() + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(20.0, R * 0.65)


# ---------- Интерфейс ----------

func pts(t: int) -> int:
	return mini(int(score.get(t, 0)), int(TARGET))


func _team_col(t: int) -> Color:
	var ids: Array = game.team_members(t)
	return game.team_color(ids[0]) if not ids.is_empty() else Color.WHITE


func hud_text() -> String:
	var parts: Array = []
	for t in game.team_ids():
		parts.append("%s %d" % [game._team_name(t), pts(t)])
	var left := tr("до первого отрыва!") if clock >= TIME else clock_text(TIME - clock)
	return "   ".join(parts) + tr("     (до %d)   ") % int(TARGET) + left


## Победы в раундах — столбиком справа.
func wins_text() -> String:
	var lines: Array = [tr("Раунды (до %d):") % game.wins_to_win() if game.wins_to_win() > 0 else tr("Раунды (без конца):")]
	for t in game.team_ids():
		lines.append("%s — %d" % [game._team_name(t), int(game.wins.get(t, 0))])
	return "\n".join(lines)


func result_text(winner: int) -> String:
	var who: Array = game.team_members(winner)
	return tr("Вы — царь горы!") if who == [multiplayer.get_unique_id()] else tr("Царь горы: %s") % game._team_name(winner)


func _process(_delta: float) -> void:
	if not on:
		return
	if live() and clock >= TIME and not _overtime:
		_overtime = true
		if _winner() == NOBODY:
			game.flash_text(tr("Ничья — до первого отрыва!"), 1.5)
	queue_redraw()


func _draw() -> void:
	if not on or game.mode != "duel":
		return
	var c := WORLD.get_center()
	var now := Time.get_ticks_msec() / 1000.0
	var col := Art.tone("cfd6e4")
	if holder >= 0:
		col = _team_col(holder)
	elif holder == CONTESTED:
		col = Art.tone("ff5a4a")
	# насыпь: тень и три ступени, светлее к вершине
	draw_circle(c + Vector2(8, 10), R + 8.0, Color(0, 0, 0, 0.35))
	draw_circle(c, R + 8.0, Art.tone("2a2119"))
	draw_circle(c, R + 3.0, Art.tone("8a6b45"))
	draw_circle(c + Vector2(3, 4), R * 0.74 + 3.0, Color(0, 0, 0, 0.25))
	draw_circle(c, R * 0.74, Art.tone("9d7c52"))
	draw_circle(c + Vector2(3, 4), R * 0.45 + 3.0, Color(0, 0, 0, 0.22))
	draw_circle(c, R * 0.45, Art.tone("b39163"))
	draw_circle(c, R, Color(col, 0.16 if holder == NOBODY else 0.3))
	if holder == CONTESTED:
		# спорная гора: штриховка, чтобы состояние читалось и без цвета
		for i in range(-5, 6):
			var x := i * 26.0 + fmod(now * 26.0, 26.0)
			var h := sqrt(maxf(0.0, R * R - x * x))
			if absf(x) < R:
				draw_line(c + Vector2(x, -h), c + Vector2(x, h), Color(1, 0.35, 0.28, 0.35), 5.0)
	draw_arc(c, R + 3.0, 0, TAU, 64, Art.tone("2a2119"), 9.0)
	draw_arc(c, R + 3.0, 0, TAU, 64, col, 5.0)
	# шкала очков: у каждой команды своя дуга вокруг горы
	var tids: Array = game.team_ids()
	var span := TAU / maxf(1.0, tids.size())
	for i in tids.size():
		var a0 := -PI / 2.0 + span * i + 0.06
		var full := span - 0.12
		draw_arc(c, R + 19.0, a0, a0 + full, 40, Color(0, 0, 0, 0.55), 14.0)
		var k := clampf(float(score.get(tids[i], 0.0)) / TARGET, 0.0, 1.0)
		if k > 0.0:
			draw_arc(c, R + 19.0, a0, a0 + full * k, 40, _team_col(tids[i]), 9.0)
	# корона в центре
	var kc := c
	var s := 1.7 + 0.12 * sin(now * 3.0)
	var crown := PackedVector2Array()
	for p in [Vector2(-13, 9), Vector2(-15, -7), Vector2(-7, 0), Vector2(0, -12), Vector2(7, 0), Vector2(15, -7), Vector2(13, 9)]:
		crown.append(kc + p * s)
	var sh := PackedVector2Array()
	for p in crown:
		sh.append(p + Vector2(3, 4))
	draw_colored_polygon(sh, Color(0, 0, 0, 0.3))
	draw_colored_polygon(crown, col if holder >= 0 else Art.tone("ffd84a"))
	crown.append(crown[0])
	draw_polyline(crown, Art.tone("2a2119"), 4.0)
	if holder == CONTESTED:
		var f := ThemeDB.fallback_font
		var tx := tr("СПОРНО")
		draw_string_outline(f, c + Vector2(-R, -R - 38.0), tx, HORIZONTAL_ALIGNMENT_CENTER, R * 2.0, 26, 8, Color.BLACK)
		draw_string(f, c + Vector2(-R, -R - 38.0), tx, HORIZONTAL_ALIGNMENT_CENTER, R * 2.0, 26, Color("ff7a6a"))
