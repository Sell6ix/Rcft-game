extends RefCounted
## Бот «Канонады»: примеряет выстрелы тем же расчётом, что и настоящий залп, а потом ошибается —
## тем сильнее, чем ниже сложность. По той же цели с того же места он пристреливается.
## Расчёт размазан по тактам, чтобы игра не подтормаживала.

const Sim := preload("res://scripts/cannon_sim.gd")
const ANGLES := [35.0, 45.0, 52.0, 60.0, 67.0, 74.0, 81.0, 22.0]
const COARSE := 9
const FINE := 5
## по сложности: ошибка угла (рад), силы (доля), какую часть ветра учитывает, сколько видов снарядов примеряет, думает (с)
## снаряды, чей полёт не похож на «Болванку»: под них — свои углы
const OWN_ARC := {"boomer": [45.0, 58.0, 70.0], "chute": [48.0, 60.0, 72.0]}
## их одним сравнением урона не оценить: про каждый решает _helpers() или отдельная ветка
const SPECIAL := ["ball", "dirt", "needle", "beam", "jump", "swap", "dome"]
const SKILL := [[0.06, 0.075, 0.35, 2, 1.5], [0.026, 0.032, 0.85, 4, 1.2], [0.008, 0.009, 1.0, 7, 0.9]]
const LEARN := 0.62                # во столько раз меньше ошибка с каждым следующим выстрелом по цели

static var _memory: Dictionary = {}   # id → {target, x, n}

var m: Node
var id := 0
var done := false
var _sk: Array
var _wind := 0.0
var _t := 0.0
var _stage := "solve"
var _target := 0
var _jobs: Array = []
var _found: Array = []             # [промах, угол, сила]
var _back: Dictionary = {}         # то же для снарядов со своей дугой: вид → [промах, угол, сила]
var _cands: Array = []
var _half: Dictionary = {}         # выстрел → ценность с промахом в одну сторону, ждёт второй
var _mood := randf()                # насколько тянет на хитрость вместо выстрела
var _best: Array = []              # [ценность, угол, сила, снаряд]
var _from := Vector2.ZERO
var _final: Array = []
var _drive_to := INF
var _moved := false


func _init(mode: Node, p_id: int) -> void:
	m = mode
	id = p_id
	_sk = SKILL[clampi(m.game.bot_skill, 0, 2)]
	_wind = m.wind * _sk[2]
	_target = _pick_target()
	_plan()


func _tank() -> Node2D:
	return m.game.tanks[id]


func _pick_target() -> int:
	var best := 0
	var bv := -1e9
	for o in m.alive():
		if not m._foe(id, o):
			continue
		var t: Node2D = m.game.tanks[o]
		var v: float = -t.hp * 0.8 - absf(t.position.x - _tank().position.x) * 0.03 + randf() * 45.0
		if _memory.get(id, {}).get("target", 0) == o:
			v += 25.0                # начатого не бросает
		if v > bv:
			bv = v
			best = o
	return best


func _plan() -> void:
	_stage = "solve"
	_jobs.clear()
	_found.clear()
	_back.clear()
	_cands.clear()
	_half.clear()
	_best = []
	if _target == 0:
		return
	var right: bool = m.game.tanks[_target].position.x > _tank().position.x
	for a in ANGLES:
		var r := deg_to_rad(a + randf_range(-2.0, 2.0))
		_jobs.append([-r if right else -PI + r, "ball"])
	for k in OWN_ARC:
		if m.has_ammo(id, k) and _sk[3] > 2:
			for a in OWN_ARC[k]:
				_jobs.append([-deg_to_rad(a) if right else -PI + deg_to_rad(a), k])


func step(delta: float) -> void:
	_t += delta
	if _target == 0 or not m.game.tanks.has(_target):
		done = _t > 0.5
		return
	match _stage:
		"solve":
			if _jobs.is_empty():
				_make_cands()
			else:
				var j: Array = _jobs.pop_back()
				_solve(j[0], j[1])
		"test":
			if _cands.is_empty():
				_decide()
			else:
				_test(_cands.pop_back())
		"drive":
			var dir := signf(_drive_to - _tank().position.x)
			if absf(_drive_to - _tank().position.x) < 3.0 or _t > 3.2 or not m.drive(id, dir, delta):
				_plan()
		"turn":
			var d: Dictionary = m.aim[id]
			var k := 1.0 - exp(-delta * 5.0)
			d["a"] = m.fix_angle(lerp_angle(d["a"], _final[0], k))
			d["p"] = lerpf(d["p"], _final[1], k)
			if _t > _sk[4] and absf(angle_difference(d["a"], _final[0])) < 0.012 and absf(d["p"] - _final[1]) < 0.5:
				d["a"] = _final[0]
				d["p"] = _final[1]
				done = true


