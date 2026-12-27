extends CharacterBody2D
## Танк. Своим танком управляет его владелец и рассылает позицию остальным.
## Танками ботов управляет хост.
## В режиме «Арена» танк растёт с уровнем и тянет за собой вагоны-турели.

const BASE_RADIUS := 18.0
const WAGON_SPACING := 30.0
const WAGON_COOLDOWN := 1.6
const WAGON_RANGE := 420.0

var game: Node
var peer_id := 0
var display_name := ""
var marker := -1            # значок-фигура для режима дальтоников (game.team_marker)
var skin := "plain"
var cos: Dictionary = {}     # второй цвет, эмблема, выхлоп, вымпел (из профиля)
var color := Color.WHITE
var st: Dictionary = {}
var hp := 100.0
var shield_left := 0
var ammo := 3
var reload_left := 0.0
var cooldown_left := 0.0
var turret_angle := 0.0
var dead := false
var use_ai := false
var hit_flash := 0.0
var boosting := false        # ускорение за счёт энергии (арена)
var protect_left := 0.0      # защита после появления
var overdrive_left := 0.0    # бонус из ящика
var ability_cd := 0.0        # перезарядка активной способности
var block_left := 0.0        # «Блок»: неуязвимость
var slow_left := 0.0         # замедление (ледяные снаряды)
var slow_amt := 0.0
var nitro_left := 0.0        # «Гонки»: нитро
var spin_left := 0.0         # «Гонки»: оглушён (крутится)
var _slide := Vector2.ZERO   # скольжение на льду
# «Гонки»: разгон, занос с мини-турбо, поток за соперником, прыжок с трамплина
var race_speed := 0.0        # скорость вдоль корпуса: разгоняется и тормозит, а не появляется сразу
var drifting := false
var drift_t := 0.0           # сколько копится занос (уровень мини-турбо)
var drift_dir := 0.0
var drafting := false        # едем в потоке за соперником
var draft_t := 0.0
var _draft_ready := false
var air_left := 0.0          # в воздухе после трамплина
var air_total := 0.0
var _air_vel := Vector2.ZERO
const DRIFT_LV := [0.55, 1.2, 2.0]          # секунды заноса до уровней мини-турбо
const DRIFT_BOOST := [0.0, 0.45, 0.8, 1.2]  # секунды нитро за уровень
const DRIFT_COL := [Color(1, 1, 1, 0.5), Color("5ec8ff"), Color("ffa23a"), Color("d27aff")]
var adren_left := 0.0        # «Адреналин»: ускорение после попадания
var burn_left := 0.0         # горит (для отрисовки; урон считает хост)
var poison_left := 0.0       # отравлен (для отрисовки; урон считает хост)
var poison_pending := 0.0    # сколько здоровья яд ещё снимет
var _poison_t := 0.0
var reflect_left := 0.0      # «Отражатель»
var phoenix_used := false    # «Феникс» уже сработал в этой жизни
var phoenix_left := 0.0      # с: только что ожил, вокруг горят крылья
var charge := 0.0            # «Заряд»: 0..1
var carry := Vector2.ZERO    # скорость, с которой танк толкает движущаяся стена
var gate_from := Vector2.INF # где был в прошлом кадре (для порталов)
var gate_lock := false       # только что из портала: пока не отъедет, назад не затянет
var _ai_gate_cd := 0.0
var run_t := 0.0             # «Огненный след»: сколько секунд едем без остановки
var _ai_charging := false
var push := Vector2.ZERO     # отбрасывание
var stamina := 2.0           # запас ускорения Призрака
var is_leader := false
var size_k := 1.0
var radius := BASE_RADIUS
var wagons := 0
var wagons_lost := 0   # оборона: сбитые вагончики (возвращаются между волнами)
var trail: Array = []             # история позиций (новые в начале)
var wagon_positions: Array = []
var _wagon_cd: Array = []

var _target_pos := Vector2.ZERO
var _target_rot := 0.0
var _target_turret := 0.0
var _target_vel := Vector2.ZERO
var _since_sync := 0.0
var _last_seq := -1
var _last_sender := 0
var _lat := 0.0
var _shape: CircleShape2D
var _last_track := Vector2.INF
var _sync_flip := false

# память бота
var _ai_sense: RefCounted = preload("res://scripts/bot_sense.gd").new(self)
var _ai_escape := INF        # стоим в опасном месте: куда выезжать (INF — всё спокойно)
var _ai_goal := Vector2.ZERO
var _ai_goal_timer := 0.0
var _ai_fire_delay := 0.0
var _ai_steer_timer := 0.0
var _ai_detour := 0.0        # на сколько отклониться от прямой к цели, чтобы объехать препятствие
var _ai_side := 1.0          # с какой стороны объезжаем: не меняем без нужды, иначе бот мечется


func setup(p_game: Node, p_id: int, p_color: Color, p_stats: Dictionary, pos: Vector2, rot: float, p_ai: bool) -> void:
	game = p_game
	peer_id = p_id
	color = p_color
	use_ai = p_ai
	name = "Tank_%d" % p_id
	reset_state(p_stats, pos, rot)


func reset_state(p_stats: Dictionary, pos: Vector2, rot: float) -> void:
	st = p_stats
	position = pos
	rotation = rot
	turret_angle = rot
	_target_pos = pos
	_target_rot = rot
	_target_turret = rot
	_target_vel = Vector2.ZERO
	_since_sync = 0.0
	wagons_lost = 0
	gate_from = pos
	gate_lock = false
	ability_cd = 0.0
	block_left = 0.0
	reflect_left = 0.0
	charge = 0.0
	run_t = 0.0
	hp = st["max_hp"]
	shield_left = int(st["shield"])
	ammo = int(st["ammo"])
	reload_left = 0.0
	cooldown_left = 0.0
	dead = false
	phoenix_used = false
	phoenix_left = 0.0
	boosting = false
	overdrive_left = 0.0
	adren_left = 0.0
	nitro_left = 0.0
	spin_left = 0.0
	_slide = Vector2.ZERO
	race_speed = 0.0
	drifting = false
	drift_t = 0.0
	drafting = false
	draft_t = 0.0
	_draft_ready = false
	air_left = 0.0
	slow_left = 0.0
	burn_left = 0.0
	set_poison(0.0, 0.0)
	push = Vector2.ZERO
	protect_left = 4.0 if game.mode == "arena" else 0.0  # первый выстрел оставляет от неё секунду
	_ai_fire_delay = 0.6 + 0.1 * (absi(peer_id) % 6)   # человек после «В БОЙ!» ещё только наводит — бот не стреляет в тот же миг
	_ai_goal = pos
	trail = [pos]
	set_growth(1.0, 0)


## Огненные крылья сразу после оживления: пока они горят, танк неуязвим.
func _draw_phoenix_wings() -> void:
	var k := size_k * (1.0 + 0.08 * sin(phoenix_left * 22.0))
	var a := clampf(phoenix_left / 0.4, 0.0, 1.0)   # к концу защиты гаснут
	for side in [-1.0, 1.0]:
		for layer in [[1.0, Color("d9480f")], [0.74, Color("ff9a2a")], [0.46, Color("ffe27a")]]:
			var pts := PackedVector2Array()
			for p in [Vector2(14, 12), Vector2(34, 16), Vector2(44, 4), Vector2(56, 0), Vector2(60, -16), Vector2(74, -26), Vector2(70, -46), Vector2(46, -36), Vector2(24, -16)]:
				pts.append((Vector2(14, -4) + (p - Vector2(14, -4)) * float(layer[0])) * Vector2(side, 1.0) * k)
			draw_colored_polygon(pts, Color(layer[1], 0.85 * a))
			if layer[0] == 1.0:
				pts.append(pts[0])
				draw_polyline(pts, Color(0.2, 0.05, 0.0, 0.9 * a), 2.5)


func set_poison(left: float, pending: float) -> void:
	poison_left = left
	poison_pending = pending if left > 0.0 else 0.0


func set_growth(k: float, p_wagons: int) -> void:
	size_k = k
	radius = BASE_RADIUS * k
	if _shape:
		_shape.radius = radius
	wagons = p_wagons
	while _wagon_cd.size() < wagons:
		_wagon_cd.append(randf_range(0.3, WAGON_COOLDOWN))
	_update_wagons()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 2 | game.enemy_wall_bits(peer_id)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var cs := CollisionShape2D.new()
	_shape = CircleShape2D.new()
	_shape.radius = radius
	cs.shape = _shape
	add_child(cs)


func is_local() -> bool:
	if game.ai_driven(peer_id):
		return multiplayer.is_server()
	return peer_id == multiplayer.get_unique_id()


