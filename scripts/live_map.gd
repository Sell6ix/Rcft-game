extends Node2D
## Живые карты дуэлей: порталы, движущиеся стены и конвейеры.
##
## Всё состояние — функция от часов карты `clock`: стены каждый кадр ставятся в точку, которую они
## занимают в этот момент, поэтому одинаковые часы дают одинаковую карту. Часы ведёт хост, клиенты
## подстраиваются под него с поправкой на задержку. Снаряды считают порталы и отскоки сами у каждого
## игрока, танк проводит через портал и сдвигает со стены его владелец (как и любое движение танка).
##
## Карты симметричны, чтобы стороны были равны: "rot" — поворот на 180°, "mirror" — отражение по x.

const TILE := 40.0                # шаг рисунка ленты
const BELT_SPEED := 110.0
const GATE_R := 28.0              # радиус рисунка портала
const GATE_TANK := 20.0           # центр танка ближе — портал срабатывает
const GATE_SHOT := 20.0           # меньше радиуса танка + снаряда: стоя в портале, от выстрела не спрятаться
const GATE_LEAVE := 50.0          # отъехал дальше — портал снова пустит
const MAX_WARPS := 6              # снаряд не летает между порталами вечно
const GATE_COLORS := [Color("b46aff"), Color("3df0a0"), Color("ff5a5a"), Color("f2f2f2")]   # не цвета игроков

## movers: {r — стена в начале пути, to — сдвиг в конце пути, t — период туда-обратно, ph — сдвиг фазы (доля периода)}
## gates: пары точек; belts: [прямоугольник, направление]
const MAPS := [
	{"name": "Порталы", "sym": "rot",
	 "walls": [Rect2(620, 100, 40, 520), Rect2(280, 310, 30, 100), Rect2(970, 310, 30, 100)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)],
	 "gates": [[Vector2(450, 200), Vector2(830, 520)], [Vector2(450, 520), Vector2(830, 200)]]},
	{"name": "Поршни", "sym": "rot",
	 "walls": [Rect2(600, 310, 80, 100), Rect2(610, 90, 60, 60), Rect2(610, 570, 60, 60)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)],
	 "movers": [{"r": Rect2(410, 70, 40, 190), "to": Vector2(0, 390), "t": 12.0, "ph": 0.0},
		{"r": Rect2(830, 70, 40, 190), "to": Vector2(0, 390), "t": 12.0, "ph": 0.5}]},
	{"name": "Конвейеры", "sym": "rot",
	 "walls": [Rect2(420, 340, 440, 40), Rect2(300, 250, 40, 60), Rect2(940, 410, 40, 60)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)],
	 "belts": [[Rect2(240, 120, 800, 80), Vector2.RIGHT], [Rect2(240, 520, 800, 80), Vector2.LEFT]]},
	{"name": "Шлюз", "sym": "mirror",
	 "walls": [Rect2(420, 300, 40, 120), Rect2(820, 300, 40, 120)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)],
	 "movers": [{"r": Rect2(620, 70, 40, 220), "to": Vector2(0, 360), "t": 11.0, "ph": 0.0}],
	 "gates": [[Vector2(320, 140), Vector2(960, 140)], [Vector2(320, 580), Vector2(960, 580)]]},
	{"name": "Цех", "sym": "rot",
	 "walls": [Rect2(590, 330, 100, 60)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)],
	 "movers": [{"r": Rect2(440, 210, 160, 40), "to": Vector2(240, 0), "t": 9.0, "ph": 0.0},
		{"r": Rect2(440, 470, 160, 40), "to": Vector2(240, 0), "t": 9.0, "ph": 0.5}],
	 "belts": [[Rect2(270, 120, 80, 480), Vector2.DOWN], [Rect2(930, 120, 80, 480), Vector2.UP]]},
	{"name": "Карусель", "sym": "rot",
	 "walls": [Rect2(620, 260, 40, 200)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)],
	 "belts": [[Rect2(360, 120, 480, 80), Vector2.RIGHT], [Rect2(840, 120, 80, 400), Vector2.DOWN],
		[Rect2(440, 520, 480, 80), Vector2.LEFT], [Rect2(360, 200, 80, 400), Vector2.UP]],
	 "gates": [[Vector2(540, 360), Vector2(1040, 190)], [Vector2(740, 360), Vector2(240, 530)]]},
	{"name": "Завод", "sym": "mirror",
	 "walls": [Rect2(440, 210, 40, 80), Rect2(800, 210, 40, 80), Rect2(440, 430, 40, 80), Rect2(800, 430, 40, 80)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)],
	 "movers": [{"r": Rect2(620, 170, 40, 160), "to": Vector2(0, 220), "t": 8.0, "ph": 0.25}],
	 "belts": [[Rect2(240, 80, 400, 80), Vector2.RIGHT], [Rect2(640, 80, 400, 80), Vector2.LEFT],
		[Rect2(240, 560, 400, 80), Vector2.LEFT], [Rect2(640, 560, 400, 80), Vector2.RIGHT]],
	 "gates": [[Vector2(330, 360), Vector2(950, 360)]]},
]