func _goal() -> Vector2:
	return m.game.tanks[_target].position


## Для угла ищем силу, при которой снаряд падает ближе всего к цели.
func _solve(a: float, k: String) -> void:
	var t := _tank()
	_from = Sim.muzzle(t.position.x, t.ground_y(), a)
	var wk := float(t.st.get("cn_wind", 1.0))
	var goal := _goal()
	var bd := INF
	var bp := 60.0
	for i in COARSE:
		var p := 28.0 + 72.0 * i / (COARSE - 1)
		var d := _miss(a, p, k, wk, goal)
		if d < bd:
			bd = d
			bp = p
	var w := 4.5
	for i in FINE:
		for q in [bp - w, bp + w]:
			if q > 5.0 and q <= 100.0:
				var d := _miss(a, q, k, wk, goal)
				if d < bd:
					bd = d
					bp = q
		w *= 0.5
	if k == "ball":
		_found.append([bd, a, bp])
	else:
		_back.get_or_add(k, []).append([bd, a, bp])


func _miss(a: float, p: float, k: String, wk: float, goal: Vector2) -> float:
	return Sim.trace(m.h, _from, a, p, k, _wind, wk).distance_to(goal)


func _make_cands() -> void:
	_found.sort_custom(func(x, y): return x[0] < y[0])
	var kinds: Array = m.ammo[id].keys().filter(func(k): return m.has_ammo(id, k) and not SPECIAL.has(k) and not OWN_ARC.has(k))
	kinds.shuffle()
	kinds = ["ball"] + kinds.slice(0, int(_sk[3]) - 1)
	for f in _found.slice(0, 3 if _sk[3] > 2 else 2):
		for k in kinds:
			_cands.append([f[1], f[2], k])
	if m.has_ammo(id, "needle"):
		var to: Vector2 = _goal() - m.pivot(_tank())      # «Гвоздь» — почти по прямой
		for up in [0.02, 0.09, 0.17]:
			var a: float = m.fix_angle(to.angle() + (-up if to.x > 0.0 else up))
			_cands.append([a, 100.0, "needle"])
	if m.has_ammo(id, "beam"):
		var b: Vector2 = _goal() - m.pivot(_tank())
		_cands.append([m.fix_angle(b.angle()), 100.0, "beam"])
	for k in _back:
		_back[k].sort_custom(func(x, y): return x[0] < y[0])
		for f in _back[k].slice(0, 2):
			_cands.append([f[1], f[2], k])
	_extra(kinds)
	# каждый выстрел примеряем дважды, с промахом туда и сюда: иначе снаряды, которым точность
	# не нужна («Паучок», «Дрожь»), всегда кажутся хуже идеальной «Болванки»
	for c in _cands.duplicate():
		_cands.append(c)
	_stage = "test"


## Выстрелы, до которых меткость «Болванки» не додумается.
func _extra(kinds: Array) -> void:
	if kinds.has("far"):                   # навесом: самая крутая дуга, которая долетает
		var high: Array = []
		for f in _found:
			if f[0] < 45.0 and (high.is_empty() or absf(f[1] + PI / 2.0) < absf(high[1] + PI / 2.0)):
				high = f
		if not high.is_empty():
			_cands.append([high[1], high[2], "far"])
	for k in ["drill", "spider"]:          # с недолётом: дальше доберётся по земле или сквозь холм
		if kinds.has(k):
			for q in [0.8, 0.9]:
				_cands.append([_found[0][1], _found[0][2] * q, k])
	if _sk[3] <= 2:
		return
	var t := _tank()
	if m.has_ammo(id, "swap") and _goal().y < t.position.y - 90.0:
		_cands.append([_found[0][1], _found[0][2], "swap"])        # враг на горе — отбираем гору
	if m.has_ammo(id, "dome") and t.hp < float(t.st["max_hp"]) * 0.6 and not m.domes.any(func(d): return d["o"] == id and absf(d["x"] - t.position.x) < 45.0):
		_cands.append([-PI / 2.0, 14.0, "dome"])


