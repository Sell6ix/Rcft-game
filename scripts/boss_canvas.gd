extends Node2D
## Рисует приёмы боссов: предупреждения на земле (под танками) и лучи с молниями (over — над танками).
## Опасное место — всегда заливка со штрихами и тёмный контур: видно в любом стиле графики и без различения цветов.

const WARN := Color("ff5a3c")
const FLASH := 0.16

var boss: Node
var over := false
var _t := 0.0
var _flashes: Array = []


func _process(delta: float) -> void:
	_t += delta
	for f in _flashes:
		f[3] -= delta
	_flashes = _flashes.filter(func(f): return f[3] > 0.0)
	queue_redraw()


func flash(p: Vector2, q: Vector2, r: float) -> void:
	_flashes.append([p, q, r, FLASH])


func _draw() -> void:
	if boss == null or boss.game == null:
		return
	if over:
		_draw_over()
	else:
		_draw_ground()


func _draw_ground() -> void:
	for m in boss.marks:
		var k := clampf(1.0 - float(m["t"]) / float(m["T"]), 0.0, 1.0)
		if m["k"] == "circle":
			_circle(m["p"], float(m["r"]), k, m["fx"])
		else:
			_lane(m["p"], m["q"], float(m["r"]), k)
	for id in boss.info:
		if not boss.game.tanks.has(id):
			continue
		var d: Dictionary = boss.info[id]
		var t: Node2D = boss.game.tanks[id]
		if t.dead:
			continue
		if d["act"] == "under":
			_mound(t.position)
		elif d["act"] == "down":
			var left := clampf(float(d["t"]) / maxf(0.1, float(d["T"])), 0.0, 1.0)
			draw_arc(t.position, 50.0, 0, TAU, 40, Color(0, 0, 0, 0.6), 9.0)
			draw_arc(t.position, 50.0, -PI / 2, -PI / 2 + TAU * left, 40, Color("ffd84a"), 5.0)


func _circle(p: Vector2, r: float, k: float, fx: String) -> void:
	var col := WARN if fx != "bolt" else Color("4ab8ff")
	if fx == "egg":
		col = Color("ffb52e")
	draw_circle(p, r, Color(col, 0.16 + 0.12 * k))
	draw_circle(p, r * k, Color(col, 0.26))
	draw_arc(p, r, 0, TAU, 48, Color(0.1, 0.02, 0.05, 0.75), 5.0)
	draw_arc(p, r, 0, TAU, 48, col.lightened(0.25), 2.5)
	for i in 4:   # засечки сходятся к центру: видно, сколько осталось
		var d := Vector2.RIGHT.rotated(TAU * i / 4.0 + PI / 4.0)
		draw_line(p + d * r, p + d * r * lerpf(0.8, 0.25, k), Color(1, 1, 1, 0.8), 2.5)
	if fx == "egg":
		draw_circle(p, 13.0, Color(0.15, 0.08, 0.0, 0.9))
		draw_circle(p, 10.5, Color("ffe9a8"))
		draw_circle(p + Vector2(-3, -3), 3.5, Color.WHITE)


func _lane(p: Vector2, q: Vector2, r: float, k: float) -> void:
	var dir := (q - p).normalized()
	var n := dir.orthogonal() * r
	var length := p.distance_to(q)
	draw_colored_polygon(PackedVector2Array([p + n, q + n, q - n, p - n]), Color(WARN, 0.18 + 0.1 * k))
	var f := p + dir * length * k
	draw_colored_polygon(PackedVector2Array([p + n, f + n, f - n, p - n]) if k > 0.01 else PackedVector2Array([p + n, p + n + dir, p - n + dir, p - n]), Color(WARN, 0.22))
	for s in [n, -n]:
		draw_line(p + s, q + s, Color(0.1, 0.02, 0.05, 0.7), 5.0)
		draw_line(p + s, q + s, WARN.lightened(0.25), 2.5)
	if r > 20.0:
		# стрелки: куда понесётся
		var x := fmod(_t * 160.0, 70.0)
		while x < length - 10.0:
			var c := p + dir * x
			draw_polyline(PackedVector2Array([c + n * 0.5 - dir * 16.0, c, c - n * 0.5 - dir * 16.0]), Color(1, 1, 1, 0.65), 4.0)
			x += 70.0


## Бур под землёй: холмик с трещинами.
func _mound(p: Vector2) -> void:
	draw_circle(p + Vector2(3, 5), 34.0, Color(0, 0, 0, 0.25))
	draw_circle(p, 32.0, Color("6b4a2e"))
	draw_circle(p + Vector2(-2, -3), 25.0, Color("8a6440"))
	draw_circle(p + Vector2(-4, -6), 15.0, Color("a87e54"))
	draw_arc(p, 32.0, 0, TAU, 32, Color("2a1a10"), 3.0)
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var d := Vector2.RIGHT.rotated(a)
		var j := 4.0 * sin(_t * 30.0 + i * 2.0)
		draw_polyline(PackedVector2Array([p + d * 28.0, p + d.rotated(0.12) * 42.0, p + d.rotated(-0.05) * (54.0 + j)]), Color("2a1a10"), 3.0)
		draw_circle(p + d.rotated(_t * 2.0) * (36.0 + j), 4.0, Color("8a6440"))


