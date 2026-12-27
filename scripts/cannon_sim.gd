extends RefCounted
## «Канонада»: чистый расчёт без узлов и сети — холмы, полёт и действие снарядов.
##
## Хост в момент выстрела просчитывает залп целиком (simulate) и рассылает готовый сценарий: пути
## снарядов и события по времени (взрывы, насыпи, падения танков, урон). Все копии игры его просто
## проигрывают, поэтому картинка у всех одна и от задержки сети не зависит. Землю события меняют
## одними и теми же целочисленными функциями carve() и pile(). Боты примеряют выстрелы тем же расчётом.

const W := 1600.0
const STEP := 2                    # ширина столбика земли
const N := 801                     # столбиков: x = i * STEP
const BED := 800                   # ниже — скала, она не разрушается
const TOP := 240                   # выше насыпь не растёт
const G := 420.0
const SPEED := 8.6                 # скорость снаряда на единицу силы выстрела
const WIND := 9.0                  # ускорение на единицу ветра
const DT := 1.0 / 60.0
const PTS := 3                     # точка пути — раз в столько тактов
const MAX_TICKS := 60 * 14
const BODY := 23.0                 # радиус танка для попаданий
const BODY_UP := 20.0              # центр танка над землёй
const BARREL_UP := 32.4            # ось ствола над землёй
const BARREL_LEN := 43.0
const FALL_FREE := 60.0            # с такой высоты падать не больно
const FALL_DMG := 0.4
const FALL_MAX := 45.0             # одним падением здоровый танк не убить
const SELF := 0.5                  # свой взрыв бьёт вполсилы
const MIN_X := 40.0

## n — штук на раунд (-1 — без счёта), dmg — урон у центра, r — радиус взрыва.
## Порядок — порядок на панели. Снаряды с "card" появляются только от карточек, остальные раздаёт kit().
const KINDS := {
	"ball": {"name": "Болванка", "desc": "простой надёжный снаряд, не кончается", "n": -1, "dmg": 36, "r": 48, "col": Color("d6dbe6")},
	"triple": {"name": "Тройчатка", "kit": "air", "desc": "три снаряда веером", "n": 2, "dmg": 18, "r": 34, "col": Color("ffb347")},
	"cluster": {"name": "Гроздь", "kit": "air", "desc": "в верхней точке распадается на пять", "n": 1, "dmg": 20, "r": 30, "col": Color("c9a0ff")},
	"mole": {"name": "Крот", "kit": "land", "desc": "зарывается в землю и взрывается внутри холма", "n": 2, "dmg": 40, "r": 66, "col": Color("c98a5a")},
	"roller": {"name": "Каток", "kit": "land", "desc": "катится по склону, пока не упрётся в танк", "n": 2, "dmg": 38, "r": 50, "col": Color("ffe066")},
	"bouncer": {"name": "Попрыгун", "kit": "air", "desc": "три прыжка, взрыв на каждом", "n": 2, "dmg": 18, "r": 32, "col": Color("7ee081")},
	"dirt": {"name": "Насыпь", "kit": "help", "desc": "вырастает холм: укрытие для вас или стена перед врагом", "n": 1, "dmg": 0, "r": 72, "col": Color("a8794c")},
	"needle": {"name": "Гвоздь", "kit": "air", "desc": "летит быстро и почти прямо, ветер не мешает; бьёт только точно в танк", "n": 1, "dmg": 54, "r": 15, "col": Color("9be7ff")},
	"boomer": {"name": "Бумеранг", "kit": "air", "desc": "в верхней точке разворачивается и бьёт врага в спину, из-за холма", "n": 2, "dmg": 34, "r": 46, "col": Color("ffcf5a")},
	"far": {"name": "Дальнобой", "kit": "air", "desc": "чем дольше летит, тем больнее бьёт: цельтесь повыше", "n": 1, "dmg": 62, "r": 48, "col": Color("ff9d3a")},
	"chute": {"name": "Парашют", "kit": "air", "desc": "в верхней точке раскрывает купол и плывёт по ветру; большой взрыв", "n": 1, "dmg": 54, "r": 78, "col": Color("f4f0e0")},
	"drill": {"name": "Бур", "kit": "land", "desc": "входит в холм и роет ровно вперёд, прокладывая проход насквозь", "n": 2, "dmg": 42, "r": 50, "col": Color("9fb4c8")},
	"iron": {"name": "Утюг", "kit": "land", "desc": "разглаживает землю вокруг: вершины срезает, ямы засыпает", "n": 1, "dmg": 20, "r": 170, "col": Color("c7a27a")},
	"spider": {"name": "Паучок", "kit": "land", "desc": "упал — и бежит по земле к ближайшему врагу, даже в гору, но недалеко", "n": 1, "dmg": 30, "r": 36, "col": Color("b06bff")},
	"quake": {"name": "Дрожь", "kit": "land", "desc": "волна бежит по земле в обе стороны и бьёт всех, кто на ней стоит", "n": 1, "dmg": 30, "r": 290, "col": Color("d99a5b")},
	"jump": {"name": "Прыжок", "kit": "help", "desc": "не ранит: ваш танк переносится туда, куда упал снаряд", "n": 1, "dmg": 0, "r": 0, "col": Color("8ff0e0")},
	"dome": {"name": "Зонт", "kit": "help", "desc": "купол там, где упал: ловит два вражеских снаряда. Можно накрыть себя", "n": 1, "dmg": 0, "r": 78, "col": Color("58c8ff")},
	"swap": {"name": "Рокировка", "kit": "help", "desc": "не ранит: вы меняетесь местами с врагом, возле которого упал снаряд", "n": 1, "dmg": 0, "r": 110, "col": Color("ffd0f0")},
	"beam": {"name": "Луч", "kit": "trick", "desc": "летит по прямой сквозь холмы и всех врагов; сила — дальность", "n": 1, "dmg": 27, "r": 8, "col": Color("ff5a7a")},
	"clock": {"name": "Будильник", "kit": "trick", "desc": "ложится на землю и взрывается через ход: враг успеет отъехать, если хватит топлива", "n": 1, "dmg": 64, "r": 92, "col": Color("ff8f3a")},
	"push": {"name": "Пинок", "kit": "trick", "desc": "почти не ранит, зато отбрасывает танки: сбросьте врага с горы", "n": 2, "dmg": 14, "r": 95, "col": Color("a8e05f")},
	"magnet": {"name": "Магнит", "kit": "trick", "desc": "стягивает все танки вокруг к месту падения", "n": 1, "dmg": 16, "r": 300, "col": Color("7a8cff")},
	"leech": {"name": "Пиявка", "kit": "trick", "desc": "отнятое у врага здоровье достаётся вам", "n": 1, "dmg": 28, "r": 46, "col": Color("e0508f")},
	"glue": {"name": "Кисель", "kit": "trick", "desc": "враг прилипает: в свой ход не едет и стреляет вполсилы", "n": 1, "dmg": 12, "r": 85, "col": Color("5fd6a0")},
	"bolt": {"name": "Громовержец", "kit": "trick", "desc": "молния бьёт в самую высокую точку рядом: плохо тому, кто стоит на горке", "n": 1, "dmg": 44, "r": 40, "col": Color("fff06a")},
	"rain": {"name": "Ливень", "card": true, "desc": "отмечает место, и туда падают шесть снарядов", "n": 0, "dmg": 20, "r": 32, "col": Color("6ec6ff")},
	"napalm": {"name": "Жидкий огонь", "card": true, "desc": "горящая лужа стекает по склону", "n": 0, "dmg": 38, "r": 26, "col": Color("ff7a2a")},
	"seeker": {"name": "Ищейка", "card": true, "desc": "на спуске доворачивает к ближайшему врагу", "n": 0, "dmg": 36, "r": 44, "col": Color("ff5ad1")},
	"pit": {"name": "Провал", "card": true, "desc": "выбивает огромную яму: ранит падение", "n": 0, "dmg": 16, "r": 108, "col": Color("8f9bff")},
	"fan": {"name": "Веер", "card": true, "desc": "семь осколков широким веером", "n": 0, "dmg": 10, "r": 24, "col": Color("ff6b6b")},
}

