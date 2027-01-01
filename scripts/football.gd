extends "res://scripts/score_mode.gd"
## «Танковый футбол»: мяч толкают корпусом и выстрелами, гол = раунд, пропустившие берут карточку.
## Уничтожение танка очков не даёт: это лишь 3 секунды в меньшинстве, решают только голы.
##
## Мяч считает хост. Клиенты ведут тот же расчёт у себя (движение, борта, корпуса танков) и мягко
## подтягиваются к состоянию хоста, поэтому мяч катится плавно и сразу отзывается на толчок.

const WINS := 3
const TIME := 120.0                       # никто не забил — ничья, мяч снова в центр
const FIELD := Rect2(100, 40, 1400, 820)  # газон; за линиями x — ворота
const MOUTH := 150.0                      # половина ширины ворот
const NET := 72.0                         # глубина ворот
const CUT := 110.0                        # срез углов: мяч не застревает
const BR := 26.0                          # радиус мяча
const MAX_V := 950.0
const POST_R := 9.0
const SAVE_WAIT := 0.5                    # мяч отбит, если через столько уже не летит в ворота
const JAM_R := 70.0                       # мяч зажат у борта, если не ушёл дальше этого
const JAM_T := 1.5                       # за столько секунд
const JAM_V := 520.0                      # с такой скоростью он выскакивает в поле
const SEND_EVERY := 2                     # 30 раз в секунду

var bpos := Vector2.ZERO
var bvel := Vector2.ZERO
var ball: Node2D                 # отдельный узел: мяч поверх следов, мин и облаков
var _vis_off := Vector2.ZERO     # у клиента: сглаживание поправок хоста
var _seq := 0
var _last_seq := -1
var _hold := 0.0                 # клиент: столько не слушаем хост после своего удара
var _rot := Basis()              # как повёрнут мяч (рисунок катится вместе с ним)
var last_touch := 0              # кто коснулся последним
var by_shot := false             # хост: последнее касание — снаряд или взрыв, а не корпус
var _touch_x := 0.0              # хост: где был мяч при последнем касании
var _jam_at := Vector2.ZERO      # хост: где мяч застрял
var _jam_t := 0.0
var _save: Array = []            # хост: [кто закрыл ворота, когда засчитать]
var _row := 0                    # свои голы подряд в этом матче
var _row_match := 0
var _touch_team: Dictionary = {} # команда → кто из неё коснулся последним
var _tick_n := 0
var _goal_t := -1.0              # сколько секунд назад забили (для вспышки сетки)
var _goal_side := 0
var _result := ""
var _hit_snd := 0.0
var _roles: Dictionary = {}      # команда → бот или игрок, который идёт на мяч
var _roles_t := 0.0
var _stuck: Dictionary = {}      # бот → [сколько стоит, сколько ещё сдавать назад, руль]
var _log_ball := OS.get_cmdline_user_args().has("--ball-log")
var _delay: Dictionary = {}      # бот → пауза перед выстрелом


func mode_name() -> String:
	return "Танковый футбол"


func hint_key() -> String:
	return "football"


func wins_needed() -> int:
	return WINS


func stop() -> void:
	super()
	if ball:
		ball.visible = false


func reset_round() -> void:
	super()
	bpos = WORLD.get_center()
	bvel = Vector2.ZERO
	_vis_off = Vector2.ZERO
	_last_seq = -1   # новый матч может вести другой хост, со своей нумерацией
	_hold = 0.0
	last_touch = 0
	by_shot = false
	_jam_t = 0.0
	_save = []
	_touch_team.clear()
	_goal_t = -1.0
	_result = ""
	_roles.clear()
	_roles_t = 0.0
	_stuck.clear()
	_delay.clear()


