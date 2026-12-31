extends Control
## Управление пальцами (телефон). Живёт первым ребёнком HUD, поэтому меню и окна всегда поверх.
## Левая половина экрана — стик езды. Справа — кнопка огня: танк сам целится в ближнего врага, который на экране,
## а если повести палец от места касания, прицел ручной (Profile.aim_auto). Без автоприцела справа стик:
## дотянул до края — огонь. Стики либо появляются под пальцем, либо стоят на месте (Profile.stick_float).
## Стики превращаются в те же действия InputMap, что и клавиатура, поэтому режимам знать о пальцах не нужно.
## Во время боя мышь из касаний не делается: кнопки HUD нажимаем сами, иначе второй палец не нажал бы ничего.
## На экранах (меню, карточки, пауза) касание снова работает как мышь.
## Проверка на компьютере: флаг --touch, автотест: --touch-test (touch_tests.gd).

const C := preload("res://scripts/controls.gd")
const STICK := 82.0             # радиус стика при размере 100%
const DEAD := 0.18
const FIRE_AT := 0.78           # дальше этой доли радиуса — огонь
const PULL := 0.75              # автоприцел: увёл палец дальше этой доли радиуса — целишься сам…
const PULL_BACK := 0.4          # …пока не вернул его ближе этой: дрожь большого пальца прицел не сбивает
const FIRE_NEAR := 2.0          # кнопка огня ловит палец не дальше стольких радиусов: промах мимо щита не стреляет
const THINK_MS := 70            # столько ждём первый выстрел: вдруг палец сейчас уведут, чтобы целиться самим
const SWING := 16.0             # рад/с: башня поворачивается к цели, а не перескакивает
const LEAD := 0.6               # упреждение автоприцела: не полное, чтобы от выстрелов можно было уворачиваться
const WALLED := 1200.0          # насколько враг за стеной «дальше» врага на виду
const GRAB := 1.8               # неподвижный стик: на каком расстоянии от центра он ещё ловит палец (в радиусах)
const TAP_MS := 350             # короткое касание огня или способности ждёт готовности не дольше этого
const EDGE := 22.0              # отступ от скруглённых углов экрана
const ACCENT := Color("ffc74d")
const BACK_TEXTS := ["Назад", "Закрыть", "Готово"]

var game: Node
var root: Control               # верхний экран; null — идёт бой
var move := Vector2.ZERO        # левый стик
var aim := Vector2.ZERO         # правый стик
var cannon_axis := Vector3.ZERO # «Канонада»: угол, сила, езда
var build_point := Vector2.INF  # «Штурм»: куда ведут пальцем постройку (мир)
var _fingers: Dictionary = {}   # палец -> {kind, key, from, at, node}
var _btns: Dictionary = {}      # кнопка -> [центр, радиус]
var _pressed: Dictionary = {}   # действие -> нажато ли сейчас нами
var _taps: Dictionary = {}      # действие: короткое касание, ещё не дошедшее до физики
var _hud_targets: Array = []
var _back_at := -10000
var target: Node2D              # автоприцел: в кого целимся
var _target_at := Vector2.INF   # где он (или мяч, фигура, стена); INF — целиться не в кого
var _shot_ms := -10000          # короткое касание огня, по которому выстрела ещё не было
var _shot_ammo := 0
var _down_ms := -10000          # когда палец лёг на огонь
var _hand := false              # сейчас целятся вручную
var _swing := 0.0               # куда автоприцел уже довёл башню
var _reverse := false


## Цвет круглых кнопок в новых стилях.
const FACE := {"pop": Color("3b4a8c"), "comic": Color("ffffff"), "table": Color("e9c48e")}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_physics_priority = -10     # раньше танков
	process_priority = -5
	get_tree().quit_on_go_back = false
	set_process(C.touch)
	set_physics_process(C.touch)
	set_process_input(C.touch)
	visible = C.touch


# ---------- Что сейчас на экране ----------

## Идёт бой и поверх него ничего не открыто.
func in_battle() -> bool:
	return C.touch and not C.pad and root == null and not game.emotes.open \
		and game.phase in [game.Phase.COUNTDOWN, game.Phase.FIGHT, game.Phase.ROUND_END]


func _r() -> float:
	return STICK * Profile.stick_k


func auto_aim() -> bool:
	return Profile.aim_auto and not _racing() and not game.cannon.on


## Палец увели от места касания: прицел ручной.
func _manual() -> bool:
	return _hand


func _me() -> Node2D:
	var t: Node2D = game.tanks.get(multiplayer.get_unique_id())
	return t if is_instance_valid(t) else null


func _racing() -> bool:
	return game.race.on and game.mode == "duel"


func _building() -> bool:
	var sg: Node = game.arena.siege
	return game.mode == "arena" and game.arena.submode == "siege" and sg.on and sg.shop_open and sg.tool != ""


