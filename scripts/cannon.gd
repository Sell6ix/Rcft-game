extends "res://scripts/score_mode.gd"
## «Канонада»: танки на холмах, вид сбоку. Игрок задаёт угол и силу, снаряд летит дугой, ветер его сносит,
## взрывы меняют холмы. Ходы по очереди или залпом (все целятся вместе), всегда с таймером.
##
## Ходами управляет хост: rpc_turn — чей ход, rpc_fire — выстрел игрока, rpc_script — готовый расчёт
## залпа (cannon_sim.gd), который все копии проигрывают одинаково. Урон по сценарию наносит хост.

const Sim := preload("res://scripts/cannon_sim.gd")
const ViewScript := preload("res://scripts/cannon_view.gd")
const BotScript := preload("res://scripts/cannon_bot.gd")

const WINS := 3
const TURN := 15                   # секунд на ход (правило хоста «Время на ход»)
const REST := 0.55                 # пауза между ходами
const FUEL := 130.0                # сколько можно проехать за ход
const DRIVE := 85.0
const HIDE := 90.0
const MAX_WIND := 10
const CALM_LAPS := 6               # после стольких кругов ходов урон растёт, чтобы раунд не тянулся
const LAP_GROW := 0.25
const GRACE := 0.4
const EMPTY := {"shells": [], "events": [], "len": 0}

var h := PackedInt32Array():
	set(v):
		h = v
		if view:
			view.dirty = true
var h0 := PackedInt32Array()       # холмы в начале раунда: где земля не тронута, там трава
var wind := 0
var turn_no := 0
var stage := ""                    # aim — целятся, fly — снаряды в воздухе, rest — пауза
var active: Array = []             # чей ход (в режиме «залпом» — все живые)
var ready_ids: Array = []          # кто уже выстрелил в этом ходу
var left := 0.0
var aim: Dictionary = {}           # id → {a, p, k}
var ammo: Dictionary = {}          # id → {снаряд: сколько осталось}
var start_x: Dictionary = {}       # где танк стоял в начале хода
var fuel := 0.0                    # свой запас хода
var script_now: Dictionary = EMPTY
var play_t := 0.0                  # такт сценария
var ev_i := 0
var bombs: Array = []              # «Будильники» на земле: {x, o, dmg, r, left}
var domes: Array = []              # «Зонты» на карте: {x, o, r, left} — left снарядов ещё поймает
var stuck: Dictionary = {}         # id → true: в «Киселе», пока не выстрелит
var salvo := false                 # «залпом»: все целятся одновременно

var view: Node2D
var hud: Control
var _shots: Dictionary = {}        # хост: id → выстрел этого хода
var _order: Array = []
var _next := 0
var _rest := 0.0
var _bots: Dictionary = {}
var _sent_t := 0.0
var _sent_aim: Array = []
var _drag := false
var _tick := 0
var _last_words: Array = []        # хост: кто погиб с карточкой «Последнее слово»
var _my_shot := ""                 # задания: чем я выстрелил в этом сценарии
var _behind: Array = []            # кого в момент моего выстрела закрывал холм
var _counted: Dictionary = {}      # что из этого залпа уже засчитано
var _shook: Dictionary = {}        # чей взрыв последним тронул землю под танком
var last_trace: Dictionary = {}    # свой прошлый выстрел — подсказка для поправки
var debug_shape := -1


func _ready() -> void:
	view = ViewScript.new()
	view.name = "View"
	view.mode = self
	add_child(view)


func mode_name() -> String:
	return "Канонада"


func hint_key() -> String:
	return "cannon"


func wins_needed() -> int:
	return WINS


func pick_title() -> String:
	return "Раунд проигран — возьмите карточку для пушки"


func set_camera() -> void:
	super()
	var c: Camera2D = game.camera
	c.position = WORLD.get_center() + Vector2(0, 34)   # внизу экрана панель снарядов
	c.limit_left = -100000
	c.limit_right = 100000
	c.limit_top = -100000
	c.limit_bottom = 100000


func stop() -> void:
	super()
	h = PackedInt32Array()
	if view:
		view.clear()