func _physics_process(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta)
	protect_left = maxf(0.0, protect_left - delta)
	phoenix_left = maxf(0.0, phoenix_left - delta)
	overdrive_left = maxf(0.0, overdrive_left - delta)
	adren_left = maxf(0.0, adren_left - delta)
	nitro_left = maxf(0.0, nitro_left - delta)
	spin_left = maxf(0.0, spin_left - delta)
	if air_left > 0.0:
		air_left -= delta
		if air_left <= 0.0:
			_land()
	ability_cd = maxf(0.0, ability_cd - delta)
	block_left = maxf(0.0, block_left - delta)
	slow_left = maxf(0.0, slow_left - delta)
	burn_left = maxf(0.0, burn_left - delta)
	poison_left = maxf(0.0, poison_left - delta)
	_poison_t += delta
	reflect_left = maxf(0.0, reflect_left - delta)
	if dead:
		queue_redraw()
		return
	if is_local():
		_local_control(delta)
	if int(st.get("fire_trail", 0)) > 0:
		var v: float = ((get_real_velocity() if is_local() else _target_vel) - game.live.belt_at(position)).length()   # лента разгона не даёт
		run_t = minf(1.5, run_t + delta) if v > float(st["speed"]) * 0.6 else maxf(0.0, run_t - delta * 5.0)
	_record_trail()
	_record_tracks()
	queue_redraw()


# Чужие танки сглаживаются каждый кадр отрисовки (а не 60 раз в секунду)
# и предсказываются по скорости между пакетами — меньше рывков и задержки.
func _process(delta: float) -> void:
	if game == null or dead or is_local():
		return
	_since_sync += delta
	# состояние пришло с опозданием _lat: продлеваем движение на это время (не дальше 0,3 с)
	var pred := _target_pos + _target_vel * minf(_since_sync + _lat, 0.3)
	if position.distance_to(pred) > 250.0:
		position = pred  # телепорт/респаун — без «пролёта» через карту
	else:
		position = position.lerp(pred, 1.0 - exp(-delta * 18.0))
	var k := 1.0 - exp(-delta * 20.0)
	rotation = lerp_angle(rotation, _target_rot, k)
	turret_angle = lerp_angle(turret_angle, _target_turret, k)


func _record_tracks() -> void:
	if _last_track == Vector2.INF or position.distance_to(_last_track) > 60.0:
		_last_track = position
		return
	if position.distance_to(_last_track) < 8.0:
		return
	if game.live.belt_at(position) != Vector2.ZERO:
		_last_track = position   # на ленте следов не остаётся
		return
	var side := Vector2(0, 14.0 * size_k).rotated(rotation)
	if Profile.fx_low:
		_last_track = position
		return
	game.tracks.add(_last_track + side, position + side)
	game.tracks.add(_last_track - side, position - side)
	_last_track = position


func _record_trail() -> void:
	if trail.is_empty() or position.distance_to(trail[0]) >= 4.0:
		trail.push_front(position)
		var keep := int((wagons + 1) * WAGON_SPACING * size_k / 4.0) + 4
		while trail.size() > keep:
			trail.pop_back()
	_update_wagons()


func _update_wagons() -> void:
	wagon_positions.clear()
	var alive_w := maxi(0, wagons - wagons_lost)
	if alive_w == 0 or trail.is_empty():
		return
	# идём по истории позиций и ставим вагоны через равные промежутки
	var need := WAGON_SPACING * size_k
	var acc := 0.0
	var prev: Vector2 = position
	var i := 0
	for p in trail:
		acc += prev.distance_to(p)
		prev = p
		while acc >= need * (wagon_positions.size() + 1) and wagon_positions.size() < alive_w:
			wagon_positions.append(p)
		i += 1
		if wagon_positions.size() >= alive_w:
			break
	while wagon_positions.size() < alive_w:
		wagon_positions.append(trail[trail.size() - 1])