## Сколько видов каждого рода выпадает на раунд. Вместе с «Болванкой» — ровно десять клеток, клавиши 1–9 и 0.
const KIT := {"air": 3, "land": 2, "help": 2, "trick": 2}


## Набор снарядов раунда: у всех игроков одинаковый и каждый раунд новый.
static func kit(sd: int) -> Array:
	var rg := RandomNumberGenerator.new()
	rg.seed = sd
	var out: Array = []
	for g in KIT:
		var list: Array = KINDS.keys().filter(func(k): return KINDS[k].get("kit", "") == g)
		for i in KIT[g]:
			out.append(list.pop_at(rg.randi_range(0, list.size() - 1)))
	return out


## Кого и насколько ранит событие сценария.
static func hurt_of(e: Array) -> Dictionary:
	if e[1] == "fall":
		return {e[2]: e[3]}
	return e[5] if e[1] in ["boom", "fire", "hit", "quake", "push", "glue", "flat"] else {}


# ---------- Земля ----------

static func ground(h: PackedInt32Array, x: float) -> float:
	var f := clampf(x / STEP, 0.0, N - 1.001)
	var i := int(f)
	return lerpf(h[i], h[i + 1], f - i)


## Опора танка: он стоит на среднем уровне под гусеницами.
static func rest_y(h: PackedInt32Array, x: float) -> float:
	return (ground(h, x - 14.0) + ground(h, x) * 2.0 + ground(h, x + 14.0)) * 0.25


static func slope(h: PackedInt32Array, x: float) -> float:
	return atan2(ground(h, x + 16.0) - ground(h, x - 16.0), 32.0)