func build_round(_rnum: int, _seed: int) -> void:
	reset_round()
	game.set_world(WORLD, [])
	set_camera()
	var f := FIELD
	var cy := f.get_center().y
	for x in [0.0, f.end.x]:
		# борт выше и ниже ворот
		_solid([Vector2(x, 0), Vector2(x + 100, 0), Vector2(x + 100, cy - MOUTH), Vector2(x, cy - MOUTH)], 1)
		_solid([Vector2(x, cy + MOUTH), Vector2(x + 100, cy + MOUTH), Vector2(x + 100, 900), Vector2(x, 900)], 1)
		# сетка: снаряды и мяч проходят в ворота, танки — нет (слой танков)
		_solid([Vector2(x, cy - MOUTH), Vector2(x + 100, cy - MOUTH), Vector2(x + 100, cy + MOUTH), Vector2(x, cy + MOUTH)], 2)
	for y in [0.0, f.end.y]:
		_solid([Vector2(0, y), Vector2(1600, y), Vector2(1600, y + 40), Vector2(0, y + 40)], 1)
	for c in _corners():
		_solid(c, 1)
	for id in game.players:
		game.spawn_tank(id, _kickoff_pos(id), 0.0 if side_of(int(game.teams[id])) == 0 else PI)
	ball.visible = true
	ball.reset_physics_interpolation()
	queue_redraw()


func _corners() -> Array:
	var f := FIELD
	return [
		[f.position, f.position + Vector2(CUT, 0), f.position + Vector2(0, CUT)],
		[Vector2(f.end.x, f.position.y), Vector2(f.end.x, f.position.y + CUT), Vector2(f.end.x - CUT, f.position.y)],
		[f.end, f.end - Vector2(CUT, 0), f.end - Vector2(0, CUT)],
		[Vector2(f.position.x, f.end.y), Vector2(f.position.x, f.end.y - CUT), Vector2(f.position.x + CUT, f.end.y)],
	]


func _solid(points: Array, layer: int) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var shape := ConvexPolygonShape2D.new()
	shape.points = PackedVector2Array(points)
	cs.shape = shape
	body.add_child(cs)
	game.wall_layer.add_child(body)


## 0 — команда защищает левые ворота, 1 — правые. Стороны весь матч одни и те же.
func side_of(team: int) -> int:
	return 0 if game.team_ids().find(team) <= 0 else 1


## Центр линии ворот, которые защищает сторона.
func goal_pos(side: int) -> Vector2:
	return Vector2(FIELD.position.x if side == 0 else FIELD.end.x, FIELD.get_center().y)


func _kickoff_pos(id: int) -> Vector2:
	var t: int = game.teams[id]
	var ids: Array = game.team_members(t)
	var k: int = ids.find(id)
	var x := 330.0 if k % 2 == 0 else 210.0
	if side_of(t) == 1:
		x = WORLD.size.x - x
	return Vector2(x, WORLD.get_center().y + (0.0 if ids.size() == 1 else (-90.0 if k % 2 == 0 else 90.0)))


func spawn_point(id: int) -> Vector2:
	var s := side_of(int(game.teams[id]))
	var x := 190.0 if s == 0 else WORLD.size.x - 190.0
	# вдали от мяча, чтобы не появиться прямо под ним
	return Vector2(x, 270.0 if bpos.y > WORLD.get_center().y else 630.0)


# ---------- Физика мяча ----------

func _physics_process(delta: float) -> void:
	if not on or game.mode != "duel":
		return
	_hit_snd = maxf(0.0, _hit_snd - delta)
	if _goal_t >= 0.0:
		_goal_t += delta
	if live():
		tick(delta)
	if live() or game.phase == game.Phase.ROUND_END:
		_hold = maxf(0.0, _hold - delta)
		var before := bpos
		_advance(delta, true)
		_roll(bpos - before)
		if is_host():
			_host_ball()
		else:
			# чужой танк по сети может «въехать» в мяч рывком — на экране сглаживаем и это
			var d := bpos - before
			_vis_off -= d - d.limit_length(bvel.length() * delta + 5.0)
	_vis_off = _vis_off.move_toward(Vector2.ZERO, minf(_vis_off.length() * (1.0 - exp(-delta * 9.0)), 420.0 * delta))
	ball.position = bpos + _vis_off
	ball.queue_redraw()