func _local_control(delta: float) -> void:
	var fwd := 0.0
	var turn := 0.0
	var want_fire := false
	var want_reload := false
	var want_boost := false
	var want_ability := false
	if use_ai:
		var r: Array = _ai_think(delta)
		fwd = r[0]
		turn = r[1]
		want_fire = r[2]
		want_boost = r[3]
		want_ability = r[4]
	elif game.pause_open or game.pad_nav.blocks_tank():
		fwd = 0.0
		turn = 0.0
		want_fire = false
		want_boost = false
	else:
		fwd = Input.get_action_strength("move_fwd") - Input.get_action_strength("move_back")
		turn = Input.get_action_strength("turn_right") - Input.get_action_strength("turn_left")
		if fwd < 0.0:
			turn = -turn  # задний ход как у машины
		var pad: Vector2 = game.ControlsScript.pad_aim()
		if pad != Vector2.ZERO:
			turret_angle = pad.angle()
			game.pad_aiming = true
		elif not game.pad_aiming:
			turret_angle = (get_global_mouse_position() - global_position).angle()
		var busy: bool = game.emotes.eats_fire()
		want_fire = Input.is_action_pressed("fire") and not busy and not (game.mode == "arena" and game.arena.submode == "siege" and game.arena.siege.tool != "")
		want_reload = Input.is_action_just_pressed("reload")
		want_boost = Input.is_action_pressed("boost")
		want_ability = Input.is_action_just_pressed("ability") and not game.card_screen_open() and not busy

	if not game.can_act():
		fwd = 0.0
		turn = 0.0
		want_fire = false
		want_ability = false
	var racing: bool = game.race.on and game.mode == "duel"
	if racing:
		# в гонке нет обычной стрельбы: ЛКМ / E — применить предмет из капсулы
		var use_item: bool = want_ability or (not use_ai and Input.is_action_just_pressed("fire") and not game.card_screen_open() and not game.emotes.eats_fire())
		if use_ai:
			use_item = want_fire
		want_fire = false
		want_ability = false
		if use_item and game.can_act() and spin_left <= 0.0:
			game.race.local_use(self)
		if spin_left > 0.0:
			fwd *= 0.1
			turn = 0.0
			rotation += 9.0 * delta
	if want_ability and ability_cd <= 0.0:
		_use_ability()

	var was_boost := boosting
	if racing:
		boosting = nitro_left > 0.0
	elif int(st.get("boost_cheap", 0)) > 0:
		boosting = want_boost and fwd > 0.0 and game.mode == "arena" and stamina > 0.0 and (stamina > 0.6 or was_boost)
		stamina = maxf(0.0, stamina - delta) if boosting else minf(2.0, stamina + delta * 0.4)
	else:
		boosting = want_boost and fwd > 0.0 and game.can_boost(peer_id)
	if boosting and not was_boost and not use_ai:
		Sfx.play("boost", position, -6.0)
	var od := 0.5 if overdrive_left > 0.0 else 1.0
	var spd_mult := (1.65 if boosting else 1.0) * (1.2 if overdrive_left > 0.0 else 1.0) * (1.0 + float(st.get("adrenaline", 0.0)) if adren_left > 0.0 else 1.0)
	var surf := ""
	if racing:
		spd_mult *= game.race.SPEED_K
		surf = game.race.surface_at(position)
		var rough: bool = int(st.get("all_terrain", 0)) == 0
		if surf == "pad":
			nitro_left = maxf(nitro_left, 0.6)
			boosting = true
		elif surf == "mud" and rough:
			spd_mult *= 0.5
		elif surf == "ice" and rough:
			turn *= 0.55
	if not boosting and is_blazing():
		spd_mult *= 1.2
	if slow_left > 0.0:
		spd_mult *= 1.0 - slow_amt
	if racing:
		_race_drive(delta, fwd, turn, want_boost, spd_mult, surf)
	else:
		_plain_drive(delta, fwd, turn, spd_mult, surf)

	cooldown_left = maxf(0.0, cooldown_left - delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			ammo = int(st["ammo"])
	elif want_reload and ammo < int(st["ammo"]):
		reload_left = float(st["reload"]) * od
	var can_fire := cooldown_left <= 0.0 and ammo > 0 and reload_left <= 0.0
	var power := 1.0
	if float(st.get("charge", 0.0)) > 0.0:
		# «Заряд»: копится, пока держат выстрел; отпустили или накопился полностью — стреляем.
		# Поэтому обычное удержание по-прежнему стреляет само, просто полными зарядами.
		_ai_charging = use_ai and can_fire and game.can_act() and (_ai_charging or want_fire)
		var hold := _ai_charging if use_ai else want_fire
		want_fire = false
		if not can_fire or not game.can_act() or (game.pause_open and not use_ai):
			charge = 0.0
		elif hold:
			charge = minf(1.0, charge + delta / (CHARGE_TIME * clampf(float(st["cooldown"]) / 0.3, 0.4, 1.5) * od))
			want_fire = charge >= 1.0
		else:
			want_fire = charge > 0.0
		power += float(st["charge"]) * charge
	if want_fire and can_fire:
		ammo -= 1
		charge = 0.0
		_ai_charging = false
		if ammo == 0 and int(st["ammo"]) >= 2:
			power *= float(st.get("last_shot", 1.0))
		var rage_k := 1.0
		if int(st.get("rage", 0)) > 0:
			rage_k = 0.4 + 0.6 * clampf(hp / float(st["max_hp"]), 0.0, 1.0)
		cooldown_left = float(st["cooldown"]) * od * rage_k
		game.local_fire(self, -1, muzzle_position(), turret_angle, power)
		if ammo <= 0:
			reload_left = float(st["reload"]) * od

	if game.can_act():
		_wagons_fire(delta)

	_sync_flip = not _sync_flip
	if _sync_flip:
		# номер = время процесса отправителя: растёт всегда, даже если танк пересоздан в новом раунде
		game.rpc_tank_sync.rpc(peer_id, Time.get_ticks_usec(), position, rotation, turret_angle, boosting, get_real_velocity() + carry, charge)  # 30 раз в секунду


## Обычная езда (все режимы, кроме гонок): скорость сразу, лёд — скольжение.
func _plain_drive(delta: float, fwd: float, turn: float, spd_mult: float, surf: String) -> void:
	rotation += turn * float(st["turn_speed"]) * delta * (1.0 - slow_amt * 0.5 if slow_left > 0.0 else 1.0)
	velocity = Vector2.RIGHT.rotated(rotation) * fwd * float(st["speed"]) * spd_mult + push
	if game.live.on and game.can_act():
		velocity += game.live.belt_at(position)
	if surf == "ice" and int(st.get("all_terrain", 0)) == 0:
		velocity = _slide.lerp(velocity, minf(1.0, 2.2 * delta))  # лёд: танк скользит
	_slide = velocity
	push = push.move_toward(Vector2.ZERO, 1800.0 * delta)
	move_and_slide()


## «Гонки»: разгон и торможение, занос (Shift + поворот) копит мини-турбо, поток за соперником ускоряет,
## трамплин подбрасывает над ограждениями.
func _race_drive(delta: float, fwd: float, turn: float, want_drift: bool, spd_mult: float, surf: String) -> void:
	if air_left > 0.0:
		velocity = _air_vel   # в воздухе не рулим: летим, куда подбросило
		move_and_slide()
		return
	var base: float = float(st["speed"]) * float(game.race.SPEED_K)
	var top := float(st["speed"]) * spd_mult
	# поток: держимся прямо за соперником — быстрее, а выйдя из потока — короткий рывок
	drafting = spin_left <= 0.0 and fwd > 0.5 and _in_draft()
	if drafting:
		draft_t += delta
		if draft_t > 0.5:
			top *= 1.22
			_draft_ready = true
	else:
		draft_t = 0.0
		if _draft_ready:
			_draft_ready = false
			nitro_left = maxf(nitro_left, 0.55)
			if game.autotest:
				game.race.drafts[peer_id] = int(game.race.drafts.get(peer_id, 0)) + 1
	var target := fwd * top
	var acc: float = base * (2.3 if absf(target) > absf(race_speed) else 3.2)
	race_speed = move_toward(race_speed, target, acc * delta)
	# занос
	var fast: bool = race_speed > base * 0.55
	if not drifting and want_drift and fast and absf(turn) > 0.3 and spin_left <= 0.0:
		drifting = true
		drift_t = 0.0
		drift_dir = signf(turn)
	if drifting:
		if spin_left > 0.0 or race_speed < base * 0.35:
			drifting = false   # врезался или оглушили — турбо сгорает
			drift_t = 0.0
		elif not want_drift:
			drifting = false
			var lv := drift_level()
			if lv > 0:
				nitro_left = maxf(nitro_left, DRIFT_BOOST[lv] * float(st.get("nitro_k", 1.0)))
				game.spawn_fx(position, 26.0 + 8.0 * lv, DRIFT_COL[lv], 0.25, false)
				if not use_ai:
					Sfx.play("boost", position, -4.0)
				if game.autotest:
					game.race.drifts[peer_id] = int(game.race.drifts.get(peer_id, 0)) + 1
			drift_t = 0.0
		elif surf != "mud":
			# поворачиваем в сторону заноса: внутрь — копим быстрее, наружу — медленнее
			drift_t += delta * (0.55 + 0.6 * maxf(0.0, turn * drift_dir))
	var tk := 1.55 if drifting else 1.0
	if drifting:
		turn = clampf(turn + drift_dir * 0.35, -1.0, 1.0)   # в заносе танк сам подворачивает внутрь
	rotation += turn * float(st["turn_speed"]) * tk * delta * (1.0 - slow_amt * 0.5 if slow_left > 0.0 else 1.0)
	var want := Vector2.RIGHT.rotated(rotation) * race_speed
	var grip := 14.0
	if drifting:
		grip = 3.2      # корпус смотрит в поворот, а танк ещё скользит по старой траектории
	elif surf == "ice" and int(st.get("all_terrain", 0)) == 0:
		grip = 2.2
	velocity = _slide.lerp(want, minf(1.0, grip * delta)) + push
	_slide = velocity - push
	push = push.move_toward(Vector2.ZERO, 1800.0 * delta)
	move_and_slide()
	# упёрлись в ограждение — скорость теряется
	var real := get_real_velocity().length()
	if real < absf(race_speed) * 0.6:
		race_speed = signf(race_speed) * (real + 20.0)
		_slide = get_real_velocity()


func drift_level() -> int:
	var lv := 0
	for i in DRIFT_LV.size():
		if drift_t >= DRIFT_LV[i]:
			lv = i + 1
	return lv


## Прямо впереди (по курсу) едет соперник в ту же сторону — мы в его потоке.
func _in_draft() -> bool:
	var f := Vector2.RIGHT.rotated(rotation)
	for o in game.tanks.values():
		if o == self or o.dead or o.air_left > 0.0:
			continue
		var rel: Vector2 = o.position - position
		var ahead := rel.dot(f)
		if ahead < 45.0 or ahead > 260.0 or absf(rel.cross(f)) > 34.0:
			continue
		var ov: Vector2 = o.get_real_velocity() if o.is_local() else o._target_vel
		if ov.length() > 80.0 and ov.normalized().dot(f) > 0.6:
			return true
	return false


## Трамплин: летим над ограждениями (без столкновений), танк на экране «подпрыгивает».
func start_air(dur: float, vel: Vector2) -> void:
	air_left = dur
	air_total = dur
	_air_vel = vel
	drifting = false
	drift_t = 0.0
	collision_mask = 0
	collision_layer = 0
	if is_local():
		race_speed = vel.length()
		_slide = vel
	Sfx.play("boost", position, -8.0)


func _land() -> void:
	air_left = 0.0
	collision_layer = 2
	collision_mask = 1 | 2 | game.enemy_wall_bits(peer_id)
	if is_local():
		# приземлились на ограждение — выталкиваем вперёд по ходу (или назад), чтобы не застрять
		var dir := _air_vel.normalized() if _air_vel.length() > 1.0 else Vector2.RIGHT.rotated(rotation)
		if test_move(global_transform, Vector2.ZERO):
			for k in range(1, 16):
				for sgn in [1.0, -1.0]:
					var off: Vector2 = dir * sgn * k * 12.0
					var tf := global_transform
					tf.origin += off
					if not test_move(tf, Vector2.ZERO):
						position += off
						_slide = _air_vel
						game.spawn_fx(position, 34.0, Color(0.8, 0.75, 0.65), 0.3, false)
						return
	game.spawn_fx(position, 34.0, Color(0.8, 0.75, 0.65), 0.3, false)
	Sfx.play("hit", position, -12.0)


const CHARGE_TIME := 0.7


func _wagons_fire(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	for i in wagon_positions.size():
		_wagon_cd[i] -= delta
		if _wagon_cd[i] > 0.0:
			continue
		var wp: Vector2 = wagon_positions[i]
		var enemy: Node2D = game.get_enemy_tank(peer_id, wp)
		if enemy == null or wp.distance_to(enemy.position) > WAGON_RANGE:
			continue
		var q := PhysicsRayQueryParameters2D.create(wp, enemy.position, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		_wagon_cd[i] = WAGON_COOLDOWN / float(st.get("wagon_rate", 1.0))
		game.local_fire(self, i, wp, (enemy.position - wp).angle())


# "unreliable" + номер пакета: в Steam "unreliable_ordered" превращается в надёжную доставку,
# и одна потерянная посылка задерживает все следующие (рывки). Старые пакеты просто отбрасываем.
func sync_state(seq: int, p: Vector2, r: float, ta: float, boost: bool, v: Vector2, ch: float) -> void:
	var expected := 1 if game.ai_driven(peer_id) else peer_id
	var sender := multiplayer.get_remote_sender_id()
	if sender != expected:
		return
	if sender != _last_sender:
		_last_sender = sender  # управление перешло к хосту (игрок вышел) — нумерация с нуля
		_last_seq = -1
	if seq <= _last_seq:
		return  # опоздавший пакет
	_last_seq = seq
	_lat = Net.latency_from(sender)
	if game.diag:
		game.diag.on_sync(peer_id, sender, position.distance_to(p + v * _lat))
	_target_pos = p
	_target_vel = v
	_since_sync = 0.0
	_target_rot = r
	_target_turret = ta
	boosting = boost
	charge = ch


## Игрок вернулся: танк от бота хоста снова переходит к владельцу.
func release_to_owner() -> void:
	use_ai = false
	boosting = false
	_target_pos = position
	_target_rot = rotation
	_target_turret = turret_angle
	_target_vel = Vector2.ZERO
	_since_sync = 0.0
	_last_seq = -1  # после перезапуска игры его часы идут с нуля


func muzzle_position() -> Vector2:
	return position + Vector2.RIGHT.rotated(turret_angle) * 12.0 * size_k


# ---------- Бот ----------

func _ai_think(delta: float) -> Array:
	if game.tutorial.on and peer_id < 0:
		return game.tutorial.ai(self, delta)
	if game.football.on:
		return game.football.ai(self, delta)
	var enemy: Node2D = game.get_enemy_tank(peer_id, position)
	var fire := false
	var fire_range := float(st.get("bullet_speed", 560.0)) * minf(1.2, float(st.get("bullet_life", 6.0)) * 0.9) if float(st.get("bullet_life", 6.0)) < 2.0 else 700.0
	var skill: int = clampi(game.bot_skill, 0, 2)
	var poly: bool = game.mode == "arena" and game.arena.submode == "poly"
	var aim := Vector2.ZERO
	if enemy:
		aim = enemy.position
		if poly:
			# в чистом поле бьём на упреждение, чем сложнее бот — тем точнее
			fire_range = game.arena.poly.shot_range(st) * 0.95
			aim += game.arena.poly.enemy_velocity(enemy) * position.distance_to(aim) / float(st["bullet_speed"]) * [0.2, 0.6, 0.95][skill]
	if enemy and position.distance_to(enemy.position) < fire_range:
		var want := (aim - position).angle()
		turret_angle = rotate_toward(turret_angle, want, [2.0, 3.5, 5.5][skill] * delta)
		var space := get_world_2d().direct_space_state
		var q := PhysicsRayQueryParameters2D.create(position, enemy.position, 1)  # чужие стены «Штурма» не мешают целиться — бот их пробивает
		var clear := space.intersect_ray(q).is_empty()
		if not clear and _ai_fire_delay <= 0.0 and int(st.get("phase_walls", 0)) > 0:
			clear = _ai_walls_between(enemy.position) <= int(st["phase_walls"])
		if clear and game.live.on and not game.live.gate_on_path(position, enemy.position, -1).is_empty():
			clear = false   # снаряд улетит в портал
		_ai_fire_delay -= delta if game.can_act() else 0.0
		if clear and absf(wrapf(want - turret_angle, -PI, PI)) < [0.22, 0.12, 0.07][skill] and _ai_fire_delay <= 0.0:
			fire = true
			_ai_fire_delay = randf_range(0.15, 0.5) * [1.8, 1.0, 0.55][skill]
			if poly:   # держит гашетку, как игрок: иначе скорострельные сборки теряют весь смысл
				_ai_fire_delay = randf_range(0.0, 0.12) * [2.5, 1.0, 0.4][skill]
		elif randf() < 0.006:
			fire = true  # иногда стреляет «в стену» ради рикошета
	elif game.mode == "arena" and game.arena.submode == "poly":
		# «Полигон»: нет врага рядом — стреляем по фигурам ради опыта
		var sh: Node2D = game.arena.poly.nearest_shape(position, 520.0)
		if sh:
			var want2 := (sh.position - position).angle()
			turret_angle = rotate_toward(turret_angle, want2, [2.0, 3.5, 5.5][skill] * delta)
			var q2 := PhysicsRayQueryParameters2D.create(position, sh.position, 1)
			var hit2 := get_world_2d().direct_space_state.intersect_ray(q2)
			_ai_fire_delay -= delta if game.can_act() else 0.0
			if (hit2.is_empty() or hit2.get("collider") == sh) and absf(wrapf(want2 - turret_angle, -PI, PI)) < 0.2 and _ai_fire_delay <= 0.0:
				fire = true
				_ai_fire_delay = randf_range(0.1, 0.35) * [1.8, 1.0, 0.55][skill]
	_ai_goal_timer -= delta
	if _ai_goal_timer <= 0.0 or position.distance_to(_ai_goal) < 30.0:
		var orb: Variant = game.ai_point_of_interest(position, peer_id)
		if orb != null:
			_ai_goal = orb
		if orb == null or (_ai_sense.inside(orb) and not (game.mode == "arena" and game.arena.siege.on)):
			var r: Rect2 = game.world_rect.grow(-80)
			for i in 4:
				_ai_goal = Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
				if not _ai_sense.inside(_ai_goal):
					break
		_ai_goal_timer = randf_range(1.0, 2.5)
		if game.mode == "arena" and game.arena.siege.on:
			_ai_goal_timer = randf_range(0.3, 0.6)  # у турелей цель устаревает быстро
		if poly and enemy and position.distance_to(enemy.position) < 700.0:
			_ai_goal_timer = randf_range(0.25, 0.5)  # в бою цель меняется быстро
	if st.get("class", "") in ["cls_ram", "cls_buckshot"] and enemy and position.distance_to(enemy.position) < 500.0:
		_ai_goal = enemy.position  # таран идёт в лобовую
	_ai_gate_cd -= delta
	if game.live.on and enemy and _ai_gate_cd <= 0.0 and not gate_lock:
		var g: Variant = game.live.ai_goal(position, enemy.position)
		_ai_gate_cd = 3.0
		if g != null:
			_ai_goal = g
			_ai_goal_timer = 3.0
	if game.race.on and game.mode == "duel":
		return _ai_race(delta, enemy, fire)
	_ai_steer_timer -= delta
	if _ai_steer_timer <= 0.0:
		_ai_steer_timer = 0.12
		_ai_sense.update(0.12)
		_ai_escape = _ai_sense.escape_angle() if _ai_sense.inside(position) else INF
		_ai_detour = _ai_pick_detour((_ai_goal - position).angle(), position.distance_to(_ai_goal))
	var want_dir := (_ai_goal - position).angle() + _ai_detour
	if game.live.on:
		want_dir = game.live.ai_heading(position, want_dir, float(st["speed"]))
	var diff := wrapf(want_dir - rotation, -PI, PI)
	var turn := clampf(diff * 2.0, -1.0, 1.0)
	var fwd := 1.0 if absf(diff) < 0.8 else 0.25
	if _ai_escape != INF:
		var out := wrapf(_ai_escape - rotation, -PI, PI)
		var back := absf(out) > PI / 2.0   # выезд позади — сдаём назад, а не разворачиваемся в облаке
		if back:
			out = wrapf(out + PI, -PI, PI)
		turn = clampf(out * 3.0, -1.0, 1.0)
		fwd = (1.0 if absf(out) < 0.9 else 0.3) * (-1.0 if back else 1.0)
	if get_real_velocity().length() < 10.0 and _ai_goal_timer < (0.1 if game.mode == "arena" and game.arena.siege.on else 1.0):
		var r2: Rect2 = game.world_rect.grow(-80)
		_ai_goal = Vector2(randf_range(r2.position.x, r2.end.x), randf_range(r2.position.y, r2.end.y))
		_ai_goal_timer = 2.0
	var boost := enemy != null and position.distance_to(enemy.position) < 250.0 and hp < float(st["max_hp"]) * 0.4
	if poly and enemy != null and int(st.get("boost_cheap", 0)) > 0:
		# таран разгоняется перед ударом, остальные — чтобы уйти от тарана
		var ed := position.distance_to(enemy.position)
		boost = boost or (ed < 420.0 and game.arena.poly.ai_distance(peer_id) <= 0.0) or (ed < 260.0 and float(enemy.st.get("ram_dmg", 0.0)) >= 45.0)
	var ab := false
	if ability_cd <= 0.0 and enemy != null and randf() < delta * 1.5:
		var d := position.distance_to(enemy.position)
		match str(st.get("ability", "block")):
			"repair", "aura": ab = hp < float(st["max_hp"]) * 0.55
			"pulse", "volley": ab = d < 230.0
			"mine": ab = d < 330.0   # заранее, пока враг не подъехал вплотную
			"block": ab = d < 320.0 and hp < float(st["max_hp"]) * 0.7
			"mirror": pass   # ниже: по подлетающему снаряду
			"wall": ab = d < 450.0 and hp < float(st["max_hp"]) * 0.8
			"blink": pass    # ниже: по обстановке
			_: ab = d < 450.0
	if ability_cd <= 0.0 and str(st.get("ability", "")) == "mirror" and randf() < delta * [2.0, 4.0, 9.0][skill]:
		ab = _ai_shot_incoming()
	if ability_cd <= 0.0 and enemy != null and str(st.get("ability", "")) == "blink" and game.can_act():
		_ai_blink_to = _ai_sense.blink_target(delta, enemy)
		ab = _ai_blink_to != Vector2.INF
	return [fwd, turn, fire, boost, ab]


## Сколько отдельных стен между ботом и точкой (для «Фазового снаряда»).
func _ai_walls_between(to: Vector2) -> int:
	var space := get_world_2d().direct_space_state
	var q := PhysicsPointQueryParameters2D.new()
	q.collision_mask = 1
	var n := 0
	var inside := false
	var steps := int(position.distance_to(to) / 14.0)
	for i in range(1, steps):
		q.position = position.lerp(to, float(i) / steps)
		var now := not space.intersect_point(q, 1).is_empty()
		if now and not inside:
			n += 1
		inside = now
	return n


func _ai_shot_incoming() -> bool:
	for b in game.bullet_layer.get_children():
		if b.get_script() != game.BulletScript or b.dead or b.owner_id == peer_id or game.same_team(b.owner_id, peer_id):
			continue
		var to: Vector2 = position - b.position
		if to.length() < 190.0 and absf(b.dir.angle_to(to)) < 0.35:
			return true
	return false


## Объезд стен: ближайшее к цели направление, в котором танк проедет корпусом.
func _ai_pick_detour(want: float, dist: float) -> float:
	var look := minf(dist, 110.0 + radius)
	if look < 25.0:
		return 0.0
	var straight := _ai_way_clear(want, look)
	var dodging: bool = not _ai_sense.way_clear(want, look)
	_ai_sense.count_detour(dodging, 0.12)
	if straight and not dodging:
		return 0.0
	# сначала ищем путь мимо стен и опасных мест; если такого нет, то хотя бы мимо стен
	for careful in ([false] if _ai_sense.spots.is_empty() else [true, false]):
		if not careful and straight:
			return 0.0
		for off in [0.45, 0.9, 1.35, 1.8, 2.3]:
			for side in [_ai_side, -_ai_side]:
				if _ai_way_clear(want + off * side, 90.0 + radius) and (not careful or _ai_sense.way_clear(want + off * side, 90.0 + radius)):
					_ai_side = side
					return off * side
	return 0.0


func _ai_way_clear(ang: float, look: float) -> bool:
	var space := get_world_2d().direct_space_state
	var fwd := Vector2.RIGHT.rotated(ang)
	var edge := fwd.orthogonal() * (radius + 3.0)
	for k in [-1.0, 1.0]:
		var from: Vector2 = position + edge * k
		var q := PhysicsRayQueryParameters2D.create(from, from + fwd * look, collision_mask & ~2)
		if not space.intersect_ray(q).is_empty():
			return false
	return true


## Активная способность. Движение (рывок) — сразу у себя, остальное через game.
func _use_ability() -> void:
	var kind := str(st.get("ability", "block"))
	if not Cards.ABILITIES.has(kind):
		return
	if kind == "blink" and not _blink():
		if not use_ai:
			game.float_text(position + Vector2(0, -40), "некуда", Color(1, 0.7, 0.7))
		return
	if kind == "repair" and hp >= float(st["max_hp"]) - 0.5:
		if not use_ai:
			game.float_text(position + Vector2(0, -40), "здоровье полное", Color(0.7, 1, 0.7))
		return  # не тратим перезарядку впустую
	ability_cd = Cards.ability_cooldown(st, kind)
	if kind == "dash":
		push += Vector2.RIGHT.rotated(rotation) * 900.0
	game.local_ability(self, kind)


## «Телепорт»: самая дальняя свободная точка по прицелу. Ни в стену, ни за край карты попасть нельзя.
const BLINK_DIST := 220.0
var blink_from := Vector2.ZERO


var _ai_blink_to := Vector2.INF   # куда решил прыгнуть бот


func _blink() -> bool:
	var p := _ai_blink_to if use_ai else blink_spot(turret_angle)
	if p == Vector2.INF:
		return false
	blink_from = position
	snap_to(p)
	return true


## Самая дальняя свободная точка в этом направлении. INF — прыгать некуда.
func blink_spot(ang: float) -> Vector2:
	var d := BLINK_DIST
	while d >= 70.0:
		var p := position + Vector2.RIGHT.rotated(ang) * d
		if game.spot_free(p, radius + 3.0, get_rid()):
			return p
		d -= 15.0
	return Vector2.INF


## Мгновенно переставить танк (без «пролёта» через карту).
func snap_to(p: Vector2) -> void:
	position = p
	_target_pos = p
	_since_sync = 0.0
	trail = [p]
	_last_track = Vector2.INF
	reset_physics_interpolation()


## Проехал через портал.
func on_gate() -> void:
	_ai_goal_timer = 0.0   # прежняя цель осталась на той стороне
	_ai_gate_cd = 4.0


## Разогнался («Огненный след»): за танком остаётся огонь.
func is_blazing() -> bool:
	return not dead and int(st.get("fire_trail", 0)) > 0 and (boosting or run_t >= 1.0)


# ---------- Отрисовка ----------

func _draw() -> void:
	if not (game != null and game.race.on and game.mode == "duel") or dead:
		_draw_body()
		return
	_draw_race_fx()
	if air_left > 0.0 and air_total > 0.0:
		# прыжок: тень остаётся на земле, сам танк «ближе к камере» (крупнее)
		var h := sin(PI * clampf(1.0 - air_left / air_total, 0.0, 1.0))
		draw_set_transform(Vector2(10, 14).rotated(-rotation) * h, 0.0, Vector2.ONE)
		draw_circle(Vector2.ZERO, 24.0 * size_k, Color(0, 0, 0, 0.3))
		var real_k := size_k
		size_k = real_k * (1.0 + 0.35 * h)
		_draw_body()
		size_k = real_k
		return
	_draw_body()


## «Гонки»: искры заноса (цвет — уровень мини-турбо) и струи потока по бокам.
func _draw_race_fx() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if drifting:
		var lv := drift_level()
		var col: Color = DRIFT_COL[lv]
		for side in [-1.0, 1.0]:
			var base := Vector2(-20, 14 * side) * size_k
			draw_circle(base, 3.0 + lv, Color(col, 0.6))
			for k in 2 + lv:
				draw_circle(base + Vector2(randf_range(-16, -2), randf_range(-5, 5)), randf_range(1.5, 3.0), col)
	if drafting and draft_t > 0.2:
		var a := clampf(draft_t * 1.5, 0.0, 0.8)
		for side in [-1.0, 1.0]:
			for k in 3:
				var y: float = (24.0 + k * 7.0) * side * size_k
				var x0 := randf_range(-10, 20)
				draw_line(Vector2(x0, y), Vector2(x0 - 34.0 - k * 6.0, y), Color(0.85, 0.95, 1.0, a * (1.0 - k * 0.25)), 2.0)


func _draw_body() -> void:
	var body_col := color if hit_flash <= 0.0 else Color.WHITE
	if dead:
		body_col = color.darkened(0.7)
	if Art.enabled():
		_draw_sprites(body_col)
	# вагоны рисуем в мировых координатах
	elif not dead and wagon_positions.size() > 0:
		draw_set_transform_matrix(get_global_transform().affine_inverse())
		var prev: Vector2 = position
		for wp in wagon_positions:
			draw_line(prev, wp, body_col.darkened(0.5), 4.0 * size_k)
			prev = wp
		for wp in wagon_positions:
			draw_circle(wp, 12.0 * size_k, body_col.darkened(0.25))
			draw_circle(wp, 12.0 * size_k, body_col.darkened(0.5), false, 2.0)
			draw_circle(wp, 5.0 * size_k, body_col.lightened(0.2))
	if not Art.enabled():
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size_k, size_k))
	else:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size_k, size_k))
	if boosting and not dead:
		var exc := exhaust_color(str(cos.get("exhaust", "fire")))
		draw_circle(Vector2(-24, -14), 5.0 + randf() * 3.0, exc)
		draw_circle(Vector2(-24, 14), 5.0 + randf() * 3.0, exc)
		draw_circle(Vector2(-31, -14), 3.0 + randf() * 2.0, Color(exc, 0.45))
		draw_circle(Vector2(-31, 14), 3.0 + randf() * 2.0, Color(exc, 0.45))
	if not Art.enabled():
		if int(st.get("emplacement", 0)) > 0:
			_draw_emplacement(body_col)
			draw_circle(Vector2.ZERO, 11, body_col.darkened(0.15))
			draw_line(Vector2.ZERO, Vector2.RIGHT.rotated(turret_angle - rotation) * 30.0, body_col.darkened(0.45), 7.0)
			draw_circle(Vector2.ZERO, 11, body_col.darkened(0.45), false, 2.0)
		else:
			draw_hull(self, body_col, skin, st.get("class", ""), turret_angle - rotation, float(st.get("bullet_size", 5.0)), cos)
	if dead:
		return
	# дальше рисуем без поворота корпуса
	draw_set_transform(Vector2.ZERO, -rotation)
	var top := -24.0 * size_k - 18.0
	if protect_left > 0.0 and int(protect_left * 8.0) % 2 == 0:
		draw_arc(Vector2.ZERO, 34.0 * size_k, 0, TAU, 32, Color(1, 1, 1, 0.7), 2.0)
	if phoenix_left > 0.0:
		_draw_phoenix_wings()
	if overdrive_left > 0.0:
		draw_arc(Vector2.ZERO, 26.0 * size_k, 0, TAU, 32, Color(1, 0.6, 0.1, 0.8), 2.0)
	if slow_left > 0.0:
		draw_circle(Vector2.ZERO, 27.0 * size_k, Color(0.6, 0.9, 1.0, 0.22))
		draw_arc(Vector2.ZERO, 27.0 * size_k, 0, TAU, 24, Color(0.75, 0.95, 1.0, 0.8), 2.0)
	if burn_left > 0.0:
		for i in 3:
			var fp := Vector2(randf_range(-14, 14), randf_range(-14, 8)) * size_k
			draw_circle(fp, 3.0 + randf() * 3.0, Color(1, 0.45 + randf() * 0.3, 0.1, 0.75))
	var poisoned: bool = poison_left > 0.0 and game != null and game.can_act()  # после раунда яд уже не действует
	if poisoned:
		_draw_poison()
	if boosting and int(st.get("phase_boost", 0)) > 0:
		draw_arc(Vector2.ZERO, 30.0 * size_k, 0, TAU, 24, Color(0.75, 0.65, 1.0, 0.6), 3.0)
	if is_leader:
		var c := Vector2(0, top - 26)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 6), c + Vector2(-9, -4), c + Vector2(-4, 1), c + Vector2(0, -7), c + Vector2(4, 1), c + Vector2(9, -4), c + Vector2(9, 6)]), Color("ffd84a"))
	if shield_left > 0:
		draw_arc(Vector2.ZERO, 30.0 * size_k, 0, TAU, 32, Color(0.4, 0.85, 1.0, 0.8), 3.0)
	if reflect_left > 0.0:
		# зеркальные грани, вращаются: видно, что снаряд вернётся, а не просто исчезнет
		for i in 6:
			var ra := TAU * i / 6.0 + _poison_t * 5.0
			var p1 := Vector2.RIGHT.rotated(ra) * 36.0 * size_k
			var p2 := Vector2.RIGHT.rotated(ra + TAU / 8.0) * 36.0 * size_k
			draw_line(p1, p2, Color(0.05, 0.1, 0.15, 0.9), 8.0)
			draw_line(p1, p2, Color(0.8, 0.97, 1.0), 4.5)
	if charge > 0.05:
		var ca := turret_angle
		draw_arc(Vector2.ZERO, 31.0 * size_k, ca - PI * charge, ca + PI * charge, 32, Color(0.05, 0.1, 0.2, 0.7), 6.0)
		draw_arc(Vector2.ZERO, 31.0 * size_k, ca - PI * charge, ca + PI * charge, 32, Color(0.45, 0.85, 1.0) if charge < 0.98 else Color(1, 0.9, 0.3), 3.0)
	if block_left > 0.0:
		draw_circle(Vector2.ZERO, 36.0 * size_k, Color(0.7, 0.95, 1.0, 0.25))
		draw_arc(Vector2.ZERO, 36.0 * size_k, 0, TAU, 36, Color(0.85, 1.0, 1.0, 0.95), 4.0)
	var maxhp := float(st["max_hp"])
	var w := 46.0
	draw_rect(Rect2(-w / 2, top, w, 6), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(-w / 2, top, w * clampf(hp / maxhp, 0, 1), 6), color.lightened(0.1))
	if poisoned and poison_pending > 0.0:
		# «обречённое» здоровье: столько ещё снимет яд; полоски видны и без различения цветов
		var hx := w * clampf(hp / maxhp, 0, 1)
		var px := w * clampf((hp - poison_pending) / maxhp, 0, 1)
		draw_rect(Rect2(-w / 2 + px, top, hx - px, 6), Color("5da81e"))
		var sx := px + 2.0
		while sx < hx - 1.0:
			draw_line(Vector2(-w / 2 + sx, top), Vector2(-w / 2 + sx, top + 6), Color(0.05, 0.15, 0.0, 0.8), 1.5)
			sx += 4.0
	if int(st.get("phoenix", 0)) > 0:
		# перо «Феникса»: горит, пока запасная жизнь есть; потрачена — остаётся серый контур
		var fc := Vector2(w / 2 + 9, top + 2)
		draw_colored_polygon(PackedVector2Array([fc + Vector2(-5, 5), fc + Vector2(-4, -3), fc + Vector2(-1, 0), fc + Vector2(1, -8), fc + Vector2(5, 0), fc + Vector2(4, 5)]), Color("ff7a1a") if not phoenix_used else Color(0.35, 0.35, 0.38, 0.7))
		if not phoenix_used:
			draw_circle(fc + Vector2(0, 2.5), 2.2, Color("ffe27a"))
	if Profile.colorblind and marker >= 0:
		draw_marker(self, Vector2(-w / 2 - 10, top + 3), marker, color, 6.0 * Profile.ui_scale)
	if display_name != "":
		var fs := int(round(13 * Profile.ui_scale))
		draw_string(ThemeDB.fallback_font, Vector2(-80, top - 4), display_name, HORIZONTAL_ALIGNMENT_CENTER, 160, fs, Color(1, 1, 1, 0.85))
	# магазин
	var n := int(st["ammo"])
	var bottom := 22.0 * size_k + 12.0
	for i in n:
		var x := -float(n - 1) * 4.0 + i * 8.0
		var filled := i < ammo and reload_left <= 0.0
		var strong: bool = i == 0 and n >= 2 and float(st.get("last_shot", 1.0)) > 1.0
		draw_circle(Vector2(x, bottom), 4.0 if strong else 2.5, (Color(1, 0.8, 0.2) if strong else Color(1, 1, 1, 0.9)) if filled else Color(1, 1, 1, 0.2))
	# перед раундом сторона каждый раз другая: стрелка показывает, где вы
	if game != null and game.phase == game.Phase.COUNTDOWN and game.mode == "duel" and not use_ai and peer_id == multiplayer.get_unique_id():
		var ay := -58.0 * size_k - 5.0 * absf(sin(Time.get_ticks_msec() * 0.006))
		var tri := PackedVector2Array([Vector2(-17, ay - 19), Vector2(17, ay - 19), Vector2(0, ay)])
		draw_colored_polygon(tri, Color.WHITE)
		tri.append(tri[0])
		draw_polyline(tri, Color(0, 0, 0, 0.9), 2.0)
	# своя способность: название и перезарядка под танком
	if game != null and not use_ai and peer_id == multiplayer.get_unique_id() and not (game.race.on and game.mode == "duel"):
		var ab := str(st.get("ability", "block"))
		if Cards.ABILITIES.has(ab):
			var ready := ability_cd <= 0.0
			var txt: String = (game.ControlsScript.kt("[ПКМ] %s") % tr(Cards.ABILITIES[ab][0])) if ready else ("%s %.1f" % [tr(Cards.ABILITIES[ab][0]), ability_cd])
			draw_string(ThemeDB.fallback_font, Vector2(-70, bottom + 16), txt, HORIZONTAL_ALIGNMENT_CENTER, 140, 13, Color(0.7, 1.0, 0.95, 0.95) if ready else Color(1, 1, 1, 0.45))
	if reload_left > 0.0:
		var k := 1.0 - reload_left / float(st["reload"])
		draw_rect(Rect2(-w / 2, bottom + 6, w * k, 3), Color(1, 1, 1, 0.6))


