extends RefCounted
## Боссы в «простой» графике: фигуры без картинок. Координаты — как у обычного танка (корпус около 40×38), нос вправо.

const DARK := Color("2a2730")
const STEEL := Color("9aa0b4")
const YEL := Color("ffc83d")
const CYAN := Color("8fe3ff")


static func has(kind: String) -> bool:
	return kind in ["brute", "hive", "fortress", "dozer", "drill", "tesla", "pylon", "twin_a", "twin_b", "mirage"]


static func _poly(ci: CanvasItem, pts: Array, c: Color, edge := 1.5) -> void:
	var p := PackedVector2Array(pts)
	ci.draw_colored_polygon(p, c)
	if edge > 0.0:
		p.append(p[0])
		ci.draw_polyline(p, c.darkened(0.5), edge)


static func _ngon(ci: CanvasItem, n: int, r: float, c: Color, rot := 0.0) -> void:
	var a: Array = []
	for i in n:
		a.append(Vector2.RIGHT.rotated(rot + TAU * i / n) * r)
	_poly(ci, a, c)


static func _treads(ci: CanvasItem, c: Color, x: float, w: float) -> void:
	for y in [-22.0, 12.0]:
		ci.draw_rect(Rect2(x, y, w, 10), c.darkened(0.65))
		for i in int(w / 7.0):
			ci.draw_line(Vector2(x + 4 + i * 7, y), Vector2(x + 4 + i * 7, y + 10), c.darkened(0.85), 1.5)


## xf — место и размер танка, tur — угол башни относительно корпуса, phase — фаза босса.
static func draw(ci: CanvasItem, kind: String, col: Color, tur: float, phase: int, shadow: bool, xf: Transform2D, frame_rot: float) -> void:
	var k := xf.get_scale().x
	if shadow:   # по тени отличают настоящий «Мираж», поэтому она есть и здесь
		ci.draw_set_transform(Vector2(5, 6).rotated(-frame_rot) * k, 0.0, Vector2(k, k))
		ci.draw_circle(Vector2.ZERO, 24.0, Color(0, 0, 0, 0.35))
	ci.draw_set_transform_matrix(xf)
	match kind:
		"dozer":
			_treads(ci, col, -24, 44)
			_poly(ci, [Vector2(-22, -13), Vector2(14, -13), Vector2(18, 0), Vector2(14, 13), Vector2(-22, 13)], col)
			if phase < 2:
				for s in [-17.0, 17.0]:
					ci.draw_line(Vector2(4, s), Vector2(28, s), DARK, 4.0)
				_poly(ci, [Vector2(25, -28), Vector2(32, -28), Vector2(38, 0), Vector2(32, 28), Vector2(25, 28), Vector2(30, 0)], YEL)
				for y in [-20.0, -8.0, 4.0, 16.0]:
					ci.draw_line(Vector2(29, y - 2), Vector2(35, y + 5), DARK, 3.5)
		"drill":
			_treads(ci, col, -24, 40)
			_poly(ci, [Vector2(-23, -13), Vector2(12, -13), Vector2(12, 13), Vector2(-23, 13)], col)
			_poly(ci, [Vector2(14, -14), Vector2(46, 0), Vector2(14, 14)], STEEL)
			for i in 3:
				ci.draw_line(Vector2(20 + i * 7, -10 + i * 3), Vector2(24 + i * 7, 8 - i * 3), DARK, 2.5)
		"tesla":
			_ngon(ci, 8, 24.0, col, PI / 8.0)
			ci.draw_arc(Vector2.ZERO, 16.0, 0, TAU, 32, Color("e8853a"), 5.0)
		"pylon":
			_ngon(ci, 6, 18.0, DARK)
			_ngon(ci, 6, 14.0, col)
		"twin_a", "twin_b":
			_treads(ci, col, -22, 40)
			_poly(ci, [Vector2(-21, -12), Vector2(10, -13), Vector2(20, 0), Vector2(10, 13), Vector2(-21, 12)], col)
			for x in ([-15.0] if kind == "twin_a" else [-18.0, -12.0]):
				ci.draw_line(Vector2(x, -8), Vector2(x, 8), Color.WHITE, 2.5)
			if kind == "twin_a":
				for y in [-10.0, 0.0, 10.0]:
					_poly(ci, [Vector2(16, y - 4), Vector2(27, y), Vector2(16, y + 4)], Color.WHITE)
		"mirage":
			_poly(ci, [Vector2(-25, -7), Vector2(-8, -19), Vector2(8, -15), Vector2(31, 0), Vector2(8, 15), Vector2(-8, 19), Vector2(-25, 7)], DARK)
			_poly(ci, [Vector2(-20, -5), Vector2(-7, -14), Vector2(6, -11), Vector2(24, 0), Vector2(6, 11), Vector2(-7, 14), Vector2(-20, 5)], col)
		"hive":
			_treads(ci, col, -24, 46)
			_ngon(ci, 6, 20.0, col)
			for i in 6:
				ci.draw_circle(Vector2.RIGHT.rotated(TAU * i / 6.0 + 0.5) * 13.0, 3.5, YEL)
		"fortress":
			_treads(ci, col, -25, 50)
			_poly(ci, [Vector2(-22, -17), Vector2(22, -17), Vector2(22, 17), Vector2(-22, 17)], col)
			for c in [Vector2(-18, -13), Vector2(18, -13), Vector2(-18, 13), Vector2(18, 13)]:
				ci.draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), col.lightened(0.35))
		_:
			_treads(ci, col, -24, 48)
			_poly(ci, [Vector2(-22, -14), Vector2(16, -14), Vector2(24, 0), Vector2(16, 14), Vector2(-22, 14)], col)
			_poly(ci, [Vector2(16, -20), Vector2(27, -7), Vector2(27, 7), Vector2(16, 20)], STEEL)
	# башня
	ci.draw_set_transform_matrix(xf * Transform2D(tur, Vector2.ZERO))
	var guns: Array = {"dozer": [-4, 4], "drill": [0], "twin_a": [-5, 5], "mirage": [-3.5, 3.5], "brute": [-6, 6]}.get(kind, [0])
	var glen: float = {"twin_b": 42.0, "fortress": 38.0, "drill": 20.0, "twin_a": 24.0, "dozer": 24.0}.get(kind, 28.0)
	if kind == "tesla" or kind == "pylon":
		for i in 3:
			var d := Vector2.RIGHT.rotated(TAU * i / 3.0) * (19.0 if kind == "tesla" else 12.0)
			ci.draw_line(Vector2.ZERO, d, STEEL, 4.0)
			ci.draw_circle(d, 3.5, CYAN)
		ci.draw_circle(Vector2.ZERO, 9.0 if kind == "tesla" else 6.0, Color("4aa3ff"))
		ci.draw_circle(Vector2.ZERO, 4.0, Color.WHITE)
		return
	for y in guns:
		ci.draw_line(Vector2(4, y), Vector2(glen, y), DARK, 11.0 if kind == "fortress" else 7.0)
		ci.draw_line(Vector2(4, y), Vector2(glen - 1.0, y), STEEL, 7.0 if kind == "fortress" else 4.0)
	ci.draw_circle(Vector2.ZERO, 11.5, DARK)
	ci.draw_circle(Vector2.ZERO, 10.0, col.lightened(0.25))
	ci.draw_circle(Vector2.ZERO, 4.0, {"dozer": YEL, "mirage": Color("58e0a0"), "hive": YEL, "twin_b": CYAN}.get(kind, Color("ff5a5a")))
