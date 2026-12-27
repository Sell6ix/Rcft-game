extends RefCounted
## Осторожность бота: замечает чужие облака, огонь и мины, объезжает их и выбирает, куда телепортироваться.
## Слабые боты замечают не всё и позже, поэтому попадаются чаще (массивы — по сложности: лёгкие, обычные, сложные).

const NOTICE := [0.4, 0.75, 1.0]     # какую долю опасных мест бот вообще замечает
const REACT := [0.8, 0.35, 0.12]     # через сколько секунд после появления
const SEE_R := 280.0
const LOOK := 130.0                  # на сколько вперёд смотрит при объезде
const PATIENCE := 3.0                # дольше не объезжаем: цель может лежать прямо у мины
const DODGE_RATE := [2.0, 4.0, 9.0]  # решений в секунду
const LEAVE_RATE := [1.0, 3.0, 6.0]
const HIDE_RATE := [1.0, 2.0, 4.0]
const STRIKE_RATE := [0.0, 0.6, 1.2]

var t: Node2D
var spots: Array = []                # замеченные опасности: [центр, радиус, которого должен избегать центр танка]
var _seen: Dictionary = {}           # имя опасности -> сколько секунд бот её видит
var _busy := 0.0
var _ignore := 0.0


func _init(tank: Node2D) -> void:
	t = tank


func skill() -> int:
	return clampi(t.game.bot_skill, 0, 2)


func update(dt: float) -> void:
	spots.clear()
	_ignore = maxf(0.0, _ignore - dt)
	var g: Node = t.game
	var now := {}
	for k in g.clouds:
		var c = g.clouds[k]
		if is_instance_valid(c) and g._poison_ok(t.peer_id, c.owner_id):
			_notice(k, c.position, c.radius + (t.radius * 0.7 + 6.0 if c.fire else t.radius * 0.5 + 10.0), now, dt)
	for k in g.mines:
		var m = g.mines[k]
		if is_instance_valid(m) and m.owner_id != t.peer_id and not g.same_team(m.owner_id, t.peer_id) and m.position.distance_to(t.position) < m.REVEAL:
			_notice(k, m.position, t.radius + g.MINE_TRIGGER + 10.0, now, dt)
	if g.mode == "arena" and g.teams.get(t.peer_id, 1) == 0:
		for d in g.arena.boss.danger():
			_notice(d[0], d[1], float(d[2]) + t.radius * 0.6, now, dt)
		if g.arena.boss.lab_dodge:
			_see_shots(now, dt)
	_seen = now
	if _ignore > 0.0:
		spots.clear()


## Только для проверки боссов (--boss-lab): бот уходит от замеченных снарядов, как это делает человек.
func _see_shots(now: Dictionary, dt: float) -> void:
	for b in t.game.bullet_layer.get_children():
		if b.get_script() != t.game.BulletScript or b.dead or t.game.same_team(b.owner_id, t.peer_id):
			continue
		var to: Vector2 = t.position - b.position
		var along: float = to.dot(b.dir)
		if along > -20.0 and along < 380.0:
			_notice("b%d" % b.get_instance_id(), b.position + b.dir * along, t.radius + 14.0, now, dt)


func _notice(key: String, pos: Vector2, r: float, now: Dictionary, dt: float) -> void:
	if pos.distance_to(t.position) > SEE_R + r:
		return
	now[key] = float(_seen.get(key, 0.0)) + dt
	# бросок постоянный для пары «бот — опасность»: не заметил сразу, значит не заметит и через кадр
	if now[key] >= REACT[skill()] and float(absi(hash([key, t.peer_id])) % 1000) < NOTICE[skill()] * 1000.0:
		spots.append([pos, r])


func inside(p: Vector2) -> bool:
	for s in spots:
		if p.distance_to(s[0]) < s[1]:
			return true
	return false


## Не заденет ли танк опасное место, если поедет в эту сторону.
func way_clear(ang: float, look: float) -> bool:
	var to: Vector2 = t.position + Vector2.RIGHT.rotated(ang) * minf(look, LOOK)
	for s in spots:
		if Geometry2D.get_closest_point_to_segment(s[0], t.position, to).distance_to(s[0]) < s[1]:
			return false
	return true