## Воронка. Земля над пустотой осыпается вниз, поэтому хватает одной высоты на столбик.
static func carve(h: PackedInt32Array, c: Vector2i, r: int) -> void:
	for i in range(maxi(0, (c.x - r) / STEP), mini(N - 1, (c.x + r) / STEP + 1) + 1):
		var dx := i * STEP - c.x
		var q := r * r - dx * dx
		if q <= 0:
			continue
		var half := int(sqrt(float(q)))
		var gone := mini(c.y + half, BED) - maxi(c.y - half, h[i])
		if gone > 0:
			h[i] += gone


static func pile(h: PackedInt32Array, c: Vector2i, r: int) -> void:
	for i in range(maxi(0, (c.x - r) / STEP), mini(N - 1, (c.x + r) / STEP + 1) + 1):
		var k := 1.0 - absf(float(i * STEP - c.x)) / r
		if k > 0.0:
			h[i] = maxi(mini(TOP, h[i]), h[i] - int(r * k * k * (3.0 - 2.0 * k)))


## «Утюг»: земля вокруг подтягивается к своему среднему уровню, к краям — всё слабее.
static func flatten(h: PackedInt32Array, c: Vector2i, r: int) -> void:
	var a := maxi(0, (c.x - r) / STEP)
	var b := mini(N - 1, (c.x + r) / STEP)
	if b <= a:
		return
	var sum := 0
	for i in range(a, b + 1):
		sum += h[i]
	var lvl := sum / (b - a + 1)
	for i in range(a, b + 1):
		var k := mini(100, (r - absi(i * STEP - c.x)) * 300 / r)     # две трети — ровно, край — плавно
		h[i] += (lvl - h[i]) * k / 100


## Событие сценария, меняющее землю: расчёт, показ и проверки делают это одинаково.
static func reshape(h: PackedInt32Array, e: Array) -> void:
	match e[1]:
		"boom": carve(h, Vector2i(e[2]), e[4])
		"bore": carve(h, Vector2i(e[2]), e[3])
		"pile": pile(h, Vector2i(e[2]), e[3])
		"flat": flatten(h, Vector2i(e[2]), e[4])


const SHAPES := ["холмы", "гора", "долина", "ступени", "гребни"]


## Холмы раунда: одинаковы у всех при одном seed.
static func generate(sd: int, spots: Array) -> PackedInt32Array:
	var rg := RandomNumberGenerator.new()
	rg.seed = sd
	var shape := rg.randi_range(0, SHAPES.size() - 1)
	var h := PackedInt32Array()
	h.resize(N)
	var waves: Array = []
	for w in [[900.0, 60.0], [430.0, 48.0], [210.0, 20.0], [96.0, 7.0]]:
		waves.append([w[0] * rg.randf_range(0.85, 1.2), w[1] * rg.randf_range(0.6, 1.15), rg.randf() * TAU])
	var mid := rg.randf_range(0.42, 0.58)
	var steps: Array = []
	for i in 6:
		steps.append(rg.randf_range(-95.0, 95.0))
	for i in N:
		var u := float(i) / (N - 1)
		var y := 600.0
		for w in waves:
			y += sin(u * W / w[0] * TAU + w[2]) * w[1]
		match shape:
			1: y -= 210.0 * exp(-pow((u - mid) / 0.13, 2.0)) - 40.0
			2: y += 130.0 * exp(-pow((u - mid) / 0.2, 2.0)) - 60.0
			3:
				var f := u * 5.0
				var k := smoothstep(0.38, 0.62, f - floorf(f))
				y += lerpf(steps[int(f)], steps[mini(5, int(f) + 1)], k)
			4: y -= 95.0 * pow(absf(sin(u * PI * 3.0 + waves[0][2])), 3.0)
		h[i] = int(clampf(y, 330.0, 770.0))
	# ровные площадки под танками
	for x in spots:
		var c := int(x / STEP)
		var lvl: int = h[c]
		for i in range(maxi(0, c - 40), mini(N, c + 41)):
			var k := smoothstep(12.0, 40.0, absf(i - c))
			h[i] = int(lerpf(lvl, h[i], k))
	return h


# ---------- Залп ----------

var h: PackedInt32Array
var tanks: Dictionary = {}         # id → {x, y, vy, from, col} (col — урон его снарядов и т. п.)
var shells: Array = []             # сценарий: {k, o, t, pts}
var events: Array = []             # [такт, вид, данные…] по времени
var _live: Array = []
var _tick := 0
var _wind := 0.0
var _rg := RandomNumberGenerator.new()
var _mult := 1.0
var foe: Callable                  # foe(a, b) → враги ли
var domes: Array = []              # «Зонты»: {x, o, r, left}
var fuse := 1                      # через сколько ходов взорвётся «Будильник»


static func muzzle(x: float, y: float, a: float) -> Vector2:
	return Vector2(x, y - BARREL_UP) + Vector2.from_angle(a) * BARREL_LEN