## Яд: зелёная дымка и пузыри с тёмным контуром, которые всплывают и лопаются.
## От огня отличается формой (кольца, а не искры), поэтому читается и без различения цветов.
func _draw_poison() -> void:
	var col: Color = game.POISON_COL
	draw_circle(Vector2.ZERO, 25.0 * size_k, Color(col, 0.28))
	for i in 5:
		var k := fposmod(_poison_t * 0.8 + i * 0.37, 1.0)
		var bp := Vector2(sin(i * 2.4) * 17.0, cos(i * 1.7) * 9.0 + 8.0 - 26.0 * k) * size_k
		var r := (2.5 + 3.0 * k) * size_k
		var a := 1.0 - maxf(0.0, k - 0.75) * 4.0
		draw_circle(bp, r + 1.2, Color(0.05, 0.15, 0.02, 0.85 * a))
		draw_circle(bp, r, Color(col, 0.95 * a))
		draw_circle(bp + Vector2(-0.3, -0.35) * r, r * 0.3, Color(1, 1, 1, 0.9 * a))


## Значок-фигура (режим для дальтоников): заливка цветом игрока и тёмная обводка.
static func draw_marker(ci: CanvasItem, c: Vector2, kind: int, col: Color, r: float) -> void:
	var pts := PackedVector2Array()
	match kind:
		0:
			ci.draw_circle(c, r + 1.5, Color(0, 0, 0, 0.9))
			ci.draw_circle(c, r, col)
			return
		1:
			for i in 3:
				pts.append(c + Vector2.UP.rotated(TAU * i / 3.0) * r * 1.25)
		2:
			for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				pts.append(c + v * r * 0.85)
		3:
			for i in 4:
				pts.append(c + Vector2.UP.rotated(TAU * i / 4.0) * r * 1.2)
		4:
			for i in 10:
				pts.append(c + Vector2.UP.rotated(TAU * i / 10.0) * (r * 1.3 if i % 2 == 0 else r * 0.55))
		5:
			for i in 6:
				pts.append(c + Vector2.RIGHT.rotated(TAU * i / 6.0) * r * 1.1)
		_:
			ci.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), Color(0, 0, 0, 0.9), 5.0)
			ci.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), Color(0, 0, 0, 0.9), 5.0)
			ci.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), col, 2.5)
			ci.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, 2.5)
			return
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_colored_polygon(pts, col)
	ci.draw_polyline(outline, Color(0, 0, 0, 0.9), 1.5)