func _process(_d: float) -> void:
	var state := {"root": null, "after": []}
	game.pad_nav._walk(game.ui, state, game.ui.size)
	root = state["root"]
	_hud_targets = state["after"].filter(func(c): return c is BaseButton and not c.disabled and c.is_visible_in_tree())
	var fight := in_battle()
	if not fight and not _fingers.is_empty():
		release_all()
	# касание уже нажало «мышь» — ждём, пока отпустят, иначе она залипнет
	if Input.emulate_mouse_from_touch == fight and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		Input.emulate_mouse_from_touch = not fight
	if fight:
		game.pad_aiming = true          # прицел остаётся, где его оставил стик
	_lift_for_keyboard()
	_layout(fight)
	queue_redraw()


## Экранная клавиатура закрывает низ: приподнимаем интерфейс, чтобы поле ввода осталось видно.
func _lift_for_keyboard() -> void:
	if not OS.has_feature("mobile"):
		return
	var up := 0.0
	var kb := float(DisplayServer.virtual_keyboard_get_height())
	var f := get_viewport().gui_get_focus_owner()
	if kb > 0.0 and (f is LineEdit or f is TextEdit):
		var vs := get_viewport_rect().size
		var top := vs.y * (1.0 - kb / maxf(1.0, DisplayServer.window_get_size().y))
		var bottom: float = f.get_global_rect().end.y * game.ui_layer.transform.get_scale().y - game.ui.position.y
		up = maxf(0.0, bottom + 16.0 - top)
	game.ui.position.y = -up


func _layout(fight: bool) -> void:
	_btns.clear()
	if not fight:
		return
	var w := size.x
	var h := size.y
	var me := _me()
	var top := 226.0 if game.minimap.visible else 46.0
	_btns["pause"] = [Vector2(top, 42), 28.0]
	_btns["table"] = [Vector2(top + 68, 42), 28.0]
	if game.emotes.can_say():
		_btns["emote"] = [Vector2(top + 136, 42), 28.0]
	if game.cannon.on:
		if game.cannon.can_prepare() and me != null and not me.dead:
			var y := h - 132.0
			if game.cannon.my_turn():
				_btns["left"] = [Vector2(52, y), 40.0]
				_btns["right"] = [Vector2(144, y), 40.0]
			_btns["ccw"] = [Vector2(w - 328, y), 38.0]
			_btns["cw"] = [Vector2(w - 240, y), 38.0]
			_btns["less"] = [Vector2(w - 140, y), 38.0]
			_btns["more"] = [Vector2(w - 52, y), 38.0]
		return
	if me == null or me.dead or game.phase == game.Phase.ROUND_END:
		return
	if _building():
		if game.arena.siege.tool == "wall":
			_btns["rotate"] = [Vector2(w - 90, h - 100), 52.0]
		return
	if _racing():
		_btns["drift"] = [Vector2(w - 110, h - 110), 76.0]
		_btns["item"] = [Vector2(w - 280, h - 90), 62.0]
		_btns["brake"] = [Vector2(w - 96, h - 262), 44.0]
		return
	# вокруг правого стика, при любом его размере: щит — самая крупная, под тем же большим пальцем
	var c := _aim_home()
	_btns["ability"] = [c + Vector2.from_angle(PI * 0.915) * (_r() + 90.0), 68.0]
	_btns["reload"] = [Vector2(w - 66, c.y - _r() - 82.0), 38.0]
	if game.can_boost(me.peer_id) or int(me.st.get("boost_cheap", 0)) > 0 and game.mode == "arena":
		_btns["boost"] = [c + Vector2.from_angle(-PI * 0.70) * (_r() + 70.0), 46.0]


func _move_home() -> Vector2:
	return Vector2(150, size.y - 150)


func _aim_home() -> Vector2:
	return Vector2(size.x - 150, size.y - 150)


## Закрыто ли место стиком, кнопкой или пальцем (координаты HUD).
func covers(p: Vector2, pad := 20.0) -> bool:
	if not in_battle():
		return false
	for c in [_move_home(), _aim_home()]:
		if p.distance_to(c) < _r() + pad:
			return true
	for b in _btns.values():
		if p.distance_to(b[0]) < b[1] + pad:
			return true
	return _fingers.values().any(func(f): return f.has("at") and p.distance_to(f["at"]) < 60.0 + pad)


# ---------- Касания ----------

func _local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p