func _draw_over() -> void:
	var g: Node = boss.game
	for id in boss.beams:
		if not g.tanks.has(id):
			continue
		var p: Vector2 = g.tanks[id].position
		var on: bool = boss.beam_on(id)
		var bm: Dictionary = boss.beams[id]
		for a in boss.beam_dirs(id):
			var dir := Vector2.RIGHT.rotated(a)
			var end: Vector2 = boss.ray_end(p, dir, boss.BEAM_LEN)
			if on:
				draw_line(p, end, Color(0.05, 0.1, 0.3, 0.6), 24.0)
				draw_line(p, end, Color("4ab8ff"), 16.0)
				draw_line(p, end, Color.WHITE, 6.0 + 2.0 * sin(_t * 40.0))
				_bolt(p, end, Color(0.8, 0.95, 1.0, 0.8), 14.0, 2.0)
				draw_circle(end, 10.0 + 3.0 * sin(_t * 30.0), Color("bfe8ff"))
			else:
				draw_dashed_line(p, end, Color(0.05, 0.1, 0.3, 0.7), 6.0, 16.0)
				draw_dashed_line(p, end, Color("bfe8ff"), 3.0, 16.0)
				# стрелка: в какую сторону пойдёт луч
				var c := p + dir * minf(170.0, p.distance_to(end) * 0.7)
				var side := dir.orthogonal() * (-1.0 if float(bm["w"]) < 0.0 else 1.0)
				draw_line(c, c + side * 44.0, Color.WHITE, 5.0)
				draw_colored_polygon(PackedVector2Array([c + side * 62.0, c + side * 40.0 + dir * 14.0, c + side * 40.0 - dir * 14.0]), Color.WHITE)
	for id in boss.info:
		var d: Dictionary = boss.info[id]
		if not g.tanks.has(id) or g.tanks[id].dead:
			continue
		var t: Node2D = g.tanks[id]
		if d["kind"] == "pylon" and g.tanks.has(int(d["own"])):
			_bolt(t.position, g.tanks[int(d["own"])].position, Color("7fd0ff"), 9.0, 2.5)
		if d["kind"] == "tesla" and boss.shielded(id):
			var r: float = t.radius + 16.0
			draw_circle(t.position, r, Color(0.3, 0.7, 1.0, 0.16))
			draw_arc(t.position, r, 0, TAU, 40, Color(0.05, 0.1, 0.3, 0.6), 7.0)
			draw_arc(t.position, r, 0, TAU, 40, Color("8fdcff"), 3.5)
		if d["act"] == "stun":
			for i in 3:   # звёздочки: сейчас бить больнее
				_star(t.position + Vector2(cos(_t * 4.0 + TAU * i / 3.0) * 34.0, sin(_t * 4.0 + TAU * i / 3.0) * 13.0 - t.radius - 4.0), 8.0)
	if not boss.link.is_empty() and g.tanks.has(boss.link["a"]) and g.tanks.has(boss.link["b"]):
		var p1: Vector2 = g.tanks[boss.link["a"]].position
		var p2: Vector2 = g.tanks[boss.link["b"]].position
		if boss.link["on"]:
			draw_line(p1, p2, Color(0.2, 0.0, 0.25, 0.5), 18.0)
			draw_line(p1, p2, Color("e07af0"), 9.0)
			_bolt(p1, p2, Color.WHITE, 12.0, 3.0)
		elif boss.link["t"] < 1.2:   # скоро включится
			draw_dashed_line(p1, p2, Color(0.2, 0.0, 0.25, 0.7), 5.0, 14.0)
			draw_dashed_line(p1, p2, Color("f4b8ff"), 2.5, 14.0)
	for f in _flashes:
		var k: float = f[3] / FLASH
		draw_line(f[0], f[1], Color(1, 0.6, 0.3, 0.8 * k), float(f[2]) * 2.0)
		draw_line(f[0], f[1], Color(1, 1, 1, k), float(f[2]))


func _bolt(a: Vector2, b: Vector2, col: Color, amp: float, w: float) -> void:
	var n := maxi(2, int(a.distance_to(b) / 26.0))
	var side := (b - a).normalized().orthogonal()
	var pts := PackedVector2Array([a])
	var s := floorf(_t * 18.0)
	for i in range(1, n):
		pts.append(a.lerp(b, float(i) / n) + side * amp * sin(s * 7.3 + i * 2.7) * cos(s * 3.1 + i * 5.9))
	pts.append(b)
	draw_polyline(pts, col, w)


func _star(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.UP.rotated(TAU * i / 10.0) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, Color("ffd84a"))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.2, 0.1, 0.0, 0.9), 2.0)