func _host_ball() -> void:
	_tick_n += 1
	if _tick_n % SEND_EVERY == 0:
		_send_ball()
	if not live() or game.round_over_sent:
		return
	_unjam()
	if not _save.is_empty() and clock >= float(_save[1]):
		if not _threat(side_of(int(game.teams.get(_save[0], -1)))):
			game.progress.give(_save[0], "save")
		_save = []
	var side := -1
	if bpos.x < FIELD.position.x - BR * 0.6:
		side = 0
	elif bpos.x > FIELD.end.x + BR * 0.6:
		side = 1
	if side >= 0:
		var tids: Array = game.team_ids()
		if tids.size() < 2:
			return
		var scored: int = tids[1 - side]
		if game.autotest:
			print("[football] гол за %.0f с, сторона %d, касался %d, команда %d" % [clock, side, last_touch, scored])
		if int(game.teams.get(last_touch, -1)) == scored:
			game.recap.on_objective(last_touch)   # автогол никому не засчитываем
			game.progress.give(last_touch, "goal")
			if not by_shot:
				game.progress.give(last_touch, "goal_push")
			elif absf(_touch_x - goal_pos(side).x) > FIELD.size.x / 2.0:
				game.progress.give(last_touch, "goal_far")
		rpc_goal.rpc(side, scored, last_touch)
		game._host_finish_round(scored)
	elif clock >= TIME:
		if game.autotest:
			print("[football] время вышло, ничья")
		game._host_finish_round(-1)


func _send_ball() -> void:
	_seq += 1
	rpc_ball.rpc(_seq, bpos, bvel)


@rpc("authority", "call_remote", "unreliable", 1)
func rpc_ball(seq: int, p: Vector2, v: Vector2) -> void:
	if not on or seq <= _last_seq:
		return
	_last_seq = seq
	if _hold > 0.0 or not (live() or game.phase == game.Phase.ROUND_END):
		return
	var shown := bpos + _vis_off
	bpos = p
	bvel = v
	# состояние опоздало на время пути — докатываем мяч до «сейчас»
	var lag := minf(Net.latency_from(1), 0.2)
	while lag > 0.0:
		_advance(minf(lag, 1.0 / 60.0), false)
		lag -= 1.0 / 60.0
	_vis_off = shown - bpos
	if _vis_off.length() > 240.0:
		_vis_off = Vector2.ZERO   # новый розыгрыш: без «пролёта» через поле


func _advance(delta: float, with_tanks: bool) -> void:
	bvel *= exp(-0.5 * delta)
	bvel = bvel.move_toward(Vector2.ZERO, 35.0 * delta)
	var steps := maxi(1, int(ceil(bvel.length() * delta / 10.0)))
	for i in steps:
		bpos += bvel * delta / steps
		if with_tanks:
			_hit_tanks()
		_hit_field()
		if with_tanks and not game.props.is_empty():
			_hit_props()


func _hit_tanks() -> void:
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead:
			continue
		var d: Vector2 = bpos - t.position
		var need: float = BR + t.radius
		if d.length_squared() >= need * need:
			continue
		var n := d.normalized() if d.length() > 0.1 else Vector2.RIGHT.rotated(t.rotation)
		bpos = t.position + n * need
		var tv: Vector2 = t.get_real_velocity() if t.is_local() else t._target_vel
		var rel := (tv - bvel).dot(n)
		_touched(id, false)     # до удара: важно, куда мяч летел
		if rel > 0.0:
			bvel = (bvel + n * rel * 1.5).limit_length(MAX_V)
			_thud(rel)
		# прижат к борту: выскальзывает вдоль него, а не застревает под танком
		var was := bpos
		_hit_field()
		if bpos.distance_to(t.position) < need - 1.0:
			var slip := n.orthogonal()
			if slip.dot(WORLD.get_center() - bpos) < 0.0:
				slip = -slip
			bpos = was + slip * 4.0
			bvel = slip * maxf(bvel.length(), 180.0)


func _thud(power: float) -> void:
	if power > 60.0 and _hit_snd <= 0.0:
		_hit_snd = 0.12
		Sfx.play("bounce", bpos, clampf(-14.0 + power / 60.0, -14.0, 0.0))


func _bounce(n: Vector2, depth: float, k: float = 0.72) -> void:
	bpos += n * depth
	var into := bvel.dot(n)
	if into < 0.0:
		bvel -= n * into * (1.0 + k)
		_thud(-into)