func _world(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p


func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			if C.pad:
				game.pad_nav._set_pad(false)
			if in_battle() and not Input.emulate_mouse_from_touch:
				_down(ev.index, ev.position)
				get_viewport().set_input_as_handled()
		elif _fingers.has(ev.index):
			_up(ev.index, ev.position, ev.canceled)
			get_viewport().set_input_as_handled()
	elif ev is InputEventScreenDrag and _fingers.has(ev.index):
		_drag(ev.index, ev.position)
		get_viewport().set_input_as_handled()


func _down(i: int, screen: Vector2) -> void:
	var p := _local(screen)
	# 1) кнопки боя: ближайшая, с запасом на толщину пальца
	var best := ""
	var bd := INF
	for k in _btns:
		var d: float = p.distance_to(_btns[k][0]) - float(_btns[k][1])
		if d < (22.0 if _btns[k][1] > 60.0 else 12.0) and d < bd:
			bd = d
			best = k
	if best != "":
		_fingers[i] = {"kind": "btn", "key": best}
		_button(best, true)
		return
	# 2) кнопки интерфейса: стройка, прокачка, подсказка, обучение
	for b in _hud_targets:
		if is_instance_valid(b) and b.get_global_transform_with_canvas().affine_inverse() * screen != Vector2.INF \
				and Rect2(Vector2.ZERO, b.size).grow(4.0).has_point(b.get_global_transform_with_canvas().affine_inverse() * screen):
			_fingers[i] = {"kind": "hud", "node": b}
			return
	# 3) поле
	if game.cannon.on:
		if game.cannon.hud.touch_tap(screen):
			_fingers[i] = {"kind": "none"}
		elif game.cannon.can_prepare() and not game.cannon.blocked():
			_fingers[i] = {"kind": "cannon"}
			game.cannon.touch_point = _world(screen)
			game.cannon._drag = true
		return
	if game._is_spectating():
		_fingers[i] = {"kind": "none"}
		game._spectate_next()
		return
	if _building() and not _has("build"):
		_fingers[i] = {"kind": "build"}
		build_point = _world(screen)
		return
	var left := p.x < size.x * 0.45
	var home := _move_home() if left else _aim_home()
	if auto_aim() and not left:
		if p.distance_to(home) > _r() * FIRE_NEAR:
			return
	elif not Profile.stick_float and p.distance_to(home) > _r() * GRAB:
		return
	if left and not _has("move"):
		_fingers[i] = {"kind": "move", "from": _stick_center(p) if Profile.stick_float else home, "at": p}
		_sticks()
	elif not left and not _racing() and not _has("aim"):
		# у кнопки огня прицел считается от места касания: попасть в самый центр не нужно
		_fingers[i] = {"kind": "aim", "from": p if auto_aim() else _stick_center(p) if Profile.stick_float else home, "at": p}
		_sticks()
		if auto_aim():
			_shot_ms = Time.get_ticks_msec()
			_down_ms = _shot_ms
			_shot_ammo = _me().ammo if _me() != null else 0
			if Profile.vibro_on:
				Input.vibrate_handheld(8)


## Стик появляется под пальцем, но целиком на экране.
func _stick_center(p: Vector2) -> Vector2:
	var m := _r() + 14.0
	return p.clamp(Vector2(m, m), size - Vector2(m, m))


func _has(kind: String) -> bool:
	return _fingers.values().any(func(f): return f["kind"] == kind)


func _drag(i: int, screen: Vector2) -> void:
	var f: Dictionary = _fingers[i]
	match f["kind"]:
		"move":
			f["at"] = _local(screen)
			# палец ушёл дальше круга — круг едет за ним, чтобы разворот не требовал тянуть обратно через весь экран
			var v: Vector2 = f["at"] - f["from"]
			if Profile.stick_float and v.length() > _r() * 1.25:
				f["from"] = f["at"] - v.limit_length(_r() * 1.25)
			_sticks()
		"aim":
			f["at"] = _local(screen)
			_sticks()
		"cannon":
			game.cannon.touch_point = _world(screen)
		"build":
			build_point = _world(screen)


func _up(i: int, screen: Vector2, canceled := false) -> void:
	var f: Dictionary = _fingers[i]
	_fingers.erase(i)
	match f["kind"]:
		"btn":
			_button(f["key"], false)
		"hud":
			var b = f["node"]
			if not canceled and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled \
					and Rect2(Vector2.ZERO, b.size).grow(14.0).has_point(b.get_global_transform_with_canvas().affine_inverse() * screen):
				game.pad_nav.activate(b)
		"cannon":
			game.cannon._drag = false
			game.cannon.touch_point = Vector2.INF
		"build":
			if not canceled and _building():
				var sg: Node = game.arena.siege
				sg.request_build(sg.tool, sg.snap(sg.tool, _world(screen), sg.tool_vertical), sg.tool_vertical)
			build_point = Vector2.INF
	_sticks()


func _sticks() -> void:
	move = Vector2.ZERO
	aim = Vector2.ZERO
	for f in _fingers.values():
		if f["kind"] == "move":
			move = ((f["at"] - f["from"]) / _r()).limit_length(1.0)
		elif f["kind"] == "aim":
			aim = ((f["at"] - f["from"]) / _r()).limit_length(1.0)
	_hand = aim.length() >= (PULL_BACK if _hand else PULL)


## Всё отпустить: открылся экран, игру свернули, начался другой раунд.
func release_all() -> void:
	for f in _fingers.values():
		if f["kind"] == "btn" and f["key"] == "table":
			Input.action_release("cards")
	_fingers.clear()
	_taps.clear()
	_shot_ms = -10000
	target = null
	_target_at = Vector2.INF
	_sticks()
	cannon_axis = Vector3.ZERO
	build_point = Vector2.INF
	C.pad_stick = Vector2.ZERO
	game.cannon._drag = false
	game.cannon.touch_point = Vector2.INF
	for a in _pressed:
		if _pressed[a]:
			Input.action_release(a)
	_pressed.clear()


const HOLD := {"boost": "boost", "drift": "boost"}
const TAP := {"ability": "ability", "item": "ability", "reload": "reload"}


func _button(k: String, down: bool) -> void:
	if down and Profile.vibro_on:
		Input.vibrate_handheld(12)
	match k:
		"pause":
			if not down:
				game._set_pause(true)
		"table":
			if down:
				Input.action_press("cards")
				game.scoreboard.press()
			else:
				Input.action_release("cards")
		"emote":
			if not down:
				game.emotes.open_wheel(true)
		"rotate":
			if down:
				game.arena.siege.tool_vertical = not game.arena.siege.tool_vertical
		_:
			if down and TAP.has(k):
				_taps[TAP[k]] = Time.get_ticks_msec()


func _held(k: String) -> bool:
	return _fingers.values().any(func(f): return f["kind"] == "btn" and f["key"] == k)


# ---------- Стики → действия ----------

func _act(a: String, k: float) -> void:
	if k > 0.0:
		Input.action_press(a, k)
		_pressed[a] = true
	elif _pressed.get(a, false):
		Input.action_release(a)
		_pressed[a] = false


func _physics_process(_d: float) -> void:
	if C.pad:
		return
	if not in_battle():
		if _pressed.values().any(func(v): return v):
			release_all()
		return
	cannon_axis = Vector3(float(_held("cw")) - float(_held("ccw")), float(_held("more")) - float(_held("less")), float(_held("right")) - float(_held("left")))
	var me := _me()
	var out := Vector2.ZERO
	if me != null and not me.dead and not game.cannon.on:
		out = steer(me.rotation, move, _racing(), _held("brake"))
	_act("move_fwd", maxf(0.0, out.x))
	_act("move_back", maxf(0.0, -out.x))
	_act("turn_right", maxf(0.0, out.y))
	_act("turn_left", maxf(0.0, -out.y))
	var now := Time.get_ticks_msec()
	if auto_aim():
		var aimed := true
		_find_target(me)
		if _manual():
			C.pad_stick = aim.normalized()
			_swing = aim.angle()
		elif _target_at != Vector2.INF and me != null:
			var want := (_target_at - me.position).angle()
			_swing = rotate_toward(me.turret_angle, want, SWING * _d)
			aimed = absf(wrapf(want - _swing, -PI, PI)) < 0.12
			C.pad_stick = Vector2.from_angle(_swing)
		elif move.length() > DEAD and me != null:
			_swing = rotate_toward(me.turret_angle, move.angle(), SWING * _d)
			C.pad_stick = Vector2.from_angle(_swing)
		else:
			C.pad_stick = Vector2.ZERO
		# выстрел по короткому касанию не теряется, даже если пушка ещё не готова
		var tapped: bool = now - _shot_ms < TAP_MS and me != null and me.ammo == _shot_ammo
		var held := _has("aim") and (_hand or now - _down_ms >= THINK_MS)
		_act("fire", 1.0 if aimed and (held or tapped and not _has("aim")) else 0.0)
	else:
		C.pad_stick = aim
		_act("fire", 1.0 if aim.length() >= FIRE_AT and not _racing() else 0.0)
	_act("boost", 1.0 if _held("boost") or _held("drift") else 0.0)
	for a in ["ability", "reload"]:
		if a == "ability" and _taps.has(a) and me != null and not _racing() and me.ability_cd > 0.0 and now - int(_taps[a]) < TAP_MS:
			_act(a, 0.0)        # нажали чуть раньше, чем щит готов: сработает, как только зарядится
			continue
		_act(a, 1.0 if _taps.has(a) else 0.0)
		_taps.erase(a)


# ---------- Автоприцел ----------

## Ближайший враг на экране, до которого долетит снаряд; если все за стенами — просто ближайший.
## Дальше экрана не видит: стрелять в тех, кого игрок не видит, было бы нечестно.
func _find_target(me: Node2D) -> void:
	var was := target
	target = null
	_target_at = Vector2.INF
	if me == null or me.dead:
		return
	var spd := maxf(200.0, float(me.st.get("bullet_speed", 560.0)))
	if game.football.on and game.mode == "duel":
		var f: Node = game.football
		_target_at = f.bpos + f.bvel * me.position.distance_to(f.bpos) / spd * LEAD
		return
	var best := INF
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if id == me.peer_id or t.dead or game.same_team(id, me.peer_id) or game.arena.boss.untouchable(id) or not _on_screen(t.position):
			continue
		var d: float = me.position.distance_to(t.position)
		if t.protect_left > 0.0 or t.block_left > 0.0:
			d += 400.0
		if not _clear(me.position, t.position):
			d += WALLED
		if t == was:
			d -= 260.0 if _has("aim") else 130.0     # держится за цель, пока другой враг не окажется намного ближе
		if _manual() and absf(wrapf((t.position - me.position).angle() - aim.angle(), -PI, PI)) < 0.35:
			d -= 5000.0           # игрок показал пальцем на этого: он и останется целью
		if d < best:
			best = d
			target = t
	if target != null:
		var vel: Vector2 = target.get_real_velocity() if target.is_local() else target._target_vel
		_target_at = target.position + vel * me.position.distance_to(target.position) / spd * LEAD
		if _clear(me.position, target.position):
			return
	# врага на виду нет: фигуры «Полигона», чужие стены «Штурма»
	var near := 620.0
	if game.mode == "arena" and game.arena.submode in ["poly", "siege"]:
		var sg: Node = game.arena.siege
		for pid in game.props:
			var pr: Node2D = game.props[pid]
			if not is_instance_valid(pr) or pr.is_queued_for_deletion():
				continue
			var at: Vector2 = pr.position
			if game.arena.submode == "poly":
				if pid < game.arena.PolyScript.SHAPE_BASE:
					continue
			elif not sg.structs.has(pid) or int(sg.structs[pid]["team"]) == int(game.teams.get(me.peer_id, 0)):
				continue
			else:
				at = sg.structs[pid]["pos"]
			var d2 := me.position.distance_to(at)
			if d2 < near and _on_screen(at):
				near = d2
				target = null
				_target_at = at


func _on_screen(p: Vector2) -> bool:
	return get_viewport_rect().has_point(get_viewport().get_canvas_transform() * p)


func _clear(a: Vector2, b: Vector2) -> bool:
	return game.world.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(a, b, 1)).is_empty()