## «Штурм»: турель стоит на бетонной площадке вместо корпуса с гусеницами.
func _draw_emplacement(paint: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(Vector2.RIGHT.rotated(PI / 8.0 + i * TAU / 8.0) * 22.0)
	draw_colored_polygon(pts, Color("5d626c"))
	pts.append(pts[0])
	draw_polyline(pts, Color("2e3138"), 2.0)
	draw_arc(Vector2.ZERO, 16.0, 0, TAU, 24, paint, 3.0)


## Спрайтовая отрисовка: вагоны, корпус, башня (стиль из Art).
func _draw_sprites(body_col: Color) -> void:
	var paint := color if hit_flash <= 0.0 else Color(1.6, 1.6, 1.6)
	if skin == "gold":
		paint = Color("e6b422")
	var mod := Color(0.35, 0.35, 0.35) if dead else Color.WHITE
	if not dead:
		var prev: Vector2 = position
		for wp in wagon_positions:
			var lp := to_local(wp)
			var dir_rot: float = (prev - wp).angle() - rotation
			Art.draw_part(self, "wagon", lp, dir_rot, size_k, paint, rotation)
			Art.draw_part(self, "wagon_gun", lp, turret_angle - rotation, size_k, paint, rotation)
			prev = wp
	var cls: String = st.get("class", "")
	var boss_kind: String = str(game.arena.bosses.get(peer_id, "")) if game.mode == "arena" else ""
	var hp_part := "hull"
	if boss_kind != "":
		hp_part = Art.part_or("hull_boss_" + boss_kind, "hull")
	elif cls != "":
		hp_part = Art.part_or("hull_" + cls.trim_prefix("cls_"), "hull")
	if int(st.get("emplacement", 0)) > 0 and Art.has_part("hull_emplacement"):
		Art.draw_part(self, "hull_emplacement", Vector2.ZERO, 0.0, size_k / 0.9, paint, rotation, true, mod)
	elif int(st.get("mini", 0)) > 0 and Art.has_part("hull_mini"):
		Art.draw_part(self, "hull_mini", Vector2.ZERO, 0.0, size_k / 0.7, paint, rotation, true, mod)
	elif int(st.get("emplacement", 0)) > 0:
		_draw_emplacement(paint)
	else:
		Art.draw_part(self, hp_part, Vector2.ZERO, 0.0, size_k, paint, rotation, true, mod)
	if skin != "plain" and skin != "gold" and not dead:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size_k, size_k))
		var c := paint
		c.a = 0.55
		var acc0 := accent_of(paint, cos)
		acc0.a = 0.7
		_draw_skin(self, c, skin, acc0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not dead and bool(cos.get("pennant", false)):
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size_k, size_k))
		draw_pennant(self, accent_of(paint, cos))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var tp := "turret"
	if boss_kind != "":
		tp = Art.part_or("turret_boss_" + boss_kind, "turret")
	elif cls != "":
		tp = Art.part_or("turret_" + cls.trim_prefix("cls_"), "turret")
	var tk := size_k
	if int(st.get("emplacement", 0)) > 0 and Art.has_part("turret_emplacement"):
		tp = "turret_emplacement"
		tk = size_k / 0.9
	elif int(st.get("mini", 0)) > 0 and Art.has_part("turret_mini"):
		tp = "turret_mini"
		tk = size_k / 0.7
	Art.draw_part(self, tp, Vector2.ZERO, turret_angle - rotation, tk, paint, rotation, true, mod)
	if not dead and str(cos.get("emblem", "none")) != "none":
		draw_set_transform(Vector2.ZERO, turret_angle - rotation, Vector2(size_k, size_k))
		draw_emblem(self, str(cos["emblem"]), accent_of(paint, cos).lightened(0.1))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Единственное место, где рисуется корпус и башня танка (сюда же подключать спрайты).