func reset_round() -> void:
	super()
	stage = ""
	turn_no = 0
	active = []
	ready_ids = []
	script_now = EMPTY
	play_t = 0.0
	ev_i = 0
	_shots.clear()
	_bots.clear()
	_last_words.clear()
	last_trace = {}
	bombs = []
	domes = []
	stuck = {}
	_drag = false


func build_round(rnum: int, seed: int) -> void:
	reset_round()
	game.set_world(WORLD, [])
	set_camera()
	var rg := RandomNumberGenerator.new()
	rg.seed = seed
	var ids: Array = game.players.duplicate()
	var n := ids.size()
	var spots: Array = []
	for i in n:
		var x := lerpf(190.0, WORLD.size.x - 190.0, float(i) / maxf(1.0, n - 1)) + rg.randf_range(-70.0, 70.0)
		spots.append(x)
	h = Sim.generate(seed, spots)
	h0 = h.duplicate()
	view.build(seed)
	_order = []
	var kit := Sim.kit(seed)
	for i in n:
		var id: int = ids[(i + rnum) % n]     # стороны и очередь меняются каждый раунд
		game.spawn_tank(id, Vector2(spots[i], 0), 0.0)
		var t: Node2D = game.tanks[id]
		t.put(spots[i], Sim.rest_y(h, spots[i]))
		var right: bool = spots[i] < WORLD.size.x / 2.0
		var was: Dictionary = aim.get(id, {})
		aim[id] = {"a": -PI / 4.0 if right else -PI * 0.75, "p": float(was.get("p", 65.0)), "k": "ball"}
		t.turret_angle = aim[id]["a"]
		ammo[id] = full_ammo(game.stats[id], kit)
		start_x[id] = spots[i]
		_order.append(id)
	_next = 0


## Запас на раунд: «Болванка», набор раунда и снаряды от карточек.
static func full_ammo(st: Dictionary, kit: Array) -> Dictionary:
	var out := {}
	for k in Sim.KINDS:
		var n: int = Sim.KINDS[k]["n"] if k == "ball" or kit.has(k) else 0
		if n > 0:
			n += int(st.get("cn_ammo", 0))
		n = -1 if n < 0 else n + int(st.get("cnk_" + k, 0))
		if n != 0:
			out[k] = n
	return out


func me() -> int:
	return multiplayer.get_unique_id()


func my_tank() -> Node2D:
	return game.tanks.get(me())


## Мой ход и я ещё не выстрелил.
func my_turn() -> bool:
	return stage == "aim" and live() and active.has(me()) and not ready_ids.has(me()) and my_tank() != null and not my_tank().dead


## Целиться и выбирать снаряд можно и в чужой ход — время не пропадает.
func can_prepare() -> bool:
	var t := my_tank()
	return on and t != null and not t.dead and not game.takeover.has(me()) and game.phase in [game.Phase.COUNTDOWN, game.Phase.FIGHT]


func alive() -> Array:
	return game.tanks.keys().filter(func(id): return not game.tanks[id].dead)


func damage_mult() -> float:
	var n := maxi(1, game.players.size())
	var lap := turn_no - 1 if salvo else (turn_no - 1) / n
	var calm := CALM_LAPS if n <= 2 else CALM_LAPS - 2     # вчетвером круг и так длинный
	return 1.0 + LAP_GROW * maxi(0, lap - calm + 1)


# ---------- Ход игры ----------

func _physics_process(delta: float) -> void:
	if not on or h.is_empty():
		return
	_tick += 1
	if stage == "fly":
		var was := int(play_t)
		play_t += delta / Sim.DT
		for i in int(play_t) - was:
			_play_tick(was + i + 1)
	if not live():
		return
	clock += delta
	if stage == "aim":
		left -= delta
		_aim_tick(delta)
	if not is_host() or game.round_over_sent:
		return
	match stage:
		"":
			_host_turn()
		"aim":
			if _shots.size() >= active.size() or left < -GRACE:
				_host_launch()
		"fly":
			if play_t >= float(script_now["len"]):
				_host_after()
		"rest":
			_rest -= delta
			if _rest <= 0.0:
				_host_turn()