## «Телепорт»: автоприцел смотрит на врага, а прыгать надо туда, куда едешь.
func blink_angle(t: Node2D) -> float:
	if not auto_aim() or C.pad or _manual():
		return t.turret_angle
	return move.angle() if move.length() > DEAD else t.rotation


## Куда показывает стик, туда танк и едет: сам доворачивает корпус, а если показали назад — сдаёт задом.
## Возвращает (газ, поворот) в том виде, в каком их ждёт tank.gd: на заднем ходу он сам меняет знак поворота.
func steer(rot: float, s: Vector2, racing := false, brake := false) -> Vector2:
	var m := s.length()
	if brake:
		return Vector2(-1.0, -clampf(s.x, -1.0, 1.0) if m > DEAD else 0.0)
	if m < DEAD:
		_reverse = false
		return Vector2.ZERO
	var gas := clampf((m - DEAD) / (0.85 - DEAD), 0.25, 1.0)
	var diff := wrapf(s.angle() - rot, -PI, PI)
	if racing:
		# в гонке заднего хода стиком нет: показали назад — разворачиваемся
		return Vector2(1.0 if absf(diff) < 1.9 else 0.45, clampf(diff * 3.0, -1.0, 1.0))
	if absf(diff) > (1.92 if _reverse else 2.36):
		_reverse = true
		diff = wrapf(diff + PI, -PI, PI)
	else:
		_reverse = false
	var fwd := gas * maxf(0.0, cos(diff))
	var turn := clampf(diff * 4.0, -1.0, 1.0)
	return Vector2(-fwd, -turn) if _reverse and fwd > 0.0 else Vector2(fwd, turn)