## ci — на чём рисовать, local_turret — угол башни относительно корпуса.
static func draw_hull(ci: CanvasItem, body_col: Color, p_skin: String, cls: String, local_turret: float, bullet_size: float, p_cos: Dictionary = {}) -> void:
	var acc := accent_of(body_col, p_cos)
	if p_skin == "gold":
		body_col = Color("e6b422").lerp(body_col, 0.15)
	var tread := body_col.darkened(0.5)
	ci.draw_rect(Rect2(-20, -19, 40, 9), tread)
	ci.draw_rect(Rect2(-20, 10, 40, 9), tread)
	for i in 5:
		ci.draw_line(Vector2(-18 + i * 9, -19), Vector2(-18 + i * 9, -10), tread.darkened(0.3), 1.5)
		ci.draw_line(Vector2(-18 + i * 9, 10), Vector2(-18 + i * 9, 19), tread.darkened(0.3), 1.5)
	ci.draw_rect(Rect2(-17, -12, 34, 24), body_col)
	_draw_skin(ci, body_col, p_skin, acc)
	if bool(p_cos.get("pennant", false)):
		draw_pennant(ci, acc)
	ci.draw_rect(Rect2(-17, -12, 34, 24), body_col.darkened(0.3), false, 2.0)
	if cls == "cls_ram":
		# клин-отвал спереди
		ci.draw_colored_polygon(PackedVector2Array([Vector2(17, -19), Vector2(30, 0), Vector2(17, 19)]), body_col.darkened(0.35))
		ci.draw_polyline(PackedVector2Array([Vector2(17, -19), Vector2(30, 0), Vector2(17, 19)]), body_col.lightened(0.3), 2.0)
	var barrel_w := clampf(bullet_size * 1.4, 5.0, 16.0)
	var barrel_len := 30.0
	if cls == "cls_sniper":
		barrel_len = 44.0
		barrel_w = 5.0
	elif cls == "cls_mortar":
		barrel_len = 22.0
		barrel_w = 16.0
	var dirv := Vector2.RIGHT.rotated(local_turret)
	ci.draw_line(Vector2.ZERO, dirv * barrel_len, body_col.darkened(0.45), barrel_w + 2.0)
	ci.draw_line(Vector2.ZERO, dirv * (barrel_len - 1.0), body_col.lightened(0.15), barrel_w)
	if cls == "cls_sniper":
		ci.draw_circle(dirv * barrel_len, 3.5, body_col.darkened(0.45))
	if cls == "cls_hive":
		var hexp := PackedVector2Array()
		for i in 6:
			hexp.append(Vector2.RIGHT.rotated(local_turret + i * TAU / 6.0) * 12.0)
		ci.draw_colored_polygon(hexp, body_col.lightened(0.2))
		hexp.append(hexp[0])
		ci.draw_polyline(hexp, body_col.darkened(0.3), 2.0)
	else:
		ci.draw_circle(Vector2.ZERO, 10.0, body_col.lightened(0.2))
		ci.draw_circle(Vector2.ZERO, 10.0, body_col.darkened(0.3), false, 2.0)
	if p_skin == "gold":
		ci.draw_line(Vector2(-12, -8), Vector2(-4, -8), Color(1, 1, 1, 0.6), 2.0)
	var em := str(p_cos.get("emblem", "none"))
	if em != "none":
		draw_emblem(ci, em, acc.lightened(0.1), local_turret)