var game: Node
var on := false
var cur: Dictionary = {}
var clock := 0.0
var movers: Array = []        # [{body, r, to, t, ph, size, pos, vel}]
var gates: Array = []         # точки; пара — соседние номера (0–1, 2–3)
var belts: Array = []
var mover_layer: Node2D       # стены рисуются отдельно: в повторе гибели их показывают в прошлом времени
var _sync_t := 0.0


func _ready() -> void:
	process_physics_priority = -10   # стены сдвигаются раньше танков и снарядов


func clear() -> void:
	on = false
	cur = {}
	gates = []
	belts = []
	for m in movers:
		if is_instance_valid(m["body"]):
			m["body"].free()
	movers = []
	queue_redraw()
	if mover_layer:
		mover_layer.queue_redraw()


## Ставит карту. Вызывается у всех после set_world (оно убирает прошлую живую карту).
func build(idx: int) -> void:
	_build(MAPS[idx])


## Механизмы своей карты (из редактора, от хоста или с рынка). Нет ни одного — карта обычная.
func build_custom(cmap: Dictionary) -> void:
	var parts := clean(cmap)
	var def := {"sym": "", "gates": [], "belts": [], "movers": []}
	for g in parts["gates"]:
		def["gates"].append([Vector2(g[0], g[1]), Vector2(g[2], g[3])])
	for b in parts["belts"]:
		def["belts"].append([Rect2(b[0], b[1], b[2], b[3]), DIRS[int(b[4])]])
	for m in parts["movers"]:
		var to := Vector2(m[4], m[5])
		def["movers"].append({"r": Rect2(m[0], m[1], m[2], m[3]), "to": to, "t": maxf(2.0, PI * to.length() / CUSTOM_SPEED), "ph": 0.0})
	if parts.values().any(func(a): return not a.is_empty()):
		_build(def)


func _build(def: Dictionary) -> void:
	clear()
	cur = def
	on = true
	clock = 0.0 if multiplayer.is_server() else Net.latency_from(1)
	_sync_t = 0.0
	belts = cur.get("belts", [])
	for pair in cur.get("gates", []):
		gates.append_array(pair)
	for d in cur.get("movers", []):
		var r: Rect2 = d["r"]
		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("mover", movers.size())
		var cs := CollisionShape2D.new()
		var sh := RectangleShape2D.new()
		sh.size = r.size
		cs.shape = sh
		body.add_child(cs)
		var m := {"body": body, "r": r, "to": d["to"], "t": d["t"], "ph": d["ph"], "size": r.size, "pos": Vector2.ZERO, "vel": Vector2.ZERO}
		movers.append(m)
		m["pos"] = mover_pos(m, clock)
		body.position = m["pos"]
		add_child(body)
	queue_redraw()


## Центр стены в момент t: плавно туда и обратно.
func mover_pos(m: Dictionary, t: float) -> Vector2:
	var k := 0.5 - 0.5 * cos(TAU * (t / float(m["t"]) + float(m["ph"])))
	return (m["r"] as Rect2).get_center() + (m["to"] as Vector2) * k


## Области, где нельзя ставить ящики и точки появления.
func reserved() -> Array:
	var out: Array = []
	for m in movers:
		var r: Rect2 = m["r"]
		out.append(r.merge(Rect2(r.position + m["to"], r.size)))
	for b in belts:
		out.append(b[0])
	for g in gates:
		out.append(Rect2(g - Vector2.ONE * 45.0, Vector2.ONE * 90.0))
	return out