# ---------- Телефон: «Назад» и сворачивание ----------

func _notification(what: int) -> void:
	if game == null or not C.touch or not is_inside_tree():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()
		Profile.save()
		if in_battle() and OS.has_feature("mobile"):
			game._set_pause(true)


func go_back() -> void:
	if game.emotes.open:
		game.emotes.close()
		return
	if root == null:
		if in_battle():
			game._set_pause(true)
		return
	if root == game.pause_panel:
		game._set_pause(false)
		return
	if root == game.menu_panel:
		if Time.get_ticks_msec() - _back_at < 2500:
			game._quit_game()
		_back_at = Time.get_ticks_msec()
		game.status_label.text = "Нажмите «Назад» ещё раз, чтобы выйти из игры"
		return
	var state := {"root": null, "after": []}
	game.pad_nav._walk(game.ui, state, game.ui.size)
	var list: Array = state["after"].filter(func(c): return c is BaseButton and not c.disabled)
	for b in list:
		if b.has_meta("pad_back") and str(b.get_meta("pad_back")) != "focus":
			game.pad_nav.activate(b)
			return
	for b in list:
		if b is Button and BACK_TEXTS.has(b.text):
			game.pad_nav.activate(b)
			return


## Поля экрана: вырез камеры и скруглённые углы. x — слева, y — справа, в единицах интерфейса.
static func side_margins(view: Vector2) -> Vector2:
	if not C.touch:
		return Vector2.ZERO
	var l := 0.0
	var r := 0.0
	var win := Vector2(DisplayServer.window_get_size())
	if OS.has_feature("mobile") and win.x > 0.0:
		var safe := DisplayServer.get_display_safe_area()
		if safe.size.x > 0:
			l = maxf(0.0, safe.position.x) * view.x / win.x
			r = maxf(0.0, win.x - safe.end.x) * view.x / win.x
	return Vector2(clampf(l, EDGE, view.x * 0.12), clampf(r, EDGE, view.x * 0.12))


