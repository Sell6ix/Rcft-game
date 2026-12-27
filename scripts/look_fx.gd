extends Node2D
## Своя вспышка выстрела и свой взрыв танка (гараж → «Эффекты»): горсть летящих фигурок.

const PALETTE := ["ff5a5a", "ffd84a", "5ae08a", "4ab8ff", "c98aff", "ff8ad0"]
const INK := Color(0.09, 0.075, 0.115)

var kind := "confetti"
var color := Color.WHITE
var big := true          # взрыв танка; иначе вспышка у ствола
var angle := 0.0
var k := 1.0
var duration := 1.1
var t := 0.0
var still := false       # гараж: один застывший кадр
var _p: Array = []       # [направление и скорость, размер, цвет, вращение, фигура]


func start(p_kind: String, col: Color, p_big: bool, p_angle: float, p_k: float) -> void:
	kind = p_kind
	color = col
	big = p_big
	angle = p_angle
	k = p_k
	duration = 1.1 if big else 0.35
	var n := {"ghost": 5, "ring": 3, "bolts": 9}.get(kind, 26) as int if big else 6
	for i in n:
		var a := randf() * TAU if big else angle + randf_range(-0.55, 0.55)
		var sp := randf_range(35.0, 120.0) if big else randf_range(25.0, 60.0)
		_p.append([Vector2.from_angle(a) * sp, randf_range(3.0, 6.0) if big else randf_range(2.0, 3.6), _color(i), randf_range(-9.0, 9.0)])


func _color(i: int) -> Color:
	match kind:
		"hearts": return Color("ff5a86") if i % 3 else Color("ff9ab8")
		"stars": return Color("ffd84a") if i % 3 else Color.WHITE
		"coins": return Color("ffc83d")
		"bubbles": return Color("9fe6ff")
		"bolts": return Color("7fd8ff") if i % 2 else Color.WHITE
		"pixels": return [color, color.lightened(0.4), color.darkened(0.4)][i % 3]
		"ghost", "ring": return Color(0.95, 0.95, 1.0)
	return Color(PALETTE[i % PALETTE.size()])


func _process(delta: float) -> void:
	if still:
		return
	t += delta
	if t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var u := t / duration
	var fade := clampf((1.0 - u) * 2.5, 0.0, 1.0)
	var go := 1.0 - pow(1.0 - u, 2.5)
	if kind == "ghost":
		_ghost(u, fade)
	for i in _p.size():
		var p: Array = _p[i]
		var at: Vector2 = p[0] * go * k
		var s: float = p[1] * k
		var c := Color(p[2], fade)
		if kind == "ring":
			draw_arc(p[0].normalized() * go * 26.0 * k * (0.5 + i * 0.35), (3.0 + 8.0 * u) * k, 0, TAU, 20, c, 2.5 * k * (1.0 - u) + 0.5)
		elif kind == "bubbles":
			draw_circle(at, s, Color(c, fade * 0.35))
			draw_arc(at, s, 0, TAU, 16, c, 1.4)
			draw_circle(at + Vector2(-0.35, -0.35) * s, s * 0.22, Color(1, 1, 1, fade))
		elif kind == "bolts":
			_bolt(at * 0.35, at, c, i)
		elif kind == "firework":
			draw_line(at * 0.72, at, c, 2.6 * k)
			draw_circle(at, 2.4 * k, Color(1, 1, 1, fade))
		else:
			_shape(at, s, p[3] * t, c)


func _shape(at: Vector2, s: float, rot: float, c: Color) -> void:
	var id: String = {"hearts": "heart", "stars": "star", "coins": "coin", "ghost": "dot"}.get(kind, "rect")
	draw_shape(self, id, at, s, rot, c, Color(INK, c.a))


## Фигурка с тёмным контуром. Её же рисуют следы гусениц.
static func draw_shape(ci: CanvasItem, id: String, at: Vector2, s: float, rot: float, c: Color, ink: Color) -> void:
	var pts := PackedVector2Array()
	match id:
		"dot":
			ci.draw_circle(at, s, c)
			return
		"coin":
			var w := absf(cos(rot * 1.5)) * 0.8 + 0.2
			for i in 12:
				pts.append(at + Vector2(cos(i * TAU / 12.0) * w, sin(i * TAU / 12.0)) * s)
		"star":
			for i in 10:
				pts.append(at + Vector2.from_angle(rot + i * TAU / 10.0) * s * (1.25 if i % 2 == 0 else 0.55))
		"heart":
			for v in [Vector2(0, 1.0), Vector2(-1.0, 0.0), Vector2(-0.95, -0.6), Vector2(-0.5, -0.9), Vector2(0, -0.45), Vector2(0.5, -0.9), Vector2(0.95, -0.6), Vector2(1.0, 0.0)]:
				pts.append(at + v.rotated(sin(rot) * 0.4) * s)
		_:
			for v in [Vector2(-1, -0.6), Vector2(1, -0.6), Vector2(1, 0.6), Vector2(-1, 0.6)]:
				pts.append(at + v.rotated(rot) * s * 0.8)
	ci.draw_colored_polygon(pts, c)
	if ink.a > 0.0:
		pts.append(pts[0])
		ci.draw_polyline(pts, ink, 1.2)


func _bolt(a: Vector2, b: Vector2, c: Color, i: int) -> void:
	var side := (b - a).orthogonal().normalized() * (5.0 if i % 2 else -5.0) * k
	var pts := PackedVector2Array([a, a.lerp(b, 0.35) + side, a.lerp(b, 0.6) - side, b])
	draw_polyline(pts, Color(INK, c.a * 0.7), 5.0 * k)
	draw_polyline(pts, c, 2.6 * k)


func _ghost(u: float, fade: float) -> void:
	var at := Vector2(sin(u * 9.0) * 6.0, -10.0 - 55.0 * u) * k
	var r := 15.0 * k * minf(1.0, 0.4 + u * 4.0)
	var pts := PackedVector2Array()
	for i in 11:
		pts.append(at + Vector2.from_angle(PI + PI * i / 10.0) * r)
	for i in 7:
		pts.append(at + Vector2(r - 2.0 * r * i / 6.0, r * (1.25 if i % 2 == 0 else 0.9)))
	draw_colored_polygon(pts, Color(0.97, 0.97, 1.0, fade * 0.92))
	pts.append(pts[0])
	draw_polyline(pts, Color(INK, fade), 1.8)
	for sx in [-0.35, 0.35]:
		draw_circle(at + Vector2(sx, -0.1) * r, r * 0.17, Color(INK, fade))
	draw_circle(at + Vector2(0, 0.4) * r, r * 0.15, Color(INK, fade))