## shots: [{id, x, y, a, p, k, st}], p_tanks: id → {x, y}. Возвращает {shells, events, len}.
## bombs — «Будильники», которым пора взорваться: [{x, o, dmg, r}]; p_domes — стоящие «Зонты».
func simulate(p_h: PackedInt32Array, p_tanks: Dictionary, shots: Array, wind: float, seed: int, mult: float, p_foe: Callable, bombs: Array = [], p_domes: Array = []) -> Dictionary:
	h = p_h.duplicate()
	domes = p_domes.duplicate(true)
	_seat(p_tanks)
	_wind = wind * WIND
	_mult = mult
	_rg.seed = seed
	foe = p_foe
	for s in shots:
		_launch(s)
	_run()
	for b in bombs:
		_tick += 24
		_boom({"o": b["o"], "k": "clock", "dmg": b["dmg"], "r": b["r"]}, Vector2(b["x"], ground(h, b["x"]) - 6.0))
		_run()
	return {"shells": shells, "events": events, "len": _tick}


func _run() -> void:
	while _tick < MAX_TICKS and (not _live.is_empty() or _falling()):
		_tick += 1
		for s in _live.duplicate():
			if not s["dead"]:
				_step(s)
			if s["dead"]:
				_live.erase(s)
		_fall()


func _seat(p_tanks: Dictionary) -> void:
	tanks = {}
	for id in p_tanks:
		var y: float = p_tanks[id]["y"]
		tanks[id] = {"x": float(p_tanks[id]["x"]), "y": y, "vx": 0.0, "vy": 0.0, "from": y, "fall": float(p_tanks[id].get("fall", 1.0))}


## Взрыв без снаряда (карточка «Последнее слово»).
func blast(p_h: PackedInt32Array, p_tanks: Dictionary, at: Vector2, owner: int, dmg: float, r: float, p_foe: Callable) -> Dictionary:
	var src := {"o": owner, "k": "ball", "dmg": dmg, "r": r}
	h = p_h.duplicate()
	_seat(p_tanks)
	foe = p_foe
	_boom(src, at)
	while _tick < MAX_TICKS and _falling():
		_tick += 1
		_fall()
	return {"shells": [], "events": events, "len": _tick + 20}


func _launch(s: Dictionary) -> void:
	var k: String = s["k"]
	var st: Dictionary = s["st"]
	var info: Dictionary = KINDS[k]
	var fans: Array = [0.0]
	match k:
		"triple": fans = [-0.075, 0.0, 0.075]
		"fan": fans = [-0.27, -0.18, -0.09, 0.0, 0.09, 0.18, 0.27]
	var delay := 0
	for rep in 1 + (int(st.get("cn_twice", 0)) if k == "ball" else 0):
		for f in fans:
			var a: float = s["a"] + f
			var spd: float = float(s["p"]) * SPEED * (1.35 if k == "needle" else 1.0)
			if k == "beam":
				spd = BEAM
			_add({"o": s["id"], "k": k, "p": muzzle(s["x"], s["y"], s["a"]), "v": Vector2.from_angle(a) * spd,
				"dmg": info["dmg"] * float(st.get("cn_dmg", 1.0)) * (0.6 if rep > 0 else 1.0) * float(s.get("mul", 1.0)), "r": info["r"] * float(st.get("cn_rad", 1.0)),
				"g": 0.55 if k == "needle" else 1.0, "w": (0.2 if k == "needle" else 1.0) * float(st.get("cn_wind", 1.0)),
				"age": -delay, "mode": "beam" if k == "beam" else "fly", "left": 3, "x0": cos(a) * spd, "reach": beam_reach(s["p"]), "hits": [], "bore": BORE})
		delay += 16


func _add(s: Dictionary) -> void:
	s["dead"] = false
	s["rec"] = {"k": s.get("look", s["k"]), "o": s["o"], "t": _tick + maxi(0, -int(s["age"])), "pts": PackedVector2Array([s["p"]])}
	s["n"] = 0
	shells.append(s["rec"])
	_live.append(s)


func _end(s: Dictionary) -> void:
	s["dead"] = true
	s["rec"]["pts"].append(s["p"])
	s["rec"]["end"] = _tick


func _step(s: Dictionary) -> void:
	s["age"] += 1
	if s["age"] <= 0:
		return
	var old: Vector2 = s["p"]
	match s["mode"]:
		"fly": _fly(s)
		"beam": _beam(s)
		"dig":
			s["p"] += s["v"] * DT
			s["t"] -= 1
			if s["t"] <= 0 or s["p"].y > BED - 10.0 or _touch(s, s["p"]) != 0:
				_boom(s, s["p"])
				_end(s)
		"roll": _roll(s)
		"bore": _bore(s)
		"crawl": _crawl(s)
	if s["dead"]:
		return
	s["n"] += 1
	if s["n"] % PTS == 0:
		s["rec"]["pts"].append(s["p"])
	if s["p"].x < -300.0 or s["p"].x > W + 300.0:
		_end(s)
		return
	if s["k"] == "chute" and s["mode"] == "fly" and not s.has("open") and s["age"] > 6 and s["v"].y > 0.0:
		_end(s)
		events.append([_tick, "split", s["p"]])
		var o := s.duplicate()
		o.merge({"look": "canopy", "open": true, "age": 14}, true)
		_add(o)
		return
	if s["k"] == "cluster" and s["mode"] == "fly" and s["age"] > 6 and s["v"].y > 0.0 and old.y != s["p"].y:
		_end(s)
		events.append([_tick, "split", s["p"]])
		for i in 5:
			_add({"o": s["o"], "k": "bomblet", "p": s["p"], "v": s["v"] + Vector2((i - 2) * 62.0, -40.0 - 18.0 * (i % 2)),
				"dmg": s["dmg"], "r": s["r"], "g": 1.0, "w": s["w"], "age": 0, "mode": "fly", "left": 0})