## Борта, срезанные углы, штанги и сетка.
func _hit_field() -> void:
	var f := FIELD
	var c := f.get_center()
	if bpos.y < f.position.y + BR:
		_bounce(Vector2.DOWN, f.position.y + BR - bpos.y)
	elif bpos.y > f.end.y - BR:
		_bounce(Vector2.UP, bpos.y - f.end.y + BR)
	for s in [-1.0, 1.0]:
		var line: float = c.x + s * f.size.x / 2.0
		var over: float = (bpos.x - line) * s        # > 0 — за линией ворот
		if over > -BR:
			var dy := absf(bpos.y - c.y)
			if over > 0.0 and dy < MOUTH:
				# внутри ворот: сетка гасит удар
				if dy > MOUTH - BR:
					_bounce(Vector2(0, -signf(bpos.y - c.y)), dy - MOUTH + BR, 0.1)
				if over > NET - BR:
					_bounce(Vector2(-s, 0), over - NET + BR, 0.05)
					bvel *= 0.9
			elif dy >= MOUTH:
				_bounce(Vector2(-s, 0), over + BR)
			else:
				for ps in [-1.0, 1.0]:
					var post := Vector2(line, c.y + ps * MOUTH)
					var d := bpos - post
					if d.length() < BR and d.length() > 0.01:
						_bounce(d.normalized(), BR - d.length())
	# срезанные углы: прямая |x| + |y| = const
	var q := bpos - c
	var sx := 1.0 if q.x >= 0.0 else -1.0
	var sy := 1.0 if q.y >= 0.0 else -1.0
	var nrm := Vector2(sx, sy) / sqrt(2.0)
	var lim := (f.size.x / 2.0 + f.size.y / 2.0 - CUT) / sqrt(2.0) - BR
	var dd := q.dot(nrm)
	if dd > lim:
		_bounce(-nrm, dd - lim)


## Временная «Стена» (карточка-способность): мяч от неё отскакивает.
func _hit_props() -> void:
	var sh := CircleShape2D.new()
	sh.radius = BR
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = sh
	q.transform = Transform2D(0.0, bpos)
	q.collision_mask = 1
	var ex: Array[RID] = []
	for b in game.wall_layer.get_children():
		ex.append(b.get_rid())
	q.exclude = ex
	var r := get_world_2d().direct_space_state.get_rest_info(q)
	if not r.is_empty():
		var n: Vector2 = r["normal"]
		_bounce(n, maxf(0.0, BR - (bpos - (r["point"] as Vector2)).dot(n)))


## Танки зажали мяч у борта и толкают навстречу друг другу: он выскакивает в поле.
func _unjam() -> void:
	var f := FIELD
	var wall := minf(bpos.y - f.position.y, f.end.y - bpos.y) < BR + 14.0
	if not wall or bpos.distance_to(_jam_at) > JAM_R:
		_jam_at = bpos
		_jam_t = 0.0
		return
	_jam_t += get_physics_process_delta_time()
	if _jam_t < JAM_T:
		return
	_jam_t = 0.0
	if not game.tanks.values().any(func(t): return t.visible and t.position.distance_to(bpos) < BR + t.radius + 10.0):
		return
	bvel = Vector2(0.0, JAM_V if bpos.y < f.get_center().y else -JAM_V)
	_thud(400.0)
	_send_ball()


## Вызывать до того, как мяч получит новую скорость.
func _touched(id: int, shot: bool) -> void:
	var team := int(game.teams.get(id, -1))
	if is_host() and last_touch != 0 and int(game.teams.get(last_touch, -1)) != team and _threat(side_of(team)):
		_save = [id, clock + SAVE_WAIT]
	last_touch = id
	by_shot = shot
	_touch_x = bpos.x
	_touch_team[team] = id


## Летит ли мяч в ворота этой стороны (без помех долетит за секунду с небольшим).
func _threat(side: int) -> bool:
	var g := goal_pos(side)
	var dir := -1.0 if side == 0 else 1.0
	if bvel.x * dir < 120.0:
		return false
	var t := (g.x - bpos.x) / bvel.x
	return t < 1.2 and absf(bpos.y + bvel.y * t - g.y) < MOUTH