static func accent_of(body_col: Color, p_cos: Dictionary) -> Color:
	var a := str(p_cos.get("accent", ""))
	return Color(a) if a != "" else body_col.darkened(0.3)


static func exhaust_color(id: String) -> Color:
	match id:
		"blue": return Color(0.35, 0.75, 1.0, 0.85)
		"green": return Color(0.5, 1.0, 0.3, 0.85)
		"purple": return Color(0.8, 0.45, 1.0, 0.85)
		"rainbow": return Color.from_hsv(fmod(Time.get_ticks_msec() / 600.0, 1.0), 0.8, 1.0, 0.85)
	return Color(1, 0.7, 0.2, 0.8)


## Вымпел на антенне сзади, колышется.
static func draw_pennant(ci: CanvasItem, c: Color) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var base := Vector2(-14, -9)
	var tip := base + Vector2(-6, -16)
	ci.draw_line(base, tip, Color(0.15, 0.15, 0.18), 1.5)
	var wave := sin(t * 6.0) * 2.0
	ci.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-11, 3 + wave), tip + Vector2(-1, 6)]), c)


## Эмблема поверх башни (в координатах башни, rot — её поворот).
static func draw_emblem(ci: CanvasItem, id: String, c: Color, rot: float = 0.0) -> void:
	var r := func(v: Vector2) -> Vector2: return v.rotated(rot)
	var outline := Color(0, 0, 0, 0.5)
	match id:
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(r.call(Vector2.RIGHT.rotated(i * TAU / 10.0) * (6.5 if i % 2 == 0 else 2.8)))
			ci.draw_colored_polygon(pts, c)
		"bolt":
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(5, -2)), r.call(Vector2(-1, -2)), r.call(Vector2(2, -7)), r.call(Vector2(-5, 2)), r.call(Vector2(1, 2)), r.call(Vector2(-2, 7))]), c)
		"heart":
			ci.draw_circle(r.call(Vector2(1.5, -2.2)), 2.8, c)
			ci.draw_circle(r.call(Vector2(1.5, 2.2)), 2.8, c)
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(2.5, -4.6)), r.call(Vector2(-5.5, 0)), r.call(Vector2(2.5, 4.6))]), c)
		"skull":
			ci.draw_circle(r.call(Vector2(1, 0)), 5.0, c)
			ci.draw_rect(Rect2(r.call(Vector2(-5, -2.5)) - Vector2(1.5, 1.5), Vector2(3, 3)), c)
			ci.draw_circle(r.call(Vector2(2, -2)), 1.4, outline)
			ci.draw_circle(r.call(Vector2(2, 2)), 1.4, outline)
		"crown":
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(-4, -5)), r.call(Vector2(4, -5)), r.call(Vector2(0, -2.5)), r.call(Vector2(5, 0)), r.call(Vector2(0, 2.5)), r.call(Vector2(4, 5)), r.call(Vector2(-4, 5))]), c)
		"paw":
			ci.draw_circle(r.call(Vector2(-1.5, 0)), 3.2, c)
			for p in [Vector2(3.5, -3.5), Vector2(4.5, 0), Vector2(3.5, 3.5)]:
				ci.draw_circle(r.call(p), 1.6, c)
		"target":
			ci.draw_arc(Vector2.ZERO, 6.0, 0, TAU, 20, c, 1.8)
			ci.draw_arc(Vector2.ZERO, 3.0, 0, TAU, 16, c, 1.8)
			ci.draw_circle(Vector2.ZERO, 1.0, c)
		"wing":
			for sgn in [-1.0, 1.0]:
				ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(2, 1.0 * sgn)), r.call(Vector2(-4, 8.0 * sgn)), r.call(Vector2(0, 3.0 * sgn)), r.call(Vector2(-3, 5.0 * sgn))]), c)