## Объезд затянулся — едем напрямик, иначе бот будет вечно кружить у мины.
func count_detour(dodging: bool, dt: float) -> void:
	_busy = _busy + dt if dodging else maxf(0.0, _busy - dt)
	if _busy > PATIENCE:
		_busy = 0.0
		_ignore = 1.5


## Бот стоит в опасном месте: направление самого быстрого выезда (можно и задним ходом). INF — некуда.
func escape_angle() -> float:
	var best := INF
	var bt := INF
	for i in 16:
		var a := TAU * i / 16.0
		var d := _exit_dist(a)
		var diff := absf(wrapf(a - t.rotation, -PI, PI))
		var time := d / float(t.st["speed"]) + minf(diff, PI - diff) / float(t.st["turn_speed"])
		if time < bt and t._ai_way_clear(a, d):
			bt = time
			best = a
	return best


func _exit_dist(ang: float) -> float:
	var d := 12.0
	while d < 240.0 and inside(t.position + Vector2.RIGHT.rotated(ang) * d):
		d += 12.0
	return d


# ---------- «Телепорт» ----------

## Стоит ли прыгать сейчас и куда. INF — не стоит.
func blink_target(delta: float, enemy: Node2D) -> Vector2:
	var sk := skill()
	var hp_k: float = t.hp / float(t.st["max_hp"])
	var d := t.position.distance_to(enemy.position)
	if randf() < delta * DODGE_RATE[sk] and _shot_hits(t.position, 190.0):
		return _pick("dodge", enemy)
	if randf() < delta * LEAVE_RATE[sk] and inside(t.position):
		return _pick("dodge", enemy)
	if randf() < delta * HIDE_RATE[sk] and hp_k < 0.45 and d < 400.0 and t.reload_left > 0.0 and _visible(enemy, t.position):
		return _pick("hide", enemy)
	if randf() < delta * STRIKE_RATE[sk] and hp_k > 0.55 and d < 600.0 and t.ammo > 0 and t.reload_left <= 0.0 \
			and not (t.game.mode == "arena" and t.game.arena.siege.on) and not _visible(enemy, t.position):
		return _pick("strike", enemy)
	return Vector2.INF


func _pick(why: String, enemy: Node2D) -> Vector2:
	var best := Vector2.INF
	var bs := -INF
	for i in 16:
		var p: Vector2 = t.blink_spot(TAU * i / 16.0)
		if p == Vector2.INF or inside(p) or _shot_hits(p, 400.0):
			continue
		var seen := _visible(enemy, p)
		var d := p.distance_to(enemy.position)
		# насколько далеко врагу доворачивать башню: 0 — прыгаем под ствол, 1 — за спину
		var flank := absf(wrapf((p - enemy.position).angle() - enemy.turret_angle, -PI, PI)) / PI
		var score := 0.0
		match why:
			"hide":
				if seen and d < t.position.distance_to(enemy.position) + 100.0:
					continue   # не спрячемся и не оторвёмся — прыжок впустую
				score = d / 10.0 - (50.0 if seen else 0.0)
			"strike":
				if not seen:
					continue
				score = 20.0 * flank - absf(d - 260.0) / 8.0
			_:
				score = 15.0 * flank - absf(d - 300.0) / 20.0
		if skill() == 0:
			score += randf() * 60.0
		if score > bs:
			bs = score
			best = p
	return best


func _visible(enemy: Node2D, p: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(enemy.position, p, 1)
	return t.get_world_2d().direct_space_state.intersect_ray(q).is_empty()


## Попадёт ли в эту точку уже летящий чужой снаряд (по прямой, не дальше reach).
func _shot_hits(p: Vector2, reach: float) -> bool:
	var g: Node = t.game
	for b in g.bullet_layer.get_children():
		if b.get_script() != g.BulletScript or b.dead or b.owner_id == t.peer_id or g.same_team(b.owner_id, t.peer_id):
			continue
		var to: Vector2 = p - b.position
		var ahead: float = to.dot(b.dir)
		if ahead > 0.0 and ahead < reach and absf(to.cross(b.dir)) < t.radius + b.radius + 4.0:
			return true
	return false