# ---------- Рисование ----------

func _draw() -> void:
	if not in_battle():
		return
	var me := _me()
	var driving: bool = not game.cannon.on and me != null and not me.dead and game.phase != game.Phase.ROUND_END and not _building()
	if driving:
		_stick("move", _move_home(), move, false)
		if not _racing():
			if auto_aim():
				_fire_btn(me)
			else:
				_stick("aim", _aim_home(), aim, aim.length() >= FIRE_AT)
	for k in _btns:
		_draw_btn(k, _btns[k][0], _btns[k][1], me)


## Автоприцел: кнопка огня стоит на месте, палец на ней можно вести в сторону; на враге — метка, куда целимся.
func _fire_btn(me: Node2D) -> void:
	var c := _aim_home()
	var down := _has("aim")
	var hand := _manual()
	var pop := Art.pop
	var r := _r()
	var to_me := get_global_transform_with_canvas().affine_inverse() * get_viewport().get_canvas_transform()
	# под кнопку заехал танк — она почти прозрачная, иначе его не видно
	var see := 0.35 if game.tanks.values().any(func(t): return not t.dead and (to_me * t.position).distance_to(c) < r + 30.0) else 1.0
	if pop:   # выпуклая кнопка в материале стиля; прижатая темнее и без нижней кромки
		var red := Color("e23a2c") if Art.style == "table" else Color("ff4a34")
		if Art.style == "comic":
			draw_circle(c + Vector2(4, 6), r + 3.0, Color(Art.ink, see))
		draw_circle(c, r + 4.0, Color(Color("f0cf9c") if Art.style == "table" else Art.ink, see))
		draw_circle(c, r - 1.0, Color(red.darkened(0.38), see))
		draw_circle(c + Vector2(0, 0 if down else -5), r - 4.0, Color(red.darkened(0.15) if down else red, see))
		draw_arc(c + Vector2(0, 0 if down else -5), r - 14.0, PI * 1.15, PI * 1.6, 16, Color(1, 1, 1, 0.45 * see), 6.0, true)
	else:
		draw_circle(c, r + 3.0, Color(0, 0, 0, 0.3 * see))
		draw_circle(c, r, Color(0.93, 0.33, 0.22, (0.85 if down else 0.6) * see))
		draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.85 if down else 0.5), 4.0, true)
	var k := c + (aim * r * 0.6 if hand else Vector2.ZERO)
	draw_arc(k, 22.0, 0, TAU, 28, Color.WHITE, 4.0, true)
	draw_circle(k, 5.0, Color.WHITE)
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI / 2.0)
		draw_line(k + d * 15.0, k + d * 32.0, Color.WHITE, 4.0, true)
	# снаряды и перезарядка прямо на кнопке: видно, почему пушка молчит
	var full := int(me.st.get("ammo", 3))
	var wait: bool = me.reload_left > 0.0
	if wait:
		var k2 := clampf(1.0 - me.reload_left / maxf(float(me.st.get("reload", 1.4)), 0.01), 0.0, 1.0)
		draw_circle(c, r, Color(0, 0, 0, 0.45 * see))
		draw_arc(c, r - 7.0, -PI / 2.0, -PI / 2.0 + TAU * k2, 48, Color(ACCENT, 0.95), 9.0, true)
	elif full <= 12:
		for i in full:
			var p := c + Vector2.from_angle(PI / 2.0 - (i - (full - 1) / 2.0) * 0.22) * (r - 17.0)
			draw_circle(p, 6.5, Color(0, 0, 0, 0.6 * see))
			draw_circle(p, 4.5, Color(ACCENT, see) if i < me.ammo else Color(1, 1, 1, 0.15 * see))
	if hand:
		var from: Vector2 = to_me * me.position
		draw_line(from + aim.normalized() * 40.0, from + aim.normalized() * 190.0, Color(1, 1, 1, 0.45), 5.0, true)
	elif is_instance_valid(target) and not target.dead:
		var at: Vector2 = to_me * target.position
		var tr2: float = target.radius * to_me.get_scale().x + 14.0
		for i in 4:
			draw_arc(at, tr2, i * PI / 2.0 + 0.45, (i + 1) * PI / 2.0 - 0.45, 8, Color(0, 0, 0, 0.55), 7.0, true)
			draw_arc(at, tr2, i * PI / 2.0 + 0.45, (i + 1) * PI / 2.0 - 0.45, 8, Color(1, 0.42, 0.28, 0.95), 4.0, true)