## Ящики и бочки симметричными парами: сторонам достаётся поровну укрытий.
func spawn_props(seed: int, walls: Array, avoid: Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var placed: Array = []
	var id := 0
	var no := reserved()
	for i in 6:
		var kind := "box" if i < 4 else "barrel"
		for attempt in 40:
			var p := Vector2(r.randf_range(180, 600), r.randf_range(60, 660))
			var q := twin(p)
			var ok := p.distance_to(q) > 100.0
			for w in walls:
				ok = ok and not w.grow(34).has_point(p)
			for w in no:
				ok = ok and not w.grow(70).has_point(p)   # между ящиком и стеной в крайней точке проедет танк
			for a in avoid:
				ok = ok and p.distance_to(a) >= 130.0 and q.distance_to(a) >= 130.0
			for a in placed:
				ok = ok and p.distance_to(a) >= 46.0
			if ok:
				var rot := r.randf() * TAU if kind == "box" else 0.0
				for s in [[p, rot], [q, rot + PI if cur["sym"] == "rot" else -rot]]:
					id += 1
					var pr: StaticBody2D = game.PropScript.new()
					pr.setup(game, id, kind, s[0], s[1])
					game.prop_layer.add_child(pr)
					game.props[id] = pr
					placed.append(s[0])
				break


## Точка, соответствующая p для соперника.
func twin(p: Vector2) -> Vector2:
	var s: Vector2 = game.DUEL_RECT.size
	return Vector2(s.x - p.x, s.y - p.y if cur["sym"] == "rot" else p.y)


## Точка, где свободно и дальше всего от занятых (на своих картах обычных мест может не хватить на всех).
func roomy_spot(taken: Array, walls: Array) -> Vector2:
	var best := Vector2(640, 360)
	var bd := -1.0
	var blocks := walls.duplicate()
	for m in movers:
		blocks.append((m["r"] as Rect2).merge(Rect2((m["r"] as Rect2).position + m["to"], m["size"])))
	for g in gates:
		blocks.append(Rect2(g - Vector2.ONE * 45.0, Vector2.ONE * 90.0))
	for x in range(80, 1240, 40):
		for y in range(80, 680, 40):
			var p := Vector2(x, y)   # на ленте стоять можно, в стене и портале — нет
			if blocks.any(func(r): return (r as Rect2).grow(25).has_point(p)):
				continue
			var d := INF
			for q in taken:
				d = minf(d, p.distance_to(q))
			if d > bd:
				bd = d
				best = p
	return best


# ---------- Механизмы своих карт ----------
## Формат в файле карты:
##   gates:  [x1, y1, x2, y2] — пара порталов;
##   belts:  [x, y, ширина, высота, направление 0–3 (вправо, вниз, влево, вверх)];
##   movers: [x, y, ширина, высота, сдвиг x, сдвиг y] — стена в начале пути и докуда она едет.
## Лимиты и границы повторены в .github/scripts/add_map.py.

const DIRS := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
const LIMITS := {"gates": 4, "belts": 12, "movers": 6}
const SIZES := {"gates": 4, "belts": 5, "movers": 6}
const CUSTOM_SPEED := 100.0       # наибольшая скорость стены, пикс/с
const BELT_WIDE := 80.0
const MOVER_MIN := 40.0
const FIELD := Rect2(20, 20, 1240, 680)   # внутри рамки


static func sweep_of(m: Array) -> Rect2:
	var r := Rect2(m[0], m[1], m[2], m[3])
	return r.merge(Rect2(r.position + Vector2(m[4], m[5]), r.size))


## В «2 на 2» напарники встают на 45 выше и ниже точки старта.
static func _starts(map: Dictionary) -> Array:
	var out: Array = []
	for s in map.get("spawns", []):
		for dy in [-45.0, 0.0, 45.0]:
			out.append(Vector2(s[0], clampf(s[1] + dy, 60, 660)))
	return out


static func _gate_points(map: Dictionary) -> Array:
	var out: Array = []
	for g in map.get("gates", []):
		out.append_array([Vector2(g[0], g[1]), Vector2(g[2], g[3])])
	return out


static func _wall_rects(map: Dictionary) -> Array:
	return map.get("walls", []).map(func(w): return Rect2(w[0], w[1], w[2], w[3]))


static func gate_problem(map: Dictionary, p: Vector2) -> String:
	if map.get("gates", []).size() >= LIMITS["gates"]:
		return "Больше таких механизмов на карту не поставить."
	if not FIELD.grow(-30).has_point(p):
		return "Портал слишком близко к краю карты."
	if _gate_points(map).any(func(g): return p.distance_to(g) < 100.0):
		return "Порталы слишком близко друг к другу."
	if _wall_rects(map).any(func(w): return w.grow(22).has_point(p)):
		return "Портал упирается в стену."
	if map.get("movers", []).any(func(m): return sweep_of(m).grow(22).has_point(p)):
		return "Портал стоит на пути движущейся стены."
	if _starts(map).any(func(s): return p.distance_to(s) < 45.0):
		return "Портал слишком близко к точке старта."
	return ""


## Что не так с механизмом key/it на карте map (пустая строка — всё хорошо).
## Сравнивает и с остальными механизмами, поэтому сам it на карте быть не должен.
static func problem(map: Dictionary, key: String, it: Array) -> String:
	if map.get(key, []).size() >= LIMITS[key]:
		return "Больше таких механизмов на карту не поставить."
	match key:
		"gates":
			var a := Vector2(it[0], it[1])
			var b := Vector2(it[2], it[3])
			if a.distance_to(b) < 100.0:
				return "Порталы слишком близко друг к другу."
			var err := gate_problem(map, a)
			return err if err != "" else gate_problem(map, b)
		"belts":
			var r := Rect2(it[0], it[1], it[2], it[3])
			if int(it[4]) < 0 or int(it[4]) > 3 or minf(r.size.x, r.size.y) < 40.0 or not FIELD.encloses(r):
				return "Лента не помещается на карте."
			if map.get("belts", []).any(func(o): return r.intersects(Rect2(o[0], o[1], o[2], o[3]))):
				return "Ленты не должны накладываться друг на друга."
		"movers":
			var r := Rect2(it[0], it[1], it[2], it[3])
			var to := Vector2(it[4], it[5])
			if minf(r.size.x, r.size.y) < MOVER_MIN:
				return "Движущаяся стена слишком тонкая: нужно хотя бы 2 клетки."
			if (to.x != 0.0 and to.y != 0.0) or to.length() < 40.0:
				return "Путь стены слишком короткий."
			var sw := sweep_of(it)
			if not FIELD.encloses(sw):
				return "Стена выезжает за карту."
			if _wall_rects(map).any(func(w): return w.intersects(sw)):
				return "На пути движущейся стены стоит обычная стена."
			if map.get("movers", []).any(func(m): return sweep_of(m).intersects(sw)):
				return "Пути движущихся стен пересекаются."
			for p in map.get("boxes", []) + map.get("barrels", []):
				if sw.grow(18).has_point(Vector2(p[0], p[1])):
					return "На пути движущейся стены стоит ящик или бочка."
			if _gate_points(map).any(func(g): return sw.grow(22).has_point(g)):
				return "Портал стоит на пути движущейся стены."
			if _starts(map).any(func(s): return sw.grow(22).has_point(s)):
				return "Стена проезжает по точке старта."
	return ""


## Только исправные механизмы карты: битые и лишние отбрасываются.
static func clean(d: Dictionary) -> Dictionary:
	var ok := {"gates": [], "belts": [], "movers": []}
	var so_far := {"gates": [], "belts": [], "movers": []}
	for key in ["walls", "boxes", "barrels", "spawns"]:
		so_far[key] = d.get(key, [])
	for key in ok:
		var list: Variant = d.get(key, [])
		if not list is Array:
			continue
		for it in list:
			if not it is Array or it.size() != SIZES[key] or it.any(func(x): return not (x is float or x is int) or not is_finite(x)):
				continue
			var item: Array = it.map(func(x): return float(x))
			if problem(so_far, key, item) == "":
				ok[key].append(item)
				so_far[key].append(item)
	return ok


## Первая неисправность среди механизмов карты (для редактора: стену или ящик могли поставить позже).
static func first_problem(map: Dictionary) -> String:
	for key in LIMITS:
		for i in map.get(key, []).size():
			var rest: Dictionary = map.duplicate()
			rest[key] = map[key].duplicate()
			var it: Array = rest[key].pop_at(i)
			var err := problem(rest, key, it)
			if err != "":
				return err
	return ""


## Схема механизмов для редактора и миниатюры рынка: k — масштаб.
static func sketch(ci: CanvasItem, map: Dictionary, k: float) -> void:
	var ink := Color("15111c")
	for b in map.get("belts", []):
		var r := Rect2(b[0] * k, b[1] * k, b[2] * k, b[3] * k)
		var dir: Vector2 = DIRS[int(b[4])]
		ci.draw_rect(r, Color("3a3d48"))
		ci.draw_rect(r, Color("969cac"), false, maxf(1.0, 3.0 * k))
		var long := absf(r.size.dot(dir))
		var x := 20.0 * k
		while x < long:
			var c := r.get_center() + dir * (x - long / 2.0)
			var n := dir.orthogonal() * 14.0 * k
			ci.draw_polyline(PackedVector2Array([c + n - dir * 7.0 * k, c + dir * 7.0 * k, c - n - dir * 7.0 * k]), Color("f0ba30"), maxf(1.0, 5.0 * k))
			x += TILE * k
	for m in map.get("movers", []):
		var r := Rect2(m[0] * k, m[1] * k, m[2] * k, m[3] * k)
		var to := Vector2(m[4], m[5]) * k
		ci.draw_line(r.get_center(), r.get_center() + to, Color("9aa0b0"), maxf(1.0, 6.0 * k))
		ci.draw_rect(Rect2(r.position + to, r.size), Color(0.95, 0.75, 0.2, 0.3))
		ci.draw_rect(Rect2(r.position + to, r.size), Color("f2ba28"), false, maxf(1.0, 2.0 * k))
		ci.draw_rect(r, Color("f2ba28"))
		ci.draw_rect(r.grow(-7.0 * k), Color("5c6276"))
	var pairs: Array = map.get("gates", [])
	for i in pairs.size():
		for p in [Vector2(pairs[i][0], pairs[i][1]) * k, Vector2(pairs[i][2], pairs[i][3]) * k]:
			sketch_gate(ci, p, i, k)


static func sketch_gate(ci: CanvasItem, p: Vector2, pair: int, k: float) -> void:
	var col: Color = GATE_COLORS[pair % GATE_COLORS.size()]
	ci.draw_circle(p, GATE_R * k, Color("15111c"))
	ci.draw_circle(p, (GATE_R - 3.0) * k, col)
	if k >= 0.5:
		ci.draw_circle(p, (GATE_R - 9.0) * k, col.darkened(0.6))
		ci.draw_string(ThemeDB.fallback_font, p + Vector2(-20, 7), str(pair + 1), HORIZONTAL_ALIGNMENT_CENTER, 40, 20, Color.WHITE)


# ---------- Ход времени ----------

func _physics_process(delta: float) -> void:
	if not on:
		return
	clock += delta
	if multiplayer.is_server():
		_sync_t -= delta
		if _sync_t <= 0.0 and not movers.is_empty():
			_sync_t = 0.25
			rpc_clock.rpc(game.round_num, clock)
	for m in movers:
		var p := mover_pos(m, clock)
		m["vel"] = (p - m["pos"]) / delta
		m["pos"] = p
		m["body"].position = p
	if multiplayer.is_server():
		_smash_props()
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		t.carry = Vector2.ZERO
		if t.dead or t.is_local():
			for m in movers:
				_push_tank(t, m)
		if not t.dead and t.is_local():
			_gate_tank(t)


@rpc("authority", "call_remote", "unreliable")
func rpc_clock(rnum: int, t: float) -> void:
	if not on or rnum != game.round_num:
		return   # пакет из прошлого раунда
	var err := t + Net.latency_from(1) - clock
	clock += err if absf(err) > 0.4 else err * 0.25


# ---------- Движущиеся стены ----------

static func _rect_of(m: Dictionary) -> Rect2:
	return Rect2(m["pos"] - m["size"] / 2.0, m["size"])


## Стена, на поверхности (или внутри) которой точка, или -1.
func mover_at(p: Vector2, grow := 0.0) -> int:
	for i in movers.size():
		if _rect_of(movers[i]).grow(grow).has_point(p):
			return i
	return -1


## Стена наехала на снаряд: выносим его на поверхность, дальше сработает обычный рикошет.
func push_shot(p: Vector2) -> Vector2:
	var i := mover_at(p)
	if i < 0:
		return p
	var r := _rect_of(movers[i])
	var d := [p.x - r.position.x, r.end.x - p.x, p.y - r.position.y, r.end.y - p.y]
	match d.find(d.min()):
		0: return Vector2(r.position.x - 0.5, p.y)
		1: return Vector2(r.end.x + 0.5, p.y)
		2: return Vector2(p.x, r.position.y - 0.5)
	return Vector2(p.x, r.end.y + 0.5)


## Стена толкает танк перед собой. Если толкать некуда (сзади стена, ящик или другой танк),
## танк оказывается на ближайшем свободном месте: застрять или вылететь за карту нельзя.
func _push_tank(t: Node2D, m: Dictionary) -> void:
	var r := _rect_of(m)
	var near := t.position.clamp(r.position, r.end)
	var away: Vector2 = t.position - near
	var depth: float = t.radius - away.length()
	if depth <= 0.0:
		return
	if away.length() > 0.01:
		var step := away.normalized() * (depth + 0.1)
		if _fits(t.position + step, t.radius, [t.get_rid(), m["body"].get_rid()]):
			t.position += step
			t.carry += step / get_physics_process_delta_time()
			return
	var p := free_near(t.position, t)
	if p == Vector2.INF:
		return
	if t.position.distance_to(p) > 14.0:
		t.snap_to(p)
	else:
		t.position = p


func _fits(p: Vector2, r: float, skip: Array[RID]) -> bool:
	if not game.world_rect.grow(-game.WALL - r + 0.5).has_point(p):
		return false
	var sh := CircleShape2D.new()
	sh.radius = r - 0.5   # вплотную к препятствию стоять можно
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = sh
	q.transform = Transform2D(0.0, p)
	q.collision_mask = 1 | 2
	q.exclude = skip
	return get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


## Ближайшее к p место, где танк помещается, или INF.
func free_near(p: Vector2, t: Node2D, reach := 200.0) -> Vector2:
	var d := 0.0
	while d <= reach:
		for i in (1 if d == 0.0 else 16):
			var c := p + Vector2.RIGHT.rotated(TAU * i / 16.0) * d
			if _fits(c, t.radius + 1.0, [t.get_rid()]):
				return c
		d += 6.0
	return Vector2.INF


## Поставленная на пути «Стена» не держит механизм: он её ломает.
func _smash_props() -> void:
	if game.temp_walls.is_empty() or movers.is_empty():
		return
	for m in movers:
		var sh := RectangleShape2D.new()
		sh.size = m["size"]
		var q := PhysicsShapeQueryParameters2D.new()
		q.shape = sh
		q.transform = Transform2D(0.0, m["pos"])
		q.collision_mask = 1
		q.exclude = [m["body"].get_rid()]
		for hit in get_world_2d().direct_space_state.intersect_shape(q, 8):
			var c: Object = hit["collider"]
			if c.get("kind") == "wall":
				game.host_damage_prop(c.prop_id, 9999.0, 0)


# ---------- Порталы ----------

func _gate_tank(t: Node2D) -> void:
	if gates.is_empty() or not game.can_act():
		t.gate_from = t.position
		return
	var from: Vector2 = t.gate_from
	t.gate_from = t.position
	if from.distance_to(t.position) > 60.0:
		# прыжок («Телепорт»): танк встал там, куда целился, даже если это портал
		t.gate_lock = true
	if t.gate_lock:
		t.gate_lock = gates.any(func(g): return t.position.distance_to(g) < GATE_LEAVE)
		return
	for i in gates.size():
		# по отрезку пути: на рывке танк не проскочит портал между кадрами
		if Geometry2D.get_closest_point_to_segment(gates[i], from, t.position).distance_to(gates[i]) < GATE_TANK:
			var p := free_near(gates[i ^ 1], t, 90.0)
			if p != Vector2.INF:   # выход завален — портал не работает
				rpc_gate_tank.rpc(t.peer_id, i, p)
			return


@rpc("any_peer", "call_local", "reliable")
func rpc_gate_tank(id: int, gate: int, p: Vector2) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != (1 if game.ai_driven(id) else id):
		return
	if not on or gate < 0 or gate >= gates.size() or not game.tanks.has(id) or game.tanks[id].dead:
		return
	if p.distance_to(gates[gate ^ 1]) > 100.0:
		return
	var t: Node2D = game.tanks[id]
	t.snap_to(p)
	t.gate_from = p
	t.gate_lock = true
	t.on_gate()
	for k in [gate, gate ^ 1]:
		_gate_fx(k, 40.0)
	Sfx.play("boost", p, -2.0)


func _gate_fx(i: int, r: float) -> void:
	game.spawn_fx(gates[i], r, gate_color(i), 0.3, false)


func gate_color(i: int) -> Color:
	return GATE_COLORS[(i >> 1) % GATE_COLORS.size()]


## Первый портал на пути снаряда: [номер, точка входа] или []. skip — портал, из которого он вылетает.
func gate_on_path(a: Vector2, b: Vector2, skip: int) -> Array:
	var best: Array = []
	var bd := INF
	for i in gates.size():
		if i == skip:
			continue
		var g: Vector2 = gates[i]
		if a.distance_to(g) <= GATE_SHOT:
			continue   # выстрел из танка, который стоит в портале: летит наружу
		var k := Geometry2D.segment_intersects_circle(a, b, g, GATE_SHOT)
		if k < 0.0:
			continue
		var d := k * a.distance_to(b)
		if d < bd:
			bd = d
			best = [i, a.lerp(b, k)]
	return best


func shot_fx(i: int) -> void:
	for k in [i, i ^ 1]:
		_gate_fx(k, 24.0)
	Sfx.play("bounce", gates[i ^ 1], -10.0)


# ---------- Конвейеры ----------

func belt_at(p: Vector2) -> Vector2:
	for b in belts:
		if (b[0] as Rect2).has_point(p):
			return (b[1] as Vector2) * BELT_SPEED
	return Vector2.ZERO


# ---------- Боты ----------

## Куда ехать боту: если через портал до врага заметно ближе, чем в объезд, — к порталу.
func ai_goal(from: Vector2, enemy: Vector2) -> Variant:
	var best: Variant = null
	var bd := from.distance_to(enemy) * 0.75
	for i in gates.size():
		# случайная добавка: из равных путей боты с разных сторон выбирают одинаково часто
		var d: float = from.distance_to(gates[i]) + (gates[i ^ 1] as Vector2).distance_to(enemy) + randf_range(0.0, 30.0)
		if d < bd:
			bd = d
			best = gates[i]
	return best


## Курс с поправкой на ленту: чтобы ехать в сторону ang, рулить надо чуть против неё.
func ai_heading(pos: Vector2, ang: float, speed: float) -> float:
	var v := belt_at(pos)
	if v == Vector2.ZERO:
		return ang
	return (Vector2.RIGHT.rotated(ang) * maxf(speed, 1.0) - v).angle()


# ---------- Отрисовка ----------

func _process(_delta: float) -> void:
	if on:
		queue_redraw()
		mover_layer.queue_redraw()


func _draw() -> void:
	if not on:
		return
	for m in movers:
		_draw_rail(m)
	for b in belts:
		_draw_belt(b[0], b[1])
	for i in gates.size():
		_draw_gate(gates[i], i)


## Паз в полу: видно, докуда доедет стена.
func _draw_rail(m: Dictionary) -> void:
	var a: Vector2 = (m["r"] as Rect2).get_center()
	var b: Vector2 = a + m["to"]
	var half: float = absf((m["size"] as Vector2).dot((m["to"] as Vector2).normalized())) / 2.0
	var dir: Vector2 = (m["to"] as Vector2).normalized()
	a -= dir * half
	b += dir * half
	draw_line(a, b, Color(0.07, 0.06, 0.09, 0.75), 12.0)
	draw_line(a, b, Color(0.3, 0.31, 0.36, 0.9), 6.0)
	draw_line(a + Vector2(1, 1), b + Vector2(1, 1), Color(0.12, 0.12, 0.15), 2.5)


func _draw_belt(r: Rect2, dir: Vector2) -> void:
	var horiz := dir.x != 0.0
	var long := r.size.x if horiz else r.size.y
	var wide := r.size.y if horiz else r.size.x
	# рисуем в системе ленты: x — вдоль движения
	draw_set_transform(r.get_center(), dir.angle(), Vector2.ONE)
	var o := Vector2(-long / 2.0, -wide / 2.0)
	var shift := fposmod(clock * BELT_SPEED, TILE)
	var tex: Texture2D = Art.tex("belt") if Art.enabled() else null
	if tex:
		var s: float = Art.scale_of("belt")
		var ts := tex.get_size()
		var off := shift
		if Art.style == "pixel":
			off = floorf(off)
		var x := off - TILE
		while x < long:
			var x0 := maxf(x, 0.0)
			var x1 := minf(x + TILE, long)
			draw_texture_rect_region(tex, Rect2(o + Vector2(x0, 0), Vector2(x1 - x0, wide)),
				Rect2((x0 - x) / s, 0, (x1 - x0) / s, ts.y))
			x += TILE
	else:
		draw_rect(Rect2(o, Vector2(long, wide)), Color("23262e"))
		var x := shift
		while x < long - 14.0:
			var c := Vector2(o.x + x, 0)
			draw_polyline(PackedVector2Array([c + Vector2(0, -14), c + Vector2(14, 0), c + Vector2(0, 14)]), Color("d8a820"), 4.0)
			x += TILE
	# борта: светлый сверху-слева, тёмный снизу-справа, как у остальных предметов
	var ink := Color("15111c")
	draw_rect(Rect2(o, Vector2(long, wide)), ink, false, 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_line(Vector2(r.position.x, r.end.y + 2), r.end + Vector2(2, 2), Color(0, 0, 0, 0.3), 5.0)
	draw_line(Vector2(r.end.x + 2, r.position.y), r.end + Vector2(2, 2), Color(0, 0, 0, 0.3), 5.0)


func _draw_gate(p: Vector2, i: int) -> void:
	var col := gate_color(i)
	if Art.enabled() and Art.has_part("gate"):
		var ang := clock * 1.6
		if Art.style == "pixel":
			ang = snappedf(ang, TAU / 16.0)
		Art.draw_part(self, "gate_swirl", p, ang, 1.0, col, 0.0, false)
		Art.draw_part(self, "gate", p, 0.0, 1.0, col)
	else:
		draw_circle(p, GATE_R, Color("15111c"))
		draw_circle(p, GATE_R - 5.0, col.darkened(0.55))
		for k in 3:
			draw_arc(p, 6.0 + 6.0 * k, clock * 2.0 + k * 2.0, clock * 2.0 + k * 2.0 + 3.6, 16, col.lightened(0.2), 3.0)
		draw_arc(p, GATE_R - 2.5, 0, TAU, 32, col, 4.0)
	# число точек на ободе — номер пары: пары различимы и без цвета
	for k in (i >> 1) + 1:
		var a := -PI / 2.0 + (k - (i >> 1) * 0.5) * 0.5
		var c := p + Vector2.RIGHT.rotated(a) * (GATE_R - 3.5)
		draw_circle(c, 4.0, Color("15111c"))
		draw_circle(c, 2.4, Color.WHITE)


## Движущиеся стены в момент t (в игре — сейчас, в повторе гибели — тогда).
func draw_movers(ci: CanvasItem, t: float) -> void:
	for m in movers:
		var s: Vector2 = m["size"]
		var r := Rect2(mover_pos(m, t) - s / 2.0, s)
		if Art.style == "pixel":
			r.position = r.position.round()
		ci.draw_rect(Rect2(r.position + Vector2(8, 10), s), Color(0, 0, 0, 0.35))
		var tex: Texture2D = Art.tex("mover_block") if Art.enabled() else null
		if tex:
			_nine(ci, tex, r, Art.scale_of("mover_block"))
		else:
			ci.draw_rect(r, Color("d8a820"))
			ci.draw_rect(r.grow(-6), Color("4a4f5c"))
			ci.draw_rect(r, Color("15111c"), false, 2.0)
		# стрелка хода посередине
		var dir: Vector2 = (m["to"] as Vector2).normalized() * signf(sin(TAU * (t / float(m["t"]) + float(m["ph"]))) + 0.0001)
		var c := r.get_center()
		var n := dir.orthogonal()
		for w in [[9.0, Color("15111c")], [6.0, Color("ffd23a")]]:
			var k: float = w[0]
			ci.draw_colored_polygon(PackedVector2Array([c + dir * k * 1.3, c - dir * k * 0.7 + n * k, c - dir * k * 0.7 - n * k]), w[1])


## Девять частей: углы как есть, края и середина замощены (полосы не растягиваются).
func _nine(ci: CanvasItem, tex: Texture2D, r: Rect2, s: float) -> void:
	var full := tex.get_size()
	var m := full.x / 4.0          # поле текстуры
	var g := m * s                 # оно же в игровых пикселях
	var mid := full.x - 2.0 * m
	var xs := _cuts(r.size.x, g, mid * s)
	var ys := _cuts(r.size.y, g, mid * s)
	for a in xs:
		for b in ys:
			ci.draw_texture_rect_region(tex, Rect2(r.position + Vector2(a[0], b[0]), Vector2(a[1], b[1])),
				Rect2(a[2] / s, b[2] / s, a[1] / s, b[1] / s))


## [место, длина, откуда в текстуре] вдоль одной оси.
static func _cuts(total: float, g: float, mid: float) -> Array:
	var out: Array = [[0.0, g, 0.0]]
	var x := g
	while x < total - g - 0.01:
		var w := minf(mid, total - g - x)
		out.append([x, w, g])
		x += w
	out.append([total - g, g, g + mid])
	return out