func _fly(s: Dictionary) -> void:
	var v: Vector2 = s["v"]
	v.y += G * s["g"] * DT
	v.x += _wind * s["w"] * DT
	if s["k"] == "boomer":
		v.x = _turn_back(v, s["x0"])
	if s.has("open"):
		v = _float(v, _wind * s["w"])
	if s["k"] == "seeker" and v.y > 0.0:
		var t := _near(s["o"], s["p"])
		if t != 0:
			var to: Vector2 = Vector2(tanks[t]["x"], tanks[t]["y"] - BODY_UP) - s["p"]
			v = v.rotated(clampf(v.angle_to(to), -1.5 * DT, 1.5 * DT))
	s["v"] = v
	# по пути не проскакиваем ни танк, ни тонкий гребень
	var move := v * DT
	var n := maxi(1, ceili(move.length() / 5.0))
	for i in n:
		var was: Vector2 = s["p"]
		s["p"] += move / n
		var p: Vector2 = s["p"]
		if _caught(s, was, p):
			return
		var hit := _touch(s, p)
		if hit != 0:
			_land(s, hit)
			return
		if p.x >= 0.0 and p.x <= W and p.y >= ground(h, p.x):
			_land(s, 0)
			return


## «Зонт» ловит вражеский снаряд, который влетает снаружи; кто заехал под купол, стреляет свободно.
func _caught(s: Dictionary, was: Vector2, p: Vector2) -> bool:
	for d in domes:
		if d["left"] <= 0 or not foe.call(d["o"], s["o"]):
			continue
		var c := Vector2(d["x"], ground(h, d["x"]))
		if p.distance_to(c) < d["r"] and was.distance_to(c) >= d["r"]:
			d["left"] -= 1
			_end(s)
			events.append([_tick, "block", p, d["x"]])
			return true
	return false


const BEAM := 1500.0


static func beam_reach(p: float) -> float:
	return 220.0 + p * 11.0


## «Бумеранг» около верхней точки разворачивается.
static func _turn_back(v: Vector2, x0: float) -> float:
	return v.x if v.y < -40.0 else move_toward(v.x, -x0 * 0.9, 620.0 * DT)


const SINK := 105.0                # скорость спуска «Парашюта»


static func _float(v: Vector2, wind: float) -> Vector2:
	return Vector2(move_toward(v.x, wind * 1.5, 700.0 * DT), minf(v.y, SINK))


## «Луч»: прямая сквозь землю, каждый танк на ней ранен один раз.
func _beam(s: Dictionary) -> void:
	var move: Vector2 = s["v"] * DT
	for i in 5:
		s["p"] += move / 5.0
		var id := _touch(s, s["p"])
		if id != 0 and id != s["o"] and not s["hits"].has(id):
			s["hits"].append(id)
			events.append([_tick, "hit", s["p"], s["o"], s["k"], {id: _hurt(s, id)}])
	s["reach"] -= move.length()
	if s["reach"] <= 0.0:
		_end(s)


func _hurt(s: Dictionary, id: int, k := 1.0) -> int:
	return maxi(1, roundi(s["dmg"] * _mult * k * (SELF if id == s["o"] else 1.0)))


## Толкнуть танк: дальше он летит по тем же правилам, что и падает.
func _shove(id: int, vx: float, vy: float) -> Array:
	tanks[id]["vx"] = vx
	tanks[id]["vy"] = vy
	return [vx, vy]


## Танк, которого касается снаряд; свой первые мгновения не считается.
func _touch(s: Dictionary, p: Vector2) -> int:
	for id in tanks:
		if id == s["o"] and s["age"] < 14:
			continue
		if p.distance_squared_to(Vector2(tanks[id]["x"], tanks[id]["y"] - BODY_UP)) < (BODY + 3.0) * (BODY + 3.0):
			return id
	return 0


func _near(owner: int, p: Vector2) -> int:
	var best := 0
	var bd := 1e12
	for id in tanks:
		if not foe.call(owner, id):
			continue
		var d := p.distance_squared_to(Vector2(tanks[id]["x"], tanks[id]["y"]))
		if d < bd:
			bd = d
			best = id
	return best