func _host_turn() -> void:
	var live_ids := alive()
	if live_ids.is_empty():
		return
	var who: Array = []
	if salvo:
		who = live_ids
	else:
		for i in _order.size():
			var id: int = _order[(_next + i) % _order.size()]
			if live_ids.has(id):
				who = [id]
				_next = (_next + i + 1) % _order.size()
				break
	for id in who:
		var t: Node2D = game.tanks[id]
		var heal := float(t.st.get("cn_heal", 0.0))
		if heal > 0.0 and turn_no >= game.players.size() and t.hp < float(t.st["max_hp"]):
			game.rpc_set_hp.rpc(id, minf(t.hp + heal, float(t.st["max_hp"])), t.shield_left, false)
	var xs := {}
	for id in game.tanks:
		xs[id] = game.tanks[id].position.x
	var w := clampi(wind + game.rng.randi_range(-6, 6), -MAX_WIND, MAX_WIND)
	if absi(w) < 2:
		w = 2 if game.rng.randf() < 0.5 else -2       # полного штиля не бывает
	_shots.clear()
	rpc_turn.rpc(who, turn_no + 1, w, float(game.rules.lim("turn", TURN)), xs, hash(h))


@rpc("authority", "call_local", "reliable")
func rpc_turn(who: Array, no: int, w: int, sec: float, xs: Dictionary, ground_hash: int) -> void:
	if not on:
		return
	_finish_script()
	active = who
	turn_no = no
	wind = w
	left = sec
	stage = "aim"
	ready_ids = []
	fuel = reach_of(me())
	for id in xs:
		if game.tanks.has(id):
			var t: Node2D = game.tanks[id]
			t.put(xs[id], Sim.rest_y(h, xs[id]))
			start_x[id] = xs[id]
	if not is_host() and hash(h) != ground_hash:
		rpc_ask_ground.rpc_id(1)
	_bots.clear()
	for id in who:
		if _brain(id):
			_bots[id] = BotScript.new(self, id)
	if damage_mult() > 1.0 and (salvo or (no - 1) % maxi(1, game.players.size()) == 0):
		game.flash_text(tr("Снаряды усилены: урон ×%.2f") % damage_mult(), 1.4)
	elif who.has(me()) and not salvo and not game.autotest:
		game.flash_text(tr("Ваш ход!"), 0.9)
	if who.has(me()):
		Sfx.play("level", null, -12.0)
	if hud:
		hud.queue_redraw()


## Земля у клиента разошлась с хостом (не должна, но лучше проверить, чем играть на разных холмах).
@rpc("any_peer", "reliable")
func rpc_ask_ground() -> void:
	if is_host():
		rpc_ground.rpc_id(multiplayer.get_remote_sender_id(), h)


@rpc("authority", "reliable")
func rpc_ground(p_h: PackedInt32Array) -> void:
	if p_h.size() != Sim.N:
		return
	if game.autotest:
		print("[cannon] земля разошлась — взята у хоста")
	h = p_h
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		t.put(t.position.x, Sim.rest_y(h, t.position.x))


## Где считается ход бота: у хоста — боты и вышедшие игроки, в автотестах — и свой танк.
func _brain(id: int) -> bool:
	return (is_host() and game.ai_driven(id)) or (game.autopilot and id == me())


func _aim_tick(delta: float) -> void:
	for id in active:
		if is_host() and game.ai_driven(id) and not _bots.has(id) and not _shots.has(id):
			_bots[id] = BotScript.new(self, id)     # игрок вышел в свой ход
	for id in _bots.keys():
		if not game.tanks.has(id) or ready_ids.has(id):
			_bots.erase(id)
			continue
		var b: RefCounted = _bots[id]
		b.step(delta)
		if _tick % 6 == 0:
			_send_aim(id)
		if b.done:
			_bots.erase(id)
			_shoot(id)
	if my_turn() and left <= 0.0 and not _brain(me()):
		_shoot(me())       # время вышло — стреляем как нацелились


func _shoot(id: int) -> void:
	var d: Dictionary = aim[id]
	var x: float = game.tanks[id].position.x
	if is_host():
		_host_shot(id, x, d["a"], d["p"], d["k"])
	else:
		ready_ids.append(id)
		rpc_fire.rpc_id(1, x, d["a"], d["p"], d["k"], turn_no)


