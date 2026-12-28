extends Node2D
## Следы гусениц: отрезки, которые медленно тают.

const MAX := 1600
const LIFE := 12.0
const SCORCH_LIFE := 18.0

const LookFx := preload("res://scripts/look_fx.gd")
const STAMPS := {"hearts": "heart", "stars": "star"}

var segs: Array = []  # [a, b, born, вид, цвет, номер]
var scorches: Array = []   # пятна гари от взрывов: [место, радиус, когда, поворот]
var _n := 0
var time := 0.0
var game: Node
var _skip := 0


func add(a: Vector2, b: Vector2, kind := "std", col := Color.BLACK) -> void:
	_n += 1
	segs.append([a, b, time, kind, col, _n >> 1])   # левый и правый след — пара с одним номером
	if segs.size() > MAX:
		segs.pop_front()


func scorch(p: Vector2, r: float) -> void:
	if Art.enabled() and not Profile.fx_low and not game.cannon.on:
		scorches.append([p, minf(r, 90.0), time, randf() * TAU])
		if scorches.size() > 40:
			scorches.pop_front()


func _process(delta: float) -> void:
	time += delta
	while segs.size() > 0 and time - segs[0][2] > LIFE:
		segs.pop_front()
	while scorches.size() > 0 and time - scorches[0][2] > SCORCH_LIFE:
		scorches.pop_front()
	_skip = (_skip + 1) % 3   # следы тают 12 с: каждый третий кадр глазу хватает
	if _skip == 0:
		queue_redraw()


func _draw() -> void:
	var view: Rect2 = game.view
	var pop := Art.style == "pop"
	for s in scorches:
		if not view.has_point(s[0]):
			continue
		var fade := minf(1.0, (1.0 - (time - s[2]) / SCORCH_LIFE) * 2.0)
		if pop:
			Art.draw_part(self, "env_scorch", s[0], s[3], float(s[1]) / 40.0, Color.WHITE, 0.0, false, Color(1, 1, 1, fade))
			continue
		var ink := Color(0.07, 0.05, 0.06, 0.34 * fade) if Art.style != "neon" else Color(0.02, 0.02, 0.09, 0.5 * fade)
		# одна мягкая картинка вместо кругов: все пятна уходят видеокарте одним вызовом
		for i in 4:
			var d: Vector2 = Vector2.from_angle(s[3] + i * 1.9) * s[1] * 0.3 * (i % 3)
			Art.draw_light(self, s[0] + d, s[1] * (0.8 - 0.12 * i), ink)
	for s in segs:
		if not view.has_point(s[0]):
			continue
		var left: float = 1.0 - (time - float(s[2])) / LIFE
		if s[3] == "std":
			draw_line(s[0], s[1], Color(Art.POP_SHADE, 0.2 * left) if pop else Color(0, 0, 0, 0.26 * left) if Art.style != "neon" else Color(0.55, 0.52, 1.0, 0.2 * left), 6.0)
		else:
			draw_own(self, s, left)


## Свои следы из гаража. Не ярче половины, чтобы не спорили со снарядами.
static func draw_own(ci: CanvasItem, s: Array, left: float) -> void:
	var a: Vector2 = s[0]
	var b: Vector2 = s[1]
	var c: Color = s[4]
	var n: int = s[5]
	match s[3]:
		"paint":
			ci.draw_line(a, b, Color(c, 0.45 * left), 6.0)
		"dash":
			if n % 3 == 0:
				ci.draw_line(a, a + (b - a) * 1.6, Color(c, 0.55 * left), 5.0)
		"rainbow":
			ci.draw_line(a, b, Color.from_hsv(fmod(n * 0.035, 1.0), 0.65, 1.0, 0.45 * left), 6.0)
		"fire":
			var hot := clampf(left * 3.0 - 2.0, 0.0, 1.0)   # горит первую треть, дальше гарь
			ci.draw_line(a, b, Color(0.08, 0.05, 0.05, 0.3 * left), 6.0)
			if hot > 0.0:
				ci.draw_line(a, b, Color(1.0, 0.35 + 0.45 * hot, 0.1, 0.55 * hot), 5.0)
		_:
			if n % 3 != 0:
				return
			var rot := (b - a).angle()
			var col := Color(c, 0.6 * left)
			if s[3] == "paws":
				ci.draw_circle(a, 3.0, col)
				for i in [-1, 0, 1]:
					ci.draw_circle(a + Vector2(4.0 - absf(i), i * 2.7).rotated(rot), 1.3, col)
			elif s[3] == "flowers":
				for i in 5:
					ci.draw_circle(a + Vector2.from_angle(n + i * TAU / 5.0) * 2.8, 1.9, col)
				ci.draw_circle(a, 1.7, Color(1.0, 0.9, 0.4, 0.7 * left))
			else:
				LookFx.draw_shape(ci, STAMPS[s[3]], a, 4.2, 0.0 if s[3] == "hearts" else rot, col, Color(0, 0, 0, 0))