## Снаряд долетел до мяча? true — снаряд израсходован. Решает хост; стрелок-клиент видит
## свой удар сразу и ненадолго перестаёт слушать хост, пока тот не посчитает тот же удар.
func bullet_touch(b: Node2D) -> bool:
	if not live() or b.position.distance_to(bpos) > BR + b.radius:
		return false
	var host := is_host()
	if not host and (b.owner_id != multiplayer.get_unique_id() or not b.visible):
		return false
	var n: Vector2 = (bpos - b.position).normalized()
	var dir: Vector2 = (b.dir * 0.7 + n * 0.3).normalized()
	if host:
		_touched(b.owner_id, true)
	bvel = (bvel + dir * clampf(110.0 + float(b.damage) * 5.0, 140.0, 620.0) * b.kick).limit_length(MAX_V)
	_thud(400.0)
	if not host:
		b.visible = false   # сам снаряд уберёт хост
		_hold = minf(0.35, Net.latency_from(1) * 2.0 + 0.05)
		return false
	var pos: Vector2 = b.position
	var owner_id: int = b.owner_id
	var boom: float = b.explode
	var dmg: float = b.damage
	game.rpc_remove_bullet.rpc(String(b.name), pos)
	if boom > 0.0:
		game.rpc_blast_fx.rpc(pos, boom)
		game.host_explosion(pos, owner_id, dmg * 0.5, boom, -1)
	_send_ball()
	return true


## Взрыв или «Импульс» отбрасывает мяч (хост).
func host_blast(pos: Vector2, owner_id: int, power: float, radius: float) -> void:
	var d := bpos - pos
	if not live() or not is_host() or d.length() > radius + BR:
		return
	var n := d.normalized() if d.length() > 0.1 else Vector2.UP
	_touched(owner_id, true)
	bvel = (bvel + n * power * clampf(1.2 - d.length() / (radius + BR), 0.2, 1.0)).limit_length(MAX_V)
	_send_ball()


@rpc("authority", "call_local", "reliable")
func rpc_goal(side: int, team: int, scorer: int) -> void:
	_goal_t = 0.0
	_goal_side = side
	var own: bool = game.teams.has(scorer) and int(game.teams[scorer]) != team
	var who: String = game._player_name(scorer) if game.teams.has(scorer) else ""
	if _row_match != game.rules.match_id:
		_row_match = game.rules.match_id
		_row = 0
	_row = _row + 1 if scorer == multiplayer.get_unique_id() and not own else 0
	game.progress.record("best_goal_row", _row)
	_result = tr("ГОЛ!")
	if who != "":
		_result += "  " + (tr("Автогол: %s") % who if own else who)
	Sfx.play("victory" if team == int(game.teams.get(multiplayer.get_unique_id(), -1)) else "round_start", null, -8.0)
	game.spawn_fx(bpos, 70.0, _team_col(team), 0.6, false)
	game.shake(8.0)


# ---------- Боты ----------

## Ближайший к мячу (с учётом того, что он уже между мячом и своими воротами) идёт на мяч,
## остальные прикрывают ворота.
func _pick_roles() -> void:
	for t in game.team_ids():
		var own := goal_pos(side_of(t))
		var best := 0
		var bd := INF
		for id in game.team_members(t):
			var tk: Node2D = game.tanks.get(id)
			if tk == null or tk.dead:
				continue
			var d := tk.position.distance_to(bpos)
			if tk.position.distance_to(own) > bpos.distance_to(own):
				d += 160.0        # он по ту сторону мяча: пока объедет, мяч уйдёт
			if _roles.get(t, 0) == id:
				d -= 70.0         # не меняемся ролями на каждом отскоке
			if d < bd:
				bd = d
				best = id
		_roles[t] = best