func fire() -> void:
	if my_turn():
		_shoot(me())


@rpc("any_peer", "reliable")
func rpc_fire(x: float, a: float, p: float, k: String, no: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and no == turn_no and not game.ai_driven(id):
		_host_shot(id, x, a, p, k)


func _host_shot(id: int, x: float, a: float, p: float, k: String) -> void:
	if stage != "aim" or not active.has(id) or _shots.has(id) or not game.tanks.has(id):
		return
	_set_aim(id, x, a, p, k)
	var t: Node2D = game.tanks[id]
	var d: Dictionary = aim[id]
	_shots[id] = {"id": id, "x": t.position.x, "y": t.ground_y(), "a": d["a"], "p": d["p"], "k": d["k"], "st": t.st, "mul": 0.5 if stuck.has(id) else 1.0}
	if _shots.size() < active.size():
		rpc_locked.rpc(id)


## «Залпом»: этот игрок уже готов, ждём остальных.
@rpc("authority", "call_local", "reliable")
func rpc_locked(id: int) -> void:
	if not ready_ids.has(id):
		ready_ids.append(id)


## Сколько танк может проехать за ход.
func reach_of(id: int) -> float:
	return 0.0 if stuck.has(id) else FUEL * float(game.stats.get(id, {}).get("cn_fuel", 1.0))


func has_ammo(id: int, k: String) -> bool:
	return int(ammo.get(id, {}).get(k, 0)) != 0


## Наведение с проверкой: угол, сила, снаряд и место в пределах топлива.
func _set_aim(id: int, x: float, a: float, p: float, k: String) -> void:
	if not game.tanks.has(id) or not (is_finite(x) and is_finite(a) and is_finite(p)):
		return
	var t: Node2D = game.tanks[id]
	var d: Dictionary = aim[id]
	d["a"] = fix_angle(a)
	d["p"] = clampf(p, 5.0, 100.0)
	d["k"] = k if has_ammo(id, k) else "ball"
	if active.has(id) and stage == "aim" and not t.dead:
		var reach := reach_of(id) + 6.0
		var nx := clampf(x, maxf(Sim.MIN_X, start_x[id] - reach), minf(WORLD.size.x - Sim.MIN_X, start_x[id] + reach))
		if absf(nx - t.position.x) > 0.5:
			t.put(nx, Sim.rest_y(h, nx))


## Ствол ходит от чуть ниже горизонта слева до чуть ниже горизонта справа.
static func fix_angle(a: float) -> float:
	a = wrapf(a, -PI * 1.5, PI * 0.5)
	return clampf(a, -PI - 0.4, 0.4)


func _send_aim(id: int) -> void:
	var d: Dictionary = aim[id]
	var now := [id, snappedf(game.tanks[id].position.x, 0.1), snappedf(d["a"], 0.001), snappedf(d["p"], 0.1), d["k"]]
	if now == _sent_aim:
		return
	_sent_aim = now
	rpc_aim.rpc(id, turn_no, now[1], now[2], now[3], now[4])


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func rpc_aim(id: int, no: int, x: float, a: float, p: float, k: String) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not on or no != turn_no or not aim.has(id) or not (from == id or (from == 1 and game.ai_driven(id))):
		return
	if not _shots.has(id):
		_set_aim(id, x, a, p, k)


# ---------- Залп ----------

func _host_launch() -> void:
	for id in active:
		if not _shots.has(id) and game.tanks.has(id) and not game.tanks[id].dead:
			_host_shot(id, game.tanks[id].position.x, aim[id]["a"], aim[id]["p"], aim[id]["k"])
	var used := {}
	for id in _shots:
		used[id] = _shots[id]["k"]
	var sim := Sim.new()
	sim.fuse = 1 if salvo else maxi(1, alive().size() - 1)
	var due: Array = [] if used.is_empty() else bombs.filter(func(b): return b["left"] <= 1)
	var d := sim.simulate(h, _bodies(), _shots.values(), wind, randi(), damage_mult(), _foe, due, domes)
	rpc_script.rpc(d, used)


func _foe(a: int, b: int) -> bool:
	return a != b and not game.same_team(a, b)


func _bodies() -> Dictionary:
	var out := {}
	for id in alive():
		var t: Node2D = game.tanks[id]
		out[id] = {"x": t.position.x, "y": t.ground_y(), "fall": float(t.st.get("cn_fall", 1.0))}
	return out


@rpc("authority", "call_local", "reliable")
func rpc_script(d: Dictionary, used: Dictionary) -> void:
	if not on:
		return
	_finish_script()
	script_now = d
	play_t = 0.0
	ev_i = 0
	stage = "fly"
	_drag = false
	_note_shot(str(used.get(me(), "")))
	if not used.is_empty():
		for b in bombs:
			b["left"] -= 1
	for id in used:
		var k: String = used[id]
		stuck.erase(id)
		if int(ammo.get(id, {}).get(k, 0)) > 0:
			ammo[id][k] -= 1
			if ammo[id][k] == 0 and aim[id]["k"] == k:
				aim[id]["k"] = "ball"
		if game.tanks.has(id):
			var t: Node2D = game.tanks[id]
			t.kick()
			var at: Vector2 = Sim.muzzle(t.position.x, t.ground_y(), t.turret_angle)
			game.spawn_fx(at, 14.0, Color(1, 0.9, 0.6), 0.14, true)
			game._spawn_look_fx(id, "flash", at, t.turret_angle)
			view.smoke(at, 11.0, Color(0.93, 0.92, 0.9, 0.7))
			Sfx.play("shot_mortar", at, 0.0)
	if used.has(me()):
		game.shake(3.0)
		last_trace = {}
		for s in d["shells"]:
			if s["o"] == me():
				last_trace = {"pts": s["pts"]}
				break
	if hud:
		hud.queue_redraw()


func _play_tick(t: int) -> void:
	var evs: Array = script_now["events"]
	while ev_i < evs.size() and int(evs[ev_i][0]) <= t:
		ev_i += 1
		_apply(evs[ev_i - 1])
	for id in game.tanks:
		game.tanks[id].fall_tick(h)


## Досмотреть сценарий мгновенно: следующий ход пришёл раньше, чем у нас догорел прошлый.
func _finish_script() -> void:
	var evs: Array = script_now["events"]
	while ev_i < evs.size():
		ev_i += 1
		_apply(evs[ev_i - 1])
	script_now = EMPTY
	ev_i = 0


## Запомнить для заданий свой выстрел и врагов, которых в этот момент закрывал холм.
func _note_shot(k: String) -> void:
	_my_shot = k
	_behind = []
	_counted = {}
	_shook = {}
	var t := my_tank()
	if k == "" or t == null:
		return
	for id in alive():
		if _foe(me(), id) and hidden(pivot(t), pivot(game.tanks[id])):
			_behind.append(id)


## Спрятан ли b от a за настоящим холмом: он поднимается над прямой между ними хотя бы на HIDE.
## Мелкие бугры закрывают врага почти всегда, поэтому не в счёт.
func hidden(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, int(a.distance_to(b) / 8.0))
	for i in n:
		var p := a.lerp(b, float(i) / n)
		if p.y - Sim.ground(h, p.x) > HIDE:
			return true
	return false


## Задания и достижения: что мой снаряд сделал врагам.
func _credit(e: Array) -> void:
	if e[1] in ["boom", "push", "flat"]:
		for id in game.tanks:
			if absf(game.tanks[id].position.x - e[2].x) < float(e[4]) + 20.0:
				_shook[id] = e[3]
	if e[1] == "fall":
		if int(_shook.get(e[2], 0)) == me() and _foe(me(), e[2]):
			game.progress.event("cn_fall")
		return
	var dmg := Sim.hurt_of(e)
	if dmg.is_empty() or int(e[3]) != me():
		return
	var foes: Array = dmg.keys().filter(func(id): return _foe(me(), id) and game.tanks.has(id) and not game.tanks[id].dead)
	var clock_bomb: bool = e.size() > 6 and str(e[6]) == "clock"      # «Будильник» взрывается позже, в чужом сценарии
	var k := "clock" if clock_bomb else _my_shot
	if foes.is_empty() or k == "":
		return
	if not _counted.has(k):
		_counted[k] = true
		game.progress.event("cn_hit")
		game.progress.collect("cn_kinds", k)
	if not clock_bomb and not _counted.has("behind") and foes.any(func(id): return _behind.has(id)):
		_counted["behind"] = true
		game.progress.event("cn_behind")


func _apply(e: Array) -> void:
	_credit(e)
	Sim.reshape(h, e)
	match e[1]:
		"boom":
			view.boom(e[2], e[4], str(e[6]))
			if str(e[6]) == "clock":
				bombs = bombs.filter(func(b): return b["left"] > 0 or absf(b["x"] - e[2].x) > 1.0)
			_host_hurt(e[5], e[3])
			if str(e[6]) == "leech":
				_drain(e[5], e[3])
		"hit":
			view.zap(e[2])
			_host_hurt(e[5], e[3])
		"quake":
			view.quake(e[2], e[4])
			_host_hurt(e[5], e[3])
		"glue":
			view.splash(e[2], e[4])
			for id in e[5]:
				stuck[id] = true
			_host_hurt(e[5], e[3])
		"push":
			view.ring(e[2], e[4], str(e[6]) == "magnet")
			for id in e[7]:
				if game.tanks.has(id):
					game.tanks[id].fall.merge({"vx": e[7][id][0], "vy": e[7][id][1]}, true)
			_host_hurt(e[5], e[3])
		"plant":
			bombs.append(e[2].duplicate())
			view.thud_at(Vector2(e[2]["x"], Sim.ground(h, e[2]["x"])))
		"jump":
			if game.tanks.has(e[2]) and not game.tanks[e[2]].dead:
				var t: Node2D = game.tanks[e[2]]
				view.ring(t.position, 60.0, true)
				t.put(e[3], Sim.rest_y(h, e[3]))
				view.ring(t.position, 60.0, false)
		"pile":
			view.dust(e[2], e[3])
		"flat":
			view.dust(e[2], e[4])
			_host_hurt(e[5], e[3])
		"bore":
			view.bore(e[2])
		"bolt":
			view.bolt(e[2])
		"dome":
			domes = domes.filter(func(d): return absf(d["x"] - e[2]["x"]) > 1.0)
			domes.append(e[2].duplicate())
			view.ring(Vector2(e[2]["x"], Sim.ground(h, e[2]["x"])), e[2]["r"], false)
		"block":
			for d in domes:
				if absf(d["x"] - e[3]) < 1.0:
					d["left"] -= 1
			domes = domes.filter(func(d): return d["left"] > 0)
			view.block(e[2])
		"fire":
			view.fire(e[4])
			_host_hurt(e[5], e[3], true)
		"fall":
			view.thud(game.tanks.get(e[2]))
			_host_hurt({e[2]: e[3]}, e[2])
		"thud":
			view.thud(game.tanks.get(e[2]))
		"split": view.pop(e[2])
		"dig": view.dig(e[2])
		"mark": view.mark(e[2])


## Прямой урон считает хост; остальные получают его обычными вызовами здоровья.
func _host_hurt(dmg: Dictionary, by: int, dot := false) -> void:
	if not is_host():
		return
	for id in dmg:
		if game.tanks.has(id) and not game.tanks[id].dead:
			game.host_damage(id, float(dmg[id]), by, dot)


## «Пиявка»: отнятое у врагов возвращается стрелявшему.
func _drain(dmg: Dictionary, by: int) -> void:
	var t: Node2D = game.tanks.get(by)
	if t == null or t.dead:
		return
	var sum := 0.0
	for id in dmg:
		if _foe(by, id):
			sum += float(dmg[id])
	if sum > 0.0:
		view.heal(t.position)
		if is_host():
			game.rpc_set_hp.rpc(by, minf(t.hp + sum, float(t.st["max_hp"])), t.shield_left, false)


## Погиб (вызывает main на хосте).
func host_on_death(id: int) -> void:
	if float(game.stats[id].get("cn_last", 0.0)) > 0.0:
		_last_words.append(id)


func _host_after() -> void:
	if not _last_words.is_empty():
		var id: int = _last_words.pop_front()
		var t: Node2D = game.tanks[id]
		rpc_script.rpc(Sim.new().blast(h, _bodies(), t.position, id, float(t.st["cn_last"]), 95.0, _foe), {})
		return
	var teams := {}
	for id in alive():
		teams[game.teams[id]] = true
	if teams.size() <= 1:
		stage = "over"
		if game.autotest:
			print("[cannon] раунд %d: ходов %d, %.0f с, победил %s" % [game.round_num, turn_no, clock, teams.keys()])
		game._host_finish_round(teams.keys()[0] if teams.size() == 1 else NOBODY)
		return
	stage = "rest"
	_rest = REST


const NOBODY := -1


# ---------- Управление ----------

func _process(delta: float) -> void:
	if not on or h.is_empty():
		return
	for id in aim:
		if game.tanks.has(id) and not game.tanks[id].dead:
			var t: Node2D = game.tanks[id]
			var own: bool = id == me() or _bots.has(id)
			t.turret_angle = aim[id]["a"] if own else lerp_angle(t.turret_angle, aim[id]["a"], 1.0 - exp(-delta * 14.0))
	if can_prepare() and not _brain(me()) and not blocked():
		_control(delta)


func blocked() -> bool:
	return game.pause_open or game.pad_nav.blocks_tank() or game.card_screen_open() or game.scoreboard.visible \
		or (game.settings_panel != null and game.settings_panel.visible)


func _key(k: int) -> bool:
	return Input.is_physical_key_pressed(k)


var _hold := 0.0
var touch_point := Vector2.INF     # палец на поле (touch.gd), иначе прицел ведёт мышь


func _control(delta: float) -> void:
	var C: GDScript = game.ControlsScript
	var d: Dictionary = aim[me()]
	var t := my_tank()
	# тонкая наводка: стрелки (крестовина), чем дольше держать — тем быстрее
	var pad: bool = C.pad
	var da := 0.0
	var dp := 0.0
	var dx := 0.0
	if pad:
		var dv: Vector2 = game.pad_nav._dpad
		var ls: Vector2 = game.pad_nav.left_stick()
		da = dv.x
		dp = -dv.y
		if absf(ls.y) > 0.35 and absf(ls.y) > absf(ls.x):
			dp = -ls.y
		if absf(ls.x) > 0.35 and absf(ls.x) >= absf(ls.y):
			dx = signf(ls.x)
		var rs: Vector2 = C.pad_aim()
		if rs != Vector2.ZERO:
			d["a"] = lerp_angle(d["a"], rs.angle(), 1.0 - exp(-delta * 7.0))
	elif C.touch:
		da = game.touch.cannon_axis.x
		dp = game.touch.cannon_axis.y
		dx = game.touch.cannon_axis.z
	else:
		da = float(_key(KEY_RIGHT)) - float(_key(KEY_LEFT))
		dp = float(_key(KEY_UP)) - float(_key(KEY_DOWN)) + float(_key(C.primary("move_fwd"))) - float(_key(C.primary("move_back")))
		dx = float(_key(C.primary("turn_right"))) - float(_key(C.primary("turn_left")))
	if da != 0.0 or dp != 0.0:
		_hold += delta
		var fast := clampf(_hold * 1.6 - 0.25, 0.12, 1.0)
		d["a"] += da * fast * 1.1 * delta
		d["p"] += clampf(dp, -1.0, 1.0) * fast * 42.0 * delta
	else:
		_hold = 0.0
	if _drag:
		var v := (touch_point if touch_point != Vector2.INF else get_global_mouse_position()) - pivot(t)
		if v.length() > 14.0:
			d["a"] = v.angle()
			d["p"] = v.length() / DRAG_FULL * 100.0
	d["a"] = fix_angle(wrapf(d["a"], -PI * 1.5, PI * 0.5))
	d["p"] = clampf(d["p"], 5.0, 100.0)
	if dx != 0.0 and my_turn() and fuel > 0.0:
		drive(me(), dx, delta)
	_sent_t += delta
	if _sent_t > 0.08 and stage == "aim" and active.has(me()) and not ready_ids.has(me()):
		_sent_t = 0.0
		_send_aim(me())


const DRAG_FULL := 260.0           # мышь на таком расстоянии от танка — полная сила


func pivot(t: Node2D) -> Vector2:
	return Vector2(t.position.x, t.ground_y() - Sim.BARREL_UP)


## Проехать по склону. Возвращает false, если дальше не пускает круча, край или пустой бак.
func drive(id: int, dir: float, delta: float) -> bool:
	var t: Node2D = game.tanks[id]
	var x := t.position.x
	var up := (Sim.rest_y(h, x) - Sim.rest_y(h, x + dir * 9.0)) / 9.0     # > 0 — в гору
	if up > 1.75:
		return false
	if stuck.has(id):
		return false
	var step := DRIVE * clampf(1.0 - up * 0.45, 0.3, 1.3) * delta
	if id == me():
		step = minf(step, fuel)
		fuel -= step
	var nx := clampf(x + dir * step, Sim.MIN_X, WORLD.size.x - Sim.MIN_X)
	t.put(nx, Sim.rest_y(h, nx))
	return absf(nx - x) > 0.01


func pick(k: String) -> void:
	if can_prepare() and has_ammo(me(), k) and aim[me()]["k"] != k:
		aim[me()]["k"] = k
		Sfx.play("ui_hover", null, -8.0)
		if hud:
			hud.queue_redraw()


func pick_next(dir: int) -> void:
	var list: Array = ammo.get(me(), {}).keys().filter(func(k): return has_ammo(me(), k))
	if list.is_empty() or not aim.has(me()):
		return
	pick(list[posmod(list.find(aim[me()]["k"]) + dir, list.size())])


## Кнопки, которые не дошли до интерфейса. Клик мимо панели — прицел мышью, огонь — пробел или кнопка.
func _unhandled_input(ev: InputEvent) -> void:
	if not on:
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
		_drag = false
	if not can_prepare() or blocked():
		return
	if ev is InputEventMouseButton and ev.pressed:
		match ev.button_index:
			MOUSE_BUTTON_LEFT: _drag = true
			MOUSE_BUTTON_WHEEL_UP: pick_next(-1)
			MOUSE_BUTTON_WHEEL_DOWN: pick_next(1)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		var kc: int = ev.physical_keycode
		if kc in [game.ControlsScript.primary("fire"), KEY_ENTER, KEY_KP_ENTER]:
			fire()
		elif kc >= KEY_0 and kc <= KEY_9:
			var list: Array = ammo.get(me(), {}).keys()
			var i := posmod(kc - KEY_1, 10)          # «0» — десятая клетка
			if i < list.size():
				pick(list[i])
		elif kc == game.ControlsScript.primary("ability"):
			pick_next(1)
		elif kc == KEY_Q:
			pick_next(-1)
	elif ev is InputEventJoypadButton and ev.pressed:
		match ev.button_index:
			JOY_BUTTON_LEFT_SHOULDER: pick_next(-1)
			JOY_BUTTON_RIGHT_SHOULDER: pick_next(1)
			JOY_BUTTON_A: fire()
	elif ev is InputEventJoypadMotion and ev.axis == JOY_AXIS_TRIGGER_RIGHT:
		var down: bool = ev.axis_value > 0.5
		if down and not _trigger:
			fire()
		_trigger = down


var _trigger := false


# ---------- Шапка ----------

func hud_text() -> String:
	var parts: Array = []
	for t in game.team_ids():
		parts.append("%s %d" % [game._team_name(t), int(game.wins.get(t, 0))])
	return "   ".join(parts) + game.goal_short()


func death_text() -> String:
	var t := my_tank()
	return tr("Танк уничтожен — досматриваем раунд") if live() and t != null and t.dead else ""


func result_text(winner: int) -> String:
	var who: Array = game.team_members(winner)
	return tr("Вы выиграли раунд!") if who == [me()] else tr("Раунд выигран: %s") % game._team_name(winner)


## Чей ход, для полоски под шапкой.
func turn_text() -> String:
	if stage != "aim":
		return ""
	if salvo:
		if my_turn():
			return tr("Все целятся — прицельтесь и стреляйте")
		return tr("Готовы: %d из %d") % [ready_ids.size(), active.size()]
	if active.has(me()):
		return tr("Ваш ход")
	return tr("Ходит %s — можно прицелиться заранее") % str(game.names.get(active[0], "?")) if not active.is_empty() else ""