func _land(s: Dictionary, hit: int) -> void:
	match s["k"]:
		"mole":
			if hit == 0:
				s["mode"] = "dig"
				s["t"] = 26
				s["v"] = s["v"].normalized() * 250.0
				events.append([_tick, "dig", s["p"]])
				return
		"roller":
			if hit == 0:
				s["mode"] = "roll"
				s["t"] = 210
				s["vx"] = clampf(s["v"].x * 0.45, -230.0, 230.0)
				return
		"bouncer":
			if s["left"] > 0:
				s["left"] -= 1
				_boom(s, s["p"])
				var x: float = s["p"].x
				s["v"] = Vector2(s["v"].x * 0.8, -maxf(150.0, absf(s["v"].y) * 0.62))
				s["p"] = Vector2(x, minf(s["p"].y, ground(h, x) if hit == 0 else tanks[hit]["y"] - BODY_UP - BODY) - 5.0)
				return
		"drill":
			if hit == 0 and not s.has("out"):
				s["mode"] = "bore"
				var side := signf(s["v"].x) if absf(s["v"].x) > 1.0 else 1.0
				s["out"] = maxf(DRILL, s["v"].length() * 0.85)
				s["v"] = Vector2(side, clampf(s["v"].y / maxf(1.0, absf(s["v"].x)), -0.12, 0.12)).normalized() * DRILL
				events.append([_tick, "dig", s["p"]])
				return
		"spider":
			if hit == 0:
				var t := _near(s["o"], s["p"])
				s["mode"] = "crawl"
				s["left"] = CRAWL
				s["vx"] = signf(tanks[t]["x"] - s["p"].x) if t != 0 else signf(s["v"].x)
				return
		"far":
			s["dmg"] *= far_part(s["age"])
		"bolt":
			_end(s)
			_strike(s)
			return
		"dome":
			_end(s)
			var x := clampf(s["p"].x, 0.0, W)
			domes = domes.filter(func(d): return absf(d["x"] - x) > 1.0)
			domes.append({"x": x, "o": s["o"], "r": s["r"], "left": 2})
			events.append([_tick, "dome", domes[-1].duplicate()])
			return
		"swap":
			_end(s)
			_swap(s)
			return
		"iron":
			_end(s)
			_iron(s)
			return
		"dirt":
			_end(s)
			var c := Vector2i(s["p"].round())
			pile(h, c, int(s["r"]))
			events.append([_tick, "pile", Vector2(c), int(s["r"])])
			return
		"rain":
			_end(s)
			events.append([_tick, "mark", s["p"]])
			for i in 6:
				_add({"o": s["o"], "k": "drop", "p": Vector2(s["p"].x + (i - 2.5) * 38.0 + _rg.randf_range(-10, 10), -60.0),
					"v": Vector2(0, 420.0), "dmg": s["dmg"], "r": s["r"], "g": 0.5, "w": 0.0, "age": -24 - 9 * ((i * 5) % 6), "mode": "fly", "left": 0})
			return
		"napalm":
			_end(s)
			_burn(s)
			return
		"clock":
			_end(s)
			events.append([_tick, "plant", {"x": clampf(s["p"].x, 0.0, W), "o": s["o"], "dmg": s["dmg"], "r": s["r"], "left": fuse}])
			return
		"jump":
			_end(s)
			if tanks.has(s["o"]):
				var x := clampf(s["p"].x, MIN_X, W - MIN_X)
				for id in tanks:
					if id != s["o"] and absf(tanks[id]["x"] - x) < 52.0:      # не на голову другому
						x = tanks[id]["x"] + (52.0 if tanks[id]["x"] < W / 2.0 else -52.0)
				var t: Dictionary = tanks[s["o"]]
				t.merge({"x": x, "y": rest_y(h, x), "from": rest_y(h, x), "vx": 0.0, "vy": 0.0}, true)
				events.append([_tick, "jump", s["o"], x])
			return
		"push", "magnet", "glue", "quake":
			_end(s)
			_wave(s)
			return
	_boom(s, s["p"])
	_end(s)


## Снаряды, которые не роют землю, а действуют на танки вокруг.
func _wave(s: Dictionary) -> void:
	var k: String = s["k"]
	var at: Vector2 = s["p"]
	var r: float = s["r"]
	var dmg := {}
	var moved := {}
	for id in tanks:
		var t: Dictionary = tanks[id]
		var dx: float = t["x"] - at.x
		var d := maxf(0.0, at.distance_to(Vector2(t["x"], t["y"] - BODY_UP)) - BODY)
		match k:
			"quake":
				if absf(dx) < r:
					dmg[id] = _hurt(s, id, 1.0 - 0.6 * absf(dx) / r)
			"push":
				if d < r:
					dmg[id] = _hurt(s, id)
					var side := signf(dx) if absf(dx) > 4.0 else signf(s["v"].x)
					moved[id] = _shove(id, side * 270.0 * (1.0 - 0.4 * d / r), -260.0)
			"magnet":
				if d < r:
					if id != s["o"]:
						dmg[id] = _hurt(s, id)
					moved[id] = _shove(id, clampf(-dx * 1.15, -330.0, 330.0), -230.0)
			"glue":
				if d < r:
					dmg[id] = _hurt(s, id)
	events.append([_tick, "quake" if k == "quake" else ("glue" if k == "glue" else "push"), at, s["o"], r, dmg, k, moved])