static func _draw_skin(ci: CanvasItem, c: Color, p_skin: String, acc: Color = Color(0, 0, 0, 0)) -> void:
	if acc.a == 0.0:
		acc = c.darkened(0.3)
	match p_skin:
		"tiger":
			for x in [-12, -4, 4, 12]:
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 2, -12), Vector2(x + 2, -12), Vector2(x - 1, 0), Vector2(x + 2, 12), Vector2(x - 2, 12), Vector2(x - 4, 0)]), acc)
		"hex":
			for i in 3:
				for j in 2:
					var cc := Vector2(-11 + i * 11 + (j % 2) * 5, -5 + j * 10)
					var hp := PackedVector2Array()
					for k in 7:
						hp.append(cc + Vector2.RIGHT.rotated(k * TAU / 6.0) * 4.5)
					ci.draw_polyline(hp, acc, 1.5)
		"checker":
			for i in 6:
				for j in 4:
					if (i + j) % 2 == 0:
						ci.draw_rect(Rect2(-17 + i * 34.0 / 6.0, -12 + j * 6, 34.0 / 6.0, 6), acc)
		"zigzag":
			for y in [-6.0, 6.0]:
				var zp := PackedVector2Array()
				for i in 7:
					zp.append(Vector2(-16 + i * 5.3, y + (3.0 if i % 2 == 0 else -3.0)))
				ci.draw_polyline(zp, acc, 2.5)
		"dots":
			for p in [Vector2(-11, -6), Vector2(0, -6), Vector2(11, -6), Vector2(-6, 5), Vector2(6, 5), Vector2(-14, 6), Vector2(14, 6)]:
				ci.draw_circle(p, 2.6, acc)
		"arctic":
			for b in [[-10, -5, 5], [4, 6, 5], [10, -5, 4], [-3, 4, 3]]:
				ci.draw_circle(Vector2(b[0], b[1]), b[2], Color(0.95, 0.97, 1.0, 0.85))
		"racing":
			ci.draw_rect(Rect2(-17, -5, 34, 3), acc)
			ci.draw_rect(Rect2(-17, 2, 34, 3), acc)
		"split":
			ci.draw_rect(Rect2(-17, -12, 34, 12), acc)
		"stripes":
			for x in [-10, 0, 10]:
				ci.draw_rect(Rect2(x - 2, -12, 4, 24), acc)
		"camo":
			for b in [[-10, -6, 6], [3, 5, 5], [9, -6, 4], [-4, 6, 4], [-13, 4, 3]]:
				ci.draw_circle(Vector2(b[0], b[1]), b[2], acc)
			ci.draw_circle(Vector2(4, -4), 3, c.lightened(0.25))
		"digital":
			for i in 12:
				var x := -17 + (i * 7) % 34
				var y := -12 + (i * 11) % 24
				ci.draw_rect(Rect2(x, y, 5, 5), acc if i % 2 == 0 else c.lightened(0.2))
		"flame":
			for i in 3:
				var y := -8 + i * 8
				ci.draw_colored_polygon(PackedVector2Array([Vector2(-17, y - 3), Vector2(2, y), Vector2(-17, y + 3)]), Color("ff7a2a") if i != 1 else Color("ffd84a"))
		"gold":
			ci.draw_rect(Rect2(-17, -2, 34, 4), c.lightened(0.35))


## Бот-гонщик: едет по чекпоинтам, стреляет по пути, застрял — сдаёт назад.
var _race_stuck := 0.0
var _race_reverse := 0.0


func _ai_race(delta: float, enemy: Node2D, fire: bool) -> Array:
	var goal: Vector2 = game.race.ai_avoid(self, game.race.ai_pass(self, game.race.ai_target(peer_id, position)))
	var diff := wrapf((goal - position).angle() - rotation, -PI, PI)
	var turn := clampf(diff * 2.5, -1.0, 1.0)
	var fwd := 1.0 if absf(diff) < 0.6 else (0.5 if absf(diff) < 1.4 else 0.15)
	if get_real_velocity().length() < 25.0 and game.can_act():
		_race_stuck += delta
	else:
		_race_stuck = maxf(0.0, _race_stuck - delta)
	if _race_stuck > 0.8:
		_race_reverse = 0.7
		game.race.ai_give_up(peer_id)
		_race_stuck = 0.0
	if _race_reverse > 0.0:
		_race_reverse -= delta
		fwd = -1.0
		turn = -signf(diff) if diff != 0.0 else 1.0
	if game.race.surface_at(position) == "ice":
		fwd = minf(fwd, 0.7)
	if game.race.ai_roller_brake(self):
		fwd = minf(fwd, 0.15)
	# занос в поворотах: бросок один раз на поворот (по сложности); держим, пока не выйдем на прямую
	var bend := absf(diff)
	if not drifting:
		if bend > 0.5 and _ai_drift_key != ai_bend_key():
			_ai_drift_key = ai_bend_key()
			_ai_drift_go = randf() < AI_DRIFT[clampi(game.bot_skill, 0, 2)]
		_ai_drift = _ai_drift_go and bend > 0.5 and _ai_drift_key == ai_bend_key()
	else:
		_ai_drift = bend > 0.12 and _race_reverse <= 0.0
	if _ai_drift:
		fwd = 1.0
	return [fwd, turn, game.race.ai_use(self, goal), _ai_drift, false]


const AI_DRIFT := [0.3, 0.6, 0.9]
var _ai_drift := false
var _ai_drift_go := false
var _ai_drift_key := -1


func ai_bend_key() -> int:
	return int(game.race.ai_idx.get(peer_id, 0)) + 100 * int(game.race.lap.get(peer_id, 0))