func _test(c: Array) -> void:
	var t := _tank()
	var miss := 0.6 if _half.has(c) else -0.6
	var shot := {"id": id, "x": t.position.x, "y": t.ground_y(), "a": m.fix_angle(c[0] + _sk[0] * miss), "p": clampf(c[1] * (1.0 + _sk[1] * miss), 5.0, 100.0), "k": c[2], "st": t.st}
	var r: Dictionary = Sim.new().simulate(m.h, m._bodies(), [shot], _wind, 1, m.damage_mult(), m._foe, [], m.domes)
	var sum := {}
	for e in r["events"]:
		var d := Sim.hurt_of(e)
		for o in d:
			sum[o] = float(sum.get(o, 0.0)) + float(d[o])
	var v := 0.0
	for e in r["events"]:                  # польза, которой не видно по урону этого хода
		if e[1] == "plant" and absf(e[2]["x"] - _goal().x) < 60.0:
			v += 22.0
		elif e[1] == "glue" and e[5].has(_target):
			v += 14.0
		elif e[1] == "dome" and absf(e[2]["x"] - t.position.x) < 45.0:
			v += 28.0 + 24.0 * _mood
		elif e[1] == "jump" and c[2] == "swap" and e[2] == id:
			v += 14.0 + 28.0 * _mood
		elif e[1] == "block":
			v += 11.0                  # пробивает чужой «Зонт»
		elif e[1] == "boom" and e[6] == "leech" and e[5].has(_target):
			v += minf(e[5][_target], float(t.st["max_hp"]) - t.hp) * 0.6
	for o in sum:
		var hp: float = m.game.tanks[o].hp
		if o == id:
			v -= sum[o] * 1.6 + (200.0 if sum[o] >= hp else 0.0)
		elif m._foe(id, o):
			v += minf(sum[o], hp) + (30.0 if sum[o] >= hp else 0.0)
	if c[2] in ["far", "chute"]:
		v *= 0.75                      # крутая дуга и ветер не прощают ошибок
	if not _half.has(c):
		_half[c] = v
		return
	v = (v + _half[c]) / 2.0
	v += randf() * 4.0 - (2.0 if c[2] != "ball" else 0.0)     # особые снаряды зря не тратит
	if _best.is_empty() or v > _best[0]:
		_best = [v, c[0], c[1], c[2]]


func _decide() -> void:
	if (_best.is_empty() or _best[0] < 8.0) and not _moved:
		# отсюда не достать: отъезжаем и пробуем ещё раз
		_moved = true
		var reach: float = m.FUEL * float(_tank().st.get("cn_fuel", 1.0))
		var side := 1.0 if randf() < 0.5 else -1.0
		if m.h[int(clampf(_tank().position.x + side * 90.0, 0, 1600) / 2)] > m.h[int(clampf(_tank().position.x - side * 90.0, 0, 1600) / 2)]:
			side = -side             # туда, где выше
		_drive_to = clampf(_tank().position.x + side * reach * randf_range(0.6, 0.95), Sim.MIN_X + 4.0, Sim.W - Sim.MIN_X - 4.0)
		_stage = "drive"
		return
	if (_best.is_empty() or _best[0] < 4.0) and m.has_ammo(id, "jump") and not _found.is_empty():
		_best = [5.0, _found[0][1], _found[0][2] * randf_range(0.55, 0.75), "jump"]     # перелетает поближе
	if _best.is_empty() or _best[0] < 1.0:
		var f: Array = _found[0]
		_best = [0.0, f[1], f[2], "mole" if m.has_ammo(id, "mole") else "ball"]    # хотя бы копаем в ту сторону
	var mem: Dictionary = _memory.get(id, {})
	var same: bool = mem.get("target", 0) == _target and absf(float(mem.get("x", -999.0)) - _tank().position.x) < 25.0 and int(mem.get("turn", 0)) < m.turn_no
	var n: int = int(mem.get("n", 0)) + 1 if same else 0
	_memory[id] = {"target": _target, "x": _tank().position.x, "n": n, "turn": m.turn_no}
	var k := pow(LEARN, n)
	_final = [m.fix_angle(_best[1] + randfn(0.0, _sk[0]) * k), clampf(_best[2] * (1.0 + randfn(0.0, _sk[1]) * k), 5.0, 100.0)]
	m.aim[id]["k"] = _best[3]
	_stage = "turn"