const DRILL := 330.0               # скорость «Бура» в земле
const BORE := 340.0                # сколько он может прорыть
const BORE_R := 22
const CRAWL := 300.0               # сколько пробегает «Паучок»


## «Дальнобой»: какая часть урона набралась за время полёта.
static func far_part(age: int) -> float:
	var t := age * DT
	return clampf((8.0 + 5.0 * t * t) / 62.0, 0.0, 1.0)


## «Бур» роет ровно вперёд; на выходе из холма летит дальше.
func _bore(s: Dictionary) -> void:
	var move: Vector2 = s["v"] * DT
	s["p"] += move
	s["bore"] -= move.length()
	var p: Vector2 = s["p"]
	if s["bore"] <= 0.0 or p.x < 6.0 or p.x > W - 6.0 or _touch(s, p) != 0:
		_boom(s, p)
		_end(s)
	elif p.y < ground(h, p.x):
		s["mode"] = "fly"
		s["v"] = s["v"].normalized() * s["out"]
	elif s["age"] % 2 == 0:
		var c := Vector2i(p.round())
		carve(h, c, BORE_R)
		events.append([_tick, "bore", c, BORE_R])


## «Паучок» бежит по земле в выбранную сторону с одной скоростью и вверх, и вниз.
func _crawl(s: Dictionary) -> void:
	var x: float = s["p"].x
	var up := (ground(h, x + 5.0) - ground(h, x - 5.0)) / 10.0
	var step: float = 210.0 * DT
	x += s["vx"] * step / sqrt(1.0 + up * up)
	s["left"] -= step
	s["p"] = Vector2(x, ground(h, x) - 6.0)
	if s["left"] <= 0.0 or x < 6.0 or x > W - 6.0 or _touch(s, s["p"]) != 0:
		_boom(s, s["p"])
		_end(s)


const REACH_UP := 130.0            # как далеко молния ищет высокую точку


## «Громовержец»: молния бьёт в самое высокое место рядом — в вершину холма или в башню танка.
func _strike(s: Dictionary) -> void:
	var x0: float = s["p"].x
	var top := Vector2(x0, 1e6)
	for i in range(maxi(0, int((x0 - REACH_UP) / STEP)), mini(N - 1, int((x0 + REACH_UP) / STEP)) + 1):
		if h[i] < top.y:
			top = Vector2(i * STEP, h[i])
	for id in tanks:
		var y: float = tanks[id]["y"] - BODY_UP - BODY
		if absf(tanks[id]["x"] - x0) <= REACH_UP and y < top.y:
			top = Vector2(tanks[id]["x"], y)
	events.append([_tick, "bolt", top])
	_boom(s, top)


## «Рокировка»: стрелок и ближайший к месту падения враг меняются местами.
func _swap(s: Dictionary) -> void:
	var id := _near(s["o"], s["p"])
	if id == 0 or not tanks.has(s["o"]) or s["p"].distance_to(Vector2(tanks[id]["x"], tanks[id]["y"] - BODY_UP)) > s["r"]:
		events.append([_tick, "split", s["p"]])
		return
	var xs := {s["o"]: tanks[id]["x"], id: tanks[s["o"]]["x"]}
	for q in xs:
		var y := rest_y(h, xs[q])
		tanks[q].merge({"x": xs[q], "y": y, "from": y, "vx": 0.0, "vy": 0.0}, true)
		events.append([_tick, "jump", q, xs[q]])


func _iron(s: Dictionary) -> void:
	var c := Vector2i(s["p"].round())
	var dmg := {}
	for id in tanks:
		if absf(tanks[id]["x"] - c.x) < s["r"] * 0.75:
			dmg[id] = _hurt(s, id)
	flatten(h, c, int(s["r"]))
	events.append([_tick, "flat", Vector2(c), s["o"], int(s["r"]), dmg, "iron"])


func _roll(s: Dictionary) -> void:
	s["t"] -= 1
	var x: float = s["p"].x
	var sl := ground(h, x + 5.0) - ground(h, x - 5.0)   # > 0 — справа ниже
	s["vx"] = clampf((s["vx"] + sl * 0.1 * 420.0 * DT * 1.6) * 0.994, -330.0, 330.0)
	x += s["vx"] * DT
	s["p"] = Vector2(x, ground(h, x) - 6.0)
	if s["t"] <= 0 or x < 6.0 or x > W - 6.0 or (absf(s["vx"]) < 9.0 and absf(sl) < 2.5) or _touch(s, s["p"]) != 0:
		_boom(s, s["p"])
		_end(s)