## Возвращает [ход, поворот, огонь, ускорение, способность] — как tank._ai_think.
func ai(t: CharacterBody2D, delta: float) -> Array:
	_roles_t -= delta
	if _roles_t <= 0.0:
		_roles_t = 0.25
		_pick_roles()
	var id: int = t.peer_id
	var team: int = game.teams[id]
	var side := side_of(team)
	var own := goal_pos(side)
	var their := goal_pos(1 - side)
	var skill: int = clampi(game.bot_skill, 0, 2)
	var dist: float = t.position.distance_to(bpos)
	var bp: Vector2 = bpos + bvel * clampf(dist / 500.0, 0.0, 0.6) * [0.3, 0.7, 1.0][skill]
	bp = bp.clamp(FIELD.position + Vector2(BR, BR), FIELD.end - Vector2(BR, BR))
	# целимся в угол ворот, который дальше от вратаря
	var aim_y := 0.0
	var foe: Node2D = game.get_enemy_tank(id, their)
	if foe and foe.position.distance_to(their) < 300.0:
		aim_y = -signf(foe.position.y - their.y) * MOUTH * 0.45
	var want := (their + Vector2(0, aim_y) - bp).normalized()
	var to_ball: Vector2 = bp - t.position
	var align := to_ball.normalized().dot(want)
	var lead: bool = _roles.get(team, 0) == id
	var ab := false
	var goal: Vector2
	if lead or (dist < 200.0 and align > 0.5):
		if align > 0.8 and to_ball.length() < 240.0:
			goal = bp + want * 90.0        # толкаем
			ab = str(t.st.get("ability", "")) == "dash" and dist < 150.0 and align > 0.93
		else:
			goal = bp - want * (BR + t.radius + 34.0)   # заходим мячу за спину
			if align < 0.25 and to_ball.length() < 260.0:
				# мяч мешает: объезжаем его сбоку, а не толкаем к своим воротам
				var o := want.orthogonal()
				if o.dot(t.position - bp) < 0.0:
					o = -o
				goal = bp + o * (BR + t.radius + 50.0) - want * 40.0
	else:
		var danger := bp - own
		goal = own + danger.normalized() * clampf(danger.length() * 0.42, 90.0, 420.0)
	goal = goal.clamp(FIELD.position + Vector2(24, 24), FIELD.end - Vector2(24, 24))
	var fire := _ai_shoot(t, delta, team, own, their, skill)
	if t.ability_cd <= 0.0 and not ab and randf() < delta * 1.5:
		ab = _ai_ability(t)
	return _ai_drive(t, delta, goal) + [fire, false, ab]


func _ai_drive(t: CharacterBody2D, delta: float, goal: Vector2) -> Array:
	var st: Array = _stuck.get(t.peer_id, [0.0, 0.0, 1.0])
	_stuck[t.peer_id] = st
	if st[1] > 0.0:
		st[1] -= delta
		return [-1.0, st[2]]
	var d := t.position.distance_to(goal)
	if d < 26.0:
		st[0] = 0.0
		return [0.0, 0.0]
	if t.get_real_velocity().length() < 12.0 and game.can_act():
		st[0] += delta
		if st[0] > 0.8:
			st[0] = 0.0
			st[1] = 0.5
			st[2] = 1.0 if randf() < 0.5 else -1.0
	else:
		st[0] = 0.0
	var diff := wrapf((goal - t.position).angle() - t.rotation, -PI, PI)
	if absf(diff) > 2.0 and d < 280.0:
		diff = wrapf(diff + PI, -PI, PI)      # недалеко назад — задним ходом, без разворота
		return [-1.0 if absf(diff) < 0.9 else -0.2, clampf(diff * 3.0, -1.0, 1.0)]
	return [1.0 if absf(diff) < 0.8 else 0.2, clampf(diff * 3.0, -1.0, 1.0)]


## Бьём по мячу, если он полетит в чужие ворота или прочь от своих; иначе — по ближайшему врагу.
func _ai_shoot(t: CharacterBody2D, delta: float, team: int, own: Vector2, their: Vector2, skill: int) -> bool:
	var id: int = t.peer_id
	var left: float = float(_delay.get(id, 0.0)) - delta
	_delay[id] = left
	var target := Vector2.INF
	var tol: float = [0.2, 0.11, 0.07][skill]
	var bs: float = maxf(200.0, float(t.st.get("bullet_speed", 560.0)))
	var d: float = t.position.distance_to(bpos)
	if d < 560.0:
		var at := bpos + bvel * d / bs
		var dir := (at - t.position).normalized()
		var fwd := signf(their.x - own.x)
		if dir.x * fwd > 0.15:
			var y := at.y + dir.y / absf(dir.x) * absf(their.x - at.x)
			var on_goal: bool = absf(y - their.y) < MOUTH + [120.0, 60.0, 30.0][skill]
			var clear := absf(at.x - own.x) < FIELD.size.x * 0.45
			if on_goal or clear:
				target = at
	if target == Vector2.INF:
		var e: Node2D = game.get_enemy_tank(id, t.position)
		if e and t.position.distance_to(e.position) < 520.0:
			target = e.position
			# мяч на линии огня улетел бы к своим воротам — не стреляем
			var ray := (target - t.position).normalized()
			var along := (bpos - t.position).dot(ray)
			if along > 0.0 and along < t.position.distance_to(target) and absf((bpos - t.position).cross(ray)) < BR + 12.0:
				target = Vector2.INF
	if target == Vector2.INF:
		return false
	var want := (target - t.position).angle()
	t.turret_angle = rotate_toward(t.turret_angle, want, [2.5, 4.0, 6.0][skill] * delta)
	if left <= 0.0 and absf(wrapf(want - t.turret_angle, -PI, PI)) < tol:
		_delay[id] = randf_range(0.15, 0.5) * [1.8, 1.0, 0.55][skill]
		return true
	return false


