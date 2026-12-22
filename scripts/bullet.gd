extends Node2D
## Снаряд. Движется лучом и отскакивает от стен.
## Каждый игрок симулирует снаряды у себя; попадания по танкам решает только хост.

var game: Node
var owner_id := 0
var dir := Vector2.RIGHT
var speed := 500.0
var damage := 30.0
var bounces_left := 2
var bounces_done := 0
var kick := 1.0           # «Футбол»: во сколько раз сильнее бьёт по мячу
var radius := 5.0
var explode := 0.0
var homing := 0.0
var color := Color.WHITE
var life := 0.0
var max_life := 6.0
var effects := false
var bounce_speed := 0.0   # накладывать эффекты карточек (лёд, огонь, отбрасывание)
var dead := false
var owner_immune := false
var split := 0
var pierce := false
var pen := 0         # «Полигон»: сколько чужих снарядов собьёт и полетит дальше (считает хост)
const PHASE_DMG := 0.5   # урон после прохода сквозь стену
var phase := 0        # сквозь сколько внутренних стен ещё пройдёт
var _phasing := false # сейчас внутри стены, которую проходит
var sticky := false   # «Липкая бомба»: прилипает к первой же стене
var power := 1.0      # «Заряд» и «Последний патрон»: усиленный выстрел
var venom := false   # ядовитый: зелёные капли в следе
var hit_ids: Array = []
var trail: Array = []
var catch_up := 0.0  # на сколько секунд снаряд «опоздал» по сети: догоняет за несколько кадров
var ray_mask := 1   # «Штурм»: + стены чужой команды (свои снаряд пролетает)
var accel := 0.0     # «Реактивные снаряды»: разгон в полёте
var speed_cap := 0.0
var gate_skip := -1   # портал, из которого только что вылетел
var warps := 0
var travel := 0.0    # пройденный путь (для «Снайперского прицела»)


func _physics_process(delta: float) -> void:
	if dead:
		return
	life += delta
	if life > max_life:
		die()
		return
	if homing > 0.0:
		var enemy: Node2D = game.get_enemy_tank(owner_id, position)
		if enemy:
			var want := (enemy.position - position).angle()
			var diff := wrapf(want - dir.angle(), -PI, PI)
			dir = dir.rotated(clampf(diff, -homing * delta, homing * delta))
	var step := delta
	if catch_up > 0.0:
		var extra := minf(catch_up, delta)
		catch_up -= extra
		step += extra
		life += extra
	if accel > 0.0 and speed < speed_cap:
		speed = minf(speed_cap, speed * (1.0 + accel * step))
	var remaining := speed * step
	travel += remaining
	var space := get_world_2d().direct_space_state
	var guard := 0
	var skip: Array[RID] = []   # блоки стены, которую проходит фазовый снаряд
	if game.live.on and not _phasing:
		position = game.live.push_shot(position)
	while remaining > 0.01 and guard < (12 if phase > 0 or _phasing else 4):
		guard += 1
		var to := position + dir * remaining
		var gate: Array = []
		if game.live.on:
			gate = _gate_ahead(to)
			if not gate.is_empty():
				to = gate[1]
		var q := PhysicsRayQueryParameters2D.create(position, to, ray_mask, skip)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			if not gate.is_empty():
				remaining -= position.distance_to(to)
				position = to
				if not _pass_gate(gate[0]):
					return
				continue
			position = to
			break
		if (phase > 0 or _phasing) and (hit.collider.has_method("set_hp") or hit.collider.has_meta("mover")):
			# край карты — не ящик, не блок и не движущаяся стена, сквозь него снаряд не пройдёт
			if not _phasing:
				phase -= 1
				_phasing = true
				damage *= PHASE_DMG
				game.spawn_fx(hit.position, 14.0, Color("a98aff"), 0.25, false)
			skip.append(hit.rid)
			continue
		remaining -= position.distance_to(hit.position)
		position = hit.position + hit.normal * 0.5
		var col: Object = hit.get("collider")
		if sticky:
			if multiplayer.is_server():
				game.host_bomb(position, owner_id, damage, 0)
			die()
			return
		var springy: bool = col != null and col.get("kind") == "wall"   # «Стена»: от неё снаряды отскакивают
		if springy and multiplayer.is_server():
			game.host_damage_prop(col.prop_id, damage, owner_id)
		if not springy and col != null and col.has_method("set_hp") and not col.is_queued_for_deletion():
			# ящик или бочка: снаряд застревает и наносит урон
			if multiplayer.is_server():
				game.host_damage_prop(col.prop_id, damage, owner_id)
				if effects:
					game.host_cloud(position, owner_id)
			die()
			return
		if bounces_left <= 0:
			if effects and multiplayer.is_server():
				game.host_cloud(position, owner_id)
			die()
			return
		bounces_left -= 1
		bounces_done += 1
		speed *= 1.0 + bounce_speed
		dir = dir.bounce(hit.normal).normalized()
		if split > 0:
			_split()
		game.spawn_fx(position, 8.0, color, 0.15, true)
		Sfx.play("bounce", position, -8.0)
	if _phasing:
		var pq := PhysicsPointQueryParameters2D.new()
		pq.position = position
		pq.collision_mask = ray_mask
		if space.intersect_point(pq, 1).is_empty():
			_phasing = false
			game.spawn_fx(position, 14.0, Color("a98aff"), 0.25, false)
	trail.push_front(position)
	if trail.size() > 6:
		trail.pop_back()
	if game.football.on and game.football.bullet_touch(self):
		return
	if multiplayer.is_server():
		game.host_check_bullet(self)
	queue_redraw()