## Огонь растекается вниз по склону в обе стороны и жжёт тех, кто стоит в луже.
func _burn(s: Dictionary) -> void:
	var pts := PackedVector2Array([Vector2(s["p"].x, ground(h, s["p"].x))])
	for dir in [-1.0, 1.0]:
		var x: float = s["p"].x
		var fuel := 9.0
		while fuel > 0.0:
			var y := ground(h, x)
			x += dir * 14.0
			if x < 0.0 or x > W:
				break
			var up := y - ground(h, x)
			fuel -= 1.0 if up <= 0.0 else 1.0 + up * 0.5   # в гору почти не течёт
			if up < -4.0:
				fuel += 0.45
			if fuel > 0.0:
				pts.append(Vector2(x, ground(h, x)))
			if pts.size() > 40:
				break
	var dmg := {}
	for id in tanks:
		var near := 1e9
		for p in pts:
			near = minf(near, p.distance_to(Vector2(tanks[id]["x"], tanks[id]["y"])))
		if near < s["r"] + 6.0:
			dmg[id] = _hurt(s, id)
	events.append([_tick, "fire", s["p"], s["o"], pts, dmg])


func _boom(s: Dictionary, at: Vector2) -> void:
	var c := Vector2i(at.round())
	var r := int(s["r"])
	if s["k"] == "bouncer" and s["left"] > 0:
		r = int(r * 0.85)
	carve(h, c, r)
	var dmg := {}
	for id in tanks:
		var d := at.distance_to(Vector2(tanks[id]["x"], tanks[id]["y"] - BODY_UP)) - BODY - 2.0
		if d < r:
			var k := 1.0 - 0.65 * clampf(d / r, 0.0, 1.0)
			dmg[id] = _hurt(s, id, k)
	events.append([_tick, "boom", Vector2(c), s["o"], r, dmg, s["k"]])


func _falling() -> bool:
	for id in tanks:
		if tanks[id]["vy"] < 0.0 or tanks[id]["y"] < rest_y(h, tanks[id]["x"]) - 0.5:
			return true
	return false


func _fall() -> void:
	for id in tanks:
		var hurt := fall_step(h, tanks[id])
		if hurt > 0.0:
			events.append([_tick, "fall", id, maxi(1, roundi(hurt * tanks[id]["fall"]))] if tanks[id]["fall"] > 0.0 else [_tick, "thud", id])


## Один такт падения или полёта от толчка (общий для расчёта и показа). Возвращает урон от удара о землю.
static func fall_step(hh: PackedInt32Array, t: Dictionary) -> float:
	var g := rest_y(hh, t["x"])
	if t["y"] >= g and t["vy"] >= 0.0:
		t["y"] = g
		t["from"] = g
		t["vx"] = 0.0
		t["vy"] = 0.0
		return 0.0
	t["vy"] = minf(t["vy"] + G * 1.4 * DT, 520.0)
	t["y"] += t["vy"] * DT
	if t["vx"] != 0.0:
		t["x"] = clampf(t["x"] + t["vx"] * DT, MIN_X, W - MIN_X)
		g = rest_y(hh, t["x"])
	t["from"] = minf(t["from"], t["y"])
	if t["y"] < g:
		return 0.0
	t["y"] = g
	if t["vy"] < 0.0:
		return 0.0                 # толкнули в склон: скользит вверх по нему
	var drop: float = g - t["from"]
	t["from"] = g
	t["vx"] = 0.0
	t["vy"] = 0.0
	return minf(maxf(0.0, drop - FALL_FREE) * FALL_DMG, FALL_MAX)


# ---------- Прицел ----------

## Куда прилетит снаряд: только полёт, без последствий. limit — сколько тактов считать.
## out, если передан, получает точки пути (для пунктира прицела).
static func trace(hh: PackedInt32Array, from: Vector2, a: float, p: float, k: String, wind: float, wk: float, limit := 900, out: Array = []) -> Vector2:
	if k == "beam":
		var end := from + Vector2.from_angle(a) * beam_reach(p)
		for i in mini(limit / 2, 40):
			out.append(from.lerp(end, (i + 1) / 40.0))
		return end
	var needle := k == "needle"
	var v := Vector2.from_angle(a) * p * SPEED * (1.35 if needle else 1.0)
	var g := G * (0.55 if needle else 1.0) * DT
	var w := wind * WIND * (0.2 if needle else 1.0) * wk * DT
	var pos := from
	var x0 := v.x
	for i in limit:
		v.y += g
		v.x += w
		if k == "chute" and v.y > 0.0:
			v = _float(v, w / DT)
		if k == "boomer":
			v.x = _turn_back(v, x0)
		pos += v * DT
		if out.size() < 200 and i % 4 == 3:
			out.append(pos)
		if pos.x < -200.0 or pos.x > W + 200.0:
			return pos
		if pos.y > TOP - 20 and pos.x >= 0.0 and pos.x <= W and pos.y >= ground(hh, pos.x):
			return pos
	return pos