func _stick(kind: String, home: Vector2, v: Vector2, hot: bool) -> void:
	var c := home
	var on := false
	for f in _fingers.values():
		if f["kind"] == kind:
			c = f["from"]
			on = true
	var a := 1.0 if on else 0.55
	draw_circle(c, _r(), Color(0, 0, 0, 0.2 * a) if not Art.pop else Color(Art.ink, 0.34 * a))
	draw_arc(c, _r(), 0, TAU, 48, Color(1, 1, 1, 0.45 * a), 3.0, true)
	if kind == "aim":
		# за этим кругом — огонь
		draw_arc(c, _r() * FIRE_AT, 0, TAU, 40, Color(1, 0.45, 0.3, (0.9 if hot else 0.5) * a), 2.0, true)
	var k := c + v * _r()
	draw_circle(k, 34.0, Color(1, 0.45, 0.3, 0.75) if hot else Color(1, 1, 1, (0.5 if not Art.pop else 0.85) * a))
	draw_arc(k, 34.0, 0, TAU, 32, Color(0, 0, 0, 0.5 * a), 2.0, true)
	if kind == "aim":
		draw_arc(k, 13.0, 0, TAU, 24, Color(0, 0, 0, 0.6 * a), 3.0, true)
		draw_circle(k, 3.5, Color(0, 0, 0, 0.6 * a))
	else:
		for i in 4:
			var d := Vector2.RIGHT.rotated(i * PI / 2.0)
			draw_colored_polygon(PackedVector2Array([k + d * 22.0, k + d * 12.0 + d.orthogonal() * 7.0, k + d * 12.0 - d.orthogonal() * 7.0]), Color(0, 0, 0, 0.5 * a))


func _label(c: Vector2, y: float, s: String, fs := 14, col := Color.WHITE) -> void:
	var f := ThemeDB.fallback_font
	draw_string_outline(f, Vector2(c.x - 100, y), s, HORIZONTAL_ALIGNMENT_CENTER, 200, fs, 5, Color(0, 0, 0, 0.85))
	draw_string(f, Vector2(c.x - 100, y), s, HORIZONTAL_ALIGNMENT_CENTER, 200, fs, col)