func _gate_ahead(to: Vector2) -> Array:
	if gate_skip >= 0 and position.distance_to(game.live.gates[gate_skip]) > game.live.GATE_SHOT + 0.1:
		gate_skip = -1
	if warps >= game.live.MAX_WARPS:
		return []
	return game.live.gate_on_path(position, to, gate_skip)


## Портал переносит снаряд как есть: то же направление, скорость и смещение от центра.
## false — на входе он попал в танк.
func _pass_gate(i: int) -> bool:
	if multiplayer.is_server():
		var was := position
		game.host_check_bullet(self)
		if dead or position != was:
			return false   # попал или отражён
	var g: Array = game.live.gates
	position += g[i ^ 1] - g[i]
	gate_skip = i ^ 1
	warps += 1
	trail.clear()
	game.live.shot_fx(i)
	return true


## «Кассета»: два дополнительных снаряда; имена детерминированы, чтобы хост мог их удалять у всех.
func _split() -> void:
	split = 0
	for k in 2:
		var b: Node2D = get_script().new()
		b.ray_mask = ray_mask
		b.name = "%s_s%d" % [name, k]
		b.game = game
		b.owner_id = owner_id
		b.owner_immune = true  # осколки не ранят стрелка
		b.dir = dir.rotated(-0.45 if k == 0 else 0.45)
		b.position = position
		b.speed = speed
		b.damage = damage * 0.85
		b.bounces_left = bounces_left
		b.bounces_done = bounces_done
		b.radius = radius * 0.75
		b.explode = explode * 0.6
		b.homing = homing
		b.gate_skip = gate_skip
		b.warps = warps
		b.pierce = pierce
		b.color = color
		get_parent().add_child(b)


func die() -> void:
	if dead:
		return
	dead = true
	if explode > 0.0:
		game.spawn_fx(position, explode, color, 0.35, true)
		game.spawn_fx(position, explode * 1.3, Color.WHITE, 0.25, false)
		Sfx.play("boom", position)
		game.shake(8.0, position)
		if multiplayer.is_server():
			game.host_explosion(position, owner_id, damage * 0.7, explode, -1)
	queue_free()


var _hostile := -1   # -1 ещё не знаем, 0 свой, 1 вражеский (для обводки в режиме дальтоников)


func _draw_cb_ring() -> void:
	if not Profile.colorblind or game == null:
		return
	if _hostile < 0:
		var me := multiplayer.get_unique_id()
		_hostile = 0 if owner_id == me or game.same_team(owner_id, me) else 1
	if _hostile == 1:
		draw_arc(Vector2.ZERO, radius + 2.5, 0, TAU, 14, Color(0, 0, 0, 0.9), 2.5)
		draw_arc(Vector2.ZERO, radius + 4.5, 0, TAU, 14, Color(1, 1, 1, 0.85), 1.5)


func _draw() -> void:
	_draw_cb_ring()
	if power > 1.4:
		draw_circle(Vector2.ZERO, radius + 3.5, Color(1.0, 0.85, 0.25, 0.55))
	if phase > 0 or _phasing:
		draw_arc(Vector2.ZERO, radius + 3.0, 0, TAU, 14, Color("a98aff"), 2.0)
	if sticky:
		for i in 3:
			draw_circle(Vector2.RIGHT.rotated(life * 9.0 + TAU * i / 3.0) * (radius + 1.0), radius * 0.45, Color("7a2a1a"))
	if venom:
		for i in range(1, trail.size(), 2):
			var side := dir.orthogonal() * radius * (0.7 if i % 4 == 1 else -0.7)
			draw_circle(to_local(trail[i]) + side, radius * 0.5, Color(game.POISON_COL, 0.8 - 0.1 * i))
	if Art.enabled():
		for i in trail.size():
			var c2 := color
			c2.a = 0.25 * (1.0 - float(i) / trail.size())
			draw_circle(to_local(trail[i]), radius * 0.8 * (1.0 - 0.1 * i), c2)
		Art.draw_part(self, "bullet", Vector2.ZERO, dir.angle(), radius / 5.0, color, 0.0)
		return
	for i in trail.size():
		var c := color
		c.a = 0.35 * (1.0 - float(i) / trail.size())
		draw_circle(to_local(trail[i]), radius * (1.0 - 0.1 * i), c)
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius * 0.5, Color(1, 1, 1, 0.9))


## «Отражатель»: снаряд летит обратно и теперь принадлежит отразившему.
func reflect(new_owner: int, pos: Vector2, new_dir: Vector2, col: Color) -> void:
	owner_id = new_owner
	position = pos
	dir = new_dir
	color = col
	trail.clear()
	life = 0.0
	bounces_done = 0
	owner_immune = true
	effects = false   # эффекты карточек стрелка на него самого не переходят
	venom = false
	sticky = false
	phase = 0
	hit_ids.clear()
	gate_skip = -1
	warps = 0
	_hostile = -1
	ray_mask = 1 | game.enemy_wall_bits(new_owner)