func _ai_ability(t: CharacterBody2D) -> bool:
	var e: Node2D = game.get_enemy_tank(t.peer_id, t.position)
	var d := t.position.distance_to(e.position) if e else 9999.0
	var low: bool = t.hp < float(t.st["max_hp"]) * 0.6
	match str(t.st.get("ability", "block")):
		"repair", "aura": return low
		"pulse", "volley": return d < 200.0
		"mine": return d < 300.0
		"block", "shield", "mirror": return d < 320.0 and low
		"dash", "blink", "wall": return false   # рывок — только в мяч, остальное ботам тут мешает
	return d < 420.0


# ---------- Интерфейс ----------

func _team_col(t: int) -> Color:
	var ids: Array = game.team_members(t)
	return game.team_color(ids[0]) if not ids.is_empty() else Color.WHITE


func hud_text() -> String:
	var tids: Array = game.team_ids()
	if tids.size() < 2:
		return ""
	return tr("%s  %d  :  %d  %s") % [game._team_name(tids[0]), int(game.wins.get(tids[0], 0)),
		int(game.wins.get(tids[1], 0)), game._team_name(tids[1])] + (tr("     (до %d голов)   ") % game.wins_to_win() if game.wins_to_win() > 0 else tr("     (без конца)   ")) + clock_text(TIME - clock)


func under_hud(r: Rect2) -> bool:
	return r.has_point(_to_screen(ball.position)) or super(r)


func result_text(_winner: int) -> String:
	return _result


func pick_title() -> String:
	return "Вам забили — выберите карточку"


# ---------- Отрисовка ----------

func _roll(d: Vector2) -> void:
	if d.length() > 0.01:
		_rot = (Basis(Vector3(-d.y, d.x, 0.0).normalized(), d.length() / BR) * _rot).orthonormalized()


func _process(_delta: float) -> void:
	if not on:
		return
	queue_redraw()
	if _log_ball and live():
		# отладка сети (--ball-log): где этот экземпляр рисует мяч в каждом кадре
		print("[ball] %.4f %.1f %.1f %.1f" % [Time.get_unix_time_from_system(), ball.position.x, ball.position.y, bvel.length()])