func _draw_btn(k: String, c: Vector2, r: float, me: Node2D) -> void:
	var down := _held(k)
	var col := Color(1, 1, 1, 0.55)
	var ready := 1.0
	match k:
		"ability":
			var ab := str(me.st.get("ability", "block"))
			ready = 1.0 - clampf(me.ability_cd / maxf(Cards.ability_cooldown(me.st, ab), 0.01), 0.0, 1.0)
			col = Color(0.5, 1.0, 0.88, 0.9) if ready >= 1.0 else Color(1, 1, 1, 0.35)
		"reload":
			ready = clampf(float(me.ammo) / maxf(1.0, float(me.st["ammo"])), 0.0, 1.0)
		"item":
			var held: Array = game.race.held.get(me.peer_id, [])
			if not held.is_empty():
				col = Color(game.race.ITEMS[held[0]][1], 0.95)
	var pop := Art.pop
	# у края поля танк заезжает прямо под кнопку (на экранах 16:9 там же и появляется): пока он там, кнопка прозрачная
	var see := 0.3 if game.tank_under(get_global_transform_with_canvas() * Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0).grow(14.0)) else 1.0
	if pop:
		if Art.style == "comic":
			draw_circle(c + Vector2(4, 5), r + 3.0, Color(Art.ink, see))
		draw_circle(c, r + (3.0 if Art.style != "comic" else 4.0), Color(Art.ink, (0.75 if Art.style == "pop" else 1.0) * see))
	draw_circle(c, r, Color(0, 0, 0, (0.5 if down else 0.32) * see) if not pop else Color(FACE[Art.style], (1.0 if down or Art.style != "pop" else 0.8) * see))
	if down:
		draw_circle(c, r, Color(ACCENT, 0.3))
	draw_arc(c, r, 0, TAU, 44, Color(col, col.a * 0.4), 3.0, true)
	if ready > 0.0:
		draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * ready, 44, col, 4.0, true)
	var w := Color(1, 1, 1, 0.9) if not Art.pop or Art.style == "pop" else Color(Art.ink, 0.95)
	match k:
		"pause":
			draw_rect(Rect2(c + Vector2(-9, -11), Vector2(6, 22)), w)
			draw_rect(Rect2(c + Vector2(3, -11), Vector2(6, 22)), w)
		"table":
			for i in 3:
				draw_rect(Rect2(c + Vector2(-13, -10 + i * 8), Vector2(5, 4)), ACCENT)
				draw_rect(Rect2(c + Vector2(-5, -10 + i * 8), Vector2(18, 4)), w)
			if game.mode == "arena" and not game.arena.my_offers.is_empty():
				draw_circle(c + Vector2(20, -20), 11.0, Color("e8452f"))
				_label(c + Vector2(20, 0), c.y - 15.0, str(game.arena.my_offers.size()), 14)
		"emote":
			draw_rect(Rect2(c + Vector2(-13, -12), Vector2(26, 18)), w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-7, 5), c + Vector2(3, 5), c + Vector2(-8, 14)]), w)
			for i in 3:
				draw_circle(c + Vector2(-7 + i * 7, -3), 2.2, Color(0, 0, 0, 0.75))
		"ability":
			var ab := str(me.st.get("ability", "block"))
			var ic: Texture2D = Art.icon("ab_" + ab) if Art.enabled() else null
			if ic:
				draw_texture_rect(ic, Rect2(c - Vector2(38, 38), Vector2(76, 76)), false, Color(1, 1, 1, 1.0 if ready >= 1.0 else 0.4))
			if me.ability_cd > 0.0:
				_label(c, c.y + 10.0, "%.0f" % ceilf(me.ability_cd), 28)
			elif Cards.ABILITIES.has(ab):
				_label(c, c.y + r + 6.0, tr(Cards.ABILITIES[ab][0]))
		"reload":
			draw_arc(c, 15.0, -PI * 0.35, PI * 1.25, 24, w, 4.0, true)
			var e := c + Vector2.from_angle(-PI * 0.35) * 15.0
			draw_colored_polygon(PackedVector2Array([e + Vector2(-10, -4), e + Vector2(5, -8), e + Vector2(3, 7)]), w)
		"boost", "drift":
			if k == "boost":
				for i in 2:
					var x := c.x - 13.0 + i * 13.0
					draw_polyline(PackedVector2Array([Vector2(x, c.y - 13), Vector2(x + 12, c.y), Vector2(x, c.y + 13)]), w, 5.0, true)
			else:
				_label(c, c.y + 7.0, tr("Занос"), 20)
				if me.drifting:
					draw_arc(c, r - 9.0, -PI / 2.0, -PI / 2.0 + TAU * me.drift_level() / 3.0, 44, me.DRIFT_COL[me.drift_level()], 8.0, true)
		"item":
			var held2: Array = game.race.held.get(me.peer_id, [])
			if held2.is_empty():
				_label(c, c.y + 5.0, tr("Предмет"), 15, Color(1, 1, 1, 0.5))
			else:
				var ic2: Texture2D = Art.icon("item_" + str(held2[0]))
				if ic2:
					draw_texture_rect(ic2, Rect2(c - Vector2(36, 36), Vector2(72, 72)), false)
				_label(c, c.y + r + 6.0, tr(game.race.ITEMS[held2[0]][0]) + (" +%d" % (held2.size() - 1) if held2.size() > 1 else ""))
		"brake":
			_label(c, c.y + 6.0, tr("Назад"), 16)
		"rotate":
			_label(c, c.y + 6.0, tr("Повернуть"), 16)
		"left", "right":
			var s := -1.0 if k == "left" else 1.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(16 * s, 0), c + Vector2(-9 * s, -16), c + Vector2(-9 * s, 16)]), w)
			if k == "left":
				_label(c + Vector2(46, 0), c.y - 48.0, tr("Проехать"))
		"ccw", "cw":
			var s2 := -1.0 if k == "ccw" else 1.0
			draw_arc(c, 15.0, -PI * 0.5 - s2 * PI * 0.45, -PI * 0.5 + s2 * PI * 0.35, 16, w, 4.0, true)
			var e2 := c + Vector2.from_angle(-PI * 0.5 + s2 * PI * 0.35) * 15.0
			draw_colored_polygon(PackedVector2Array([e2 + Vector2(-8, -3), e2 + Vector2(8, -3), e2 + Vector2(2 * s2, 9)]), w)
			if k == "ccw":
				_label(c + Vector2(44, 0), c.y - 46.0, tr("Угол"))
		"less", "more":
			draw_rect(Rect2(c + Vector2(-13, -3), Vector2(26, 6)), w)
			if k == "more":
				draw_rect(Rect2(c + Vector2(-3, -13), Vector2(6, 26)), w)
			else:
				_label(c + Vector2(44, 0), c.y - 46.0, tr("Сила"))