func _draw() -> void:
	if not on or game.mode != "duel":
		return
	var f := FIELD
	var c := f.get_center()
	# бетонный бортик вокруг поля
	draw_rect(WORLD, Art.tone("3a4150"))
	draw_rect(WORLD.grow(-6), Art.tone("4d5668"))
	# газон полосами
	var n := 14
	var w := f.size.x / n
	var outline := PackedVector2Array([f.position + Vector2(CUT, 0), Vector2(f.end.x - CUT, f.position.y), Vector2(f.end.x, f.position.y + CUT),
		Vector2(f.end.x, f.end.y - CUT), Vector2(f.end.x - CUT, f.end.y), Vector2(f.position.x + CUT, f.end.y), Vector2(f.position.x, f.end.y - CUT), Vector2(f.position.x, f.position.y + CUT)])
	draw_colored_polygon(outline, Art.tone("3f8a45"))
	for i in range(1, n, 2):
		var x0 := f.position.x + i * w
		var y0 := _edge_y(x0)
		var y1 := _edge_y(x0 + w)
		var pts := PackedVector2Array([Vector2(x0, f.position.y + y0), Vector2(x0 + w, f.position.y + y1), Vector2(x0 + w, f.end.y - y1), Vector2(x0, f.end.y - y0)])
		if y0 != y1 and (y0 == 0.0 or y1 == 0.0):
			# излом среза внутри полосы
			var kx := f.position.x + CUT if y1 == 0.0 else f.end.x - CUT
			pts = PackedVector2Array([Vector2(x0, f.position.y + y0), Vector2(kx, f.position.y), Vector2(x0 + w, f.position.y + y1), Vector2(x0 + w, f.end.y - y1), Vector2(kx, f.end.y), Vector2(x0, f.end.y - y0)])
		draw_colored_polygon(pts, Art.tone("48974e"))
	# тень бортика падает на газон
	draw_colored_polygon(PackedVector2Array([outline[7], outline[0], outline[1], outline[1] + Vector2(0, 11), outline[0] + Vector2(6, 11), outline[7] + Vector2(9, 5)]), Color(0, 0, 0, 0.28))
	var white := Color(1, 1, 1, 0.75)
	draw_line(Vector2(c.x, f.position.y), Vector2(c.x, f.end.y), white, 4.0)
	draw_arc(c, 120.0, 0, TAU, 64, white, 4.0)
	draw_circle(c, 8.0, white)
	var tids: Array = game.team_ids()
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var g := goal_pos(side)
		var col := _team_col(tids[side]) if tids.size() > side else Color.WHITE
		# штрафная и цветная зона ворот
		draw_rect(Rect2(minf(g.x, g.x + s * 180.0), g.y - 230.0, 180.0, 460.0), white, false, 4.0)
		draw_rect(Rect2(minf(g.x, g.x + s * 70.0), g.y - MOUTH, 70.0, MOUTH * 2.0), Color(col, 0.28))
		draw_rect(Rect2(minf(g.x, g.x + s * 70.0), g.y - MOUTH, 70.0, MOUTH * 2.0), white, false, 3.0)
		# ворота: тёмное дно, сетка, рама цвета команды
		var net := Rect2(minf(g.x, g.x - s * NET), g.y - MOUTH, NET, MOUTH * 2.0)
		draw_rect(Rect2(net.position + Vector2(7, 9), net.size), Color(0, 0, 0, 0.35))
		draw_rect(net, Art.tone("1d2430"))
		var nc := Color(1, 1, 1, 0.33)
		if _goal_t >= 0.0 and _goal_side == side:
			nc = Color(1, 1, 1, 0.35 + 0.6 * absf(sin(_goal_t * 9.0)) * clampf(1.6 - _goal_t, 0.0, 1.0))
		var k := 13.0
		while k < net.size.y:
			draw_line(net.position + Vector2(0, k), net.position + Vector2(NET, k), nc, 1.5)
			k += 13.0
		k = 13.0
		while k < NET:
			draw_line(net.position + Vector2(k, 0), net.position + Vector2(k, net.size.y), nc, 1.5)
			k += 13.0
		var back := g.x - s * NET
		var frame := PackedVector2Array([Vector2(g.x, g.y - MOUTH), Vector2(back, g.y - MOUTH), Vector2(back, g.y + MOUTH), Vector2(g.x, g.y + MOUTH)])
		draw_polyline(frame, Art.tone("14181f"), 12.0)
		draw_polyline(frame, col, 7.0)
		draw_line(Vector2(g.x, g.y - MOUTH), Vector2(g.x, g.y + MOUTH), Color(1, 1, 1, 0.9), 5.0)
		for ps in [-1.0, 1.0]:
			var post := g + Vector2(0, ps * MOUTH)
			draw_circle(post + Vector2(3, 4), POST_R + 2.0, Color(0, 0, 0, 0.35))
			draw_circle(post, POST_R + 2.0, Art.tone("14181f"))
			draw_circle(post, POST_R, Art.tone("f4f4f4"))
	var line := outline.duplicate()
	line.append(outline[0])
	# боковые линии рисуем без проёма ворот
	for i in outline.size():
		var a := outline[i]
		var b := line[i + 1]
		if absf(a.x - b.x) < 1.0:
			var y_top := minf(a.y, b.y)
			var y_bot := maxf(a.y, b.y)
			draw_line(Vector2(a.x, y_top), Vector2(a.x, c.y - MOUTH - 11.0), Art.tone("232935"), 8.0)
			draw_line(Vector2(a.x, c.y + MOUTH + 11.0), Vector2(a.x, y_bot), Art.tone("232935"), 8.0)
		else:
			draw_line(a, b, Art.tone("232935"), 8.0)


## На сколько срез угла опускает край поля при данном x.
func _edge_y(x: float) -> float:
	return maxf(0.0, maxf(FIELD.position.x + CUT - x, x - FIELD.end.x + CUT))
