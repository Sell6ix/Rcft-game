extends ColorRect
## Фон экрана или затемнение под окном. В новых стилях полный экран — не тёмная плёнка, а своя «бумага»:
## «Сочная» — вечернее небо в крупных пятнах, «Комикс» — лучи и растр, «Настольная» — столешница под лампой.

const FULL := 0.8           # плотнее этого — полный экран, а не затемнение под окном

var dim := 1.0


func _ready() -> void:
	dim = color.a
	Art.style_changed.connect(_restyle)
	resized.connect(queue_redraw)
	_restyle()


func _restyle() -> void:
	if Art.pop and dim < FULL:
		color = Color(Art.ink, dim)
	elif Art.pop:
		color = {"pop": Color("2b2f63"), "comic": Color("4b27c4"), "table": Color("6d4326")}[Art.style]
	else:
		color = Color(0.03, 0.04, 0.06, dim)
	queue_redraw()


func _draw() -> void:
	if Art.pop and dim >= FULL:
		paint(self, Rect2(Vector2.ZERO, size))


static func paint(ci: CanvasItem, r: Rect2) -> void:
	match Art.style:
		"pop":
			for q in [[0.12, 0.1, 0.5], [0.9, 0.2, 0.42], [0.3, 0.98, 0.55], [0.85, 0.95, 0.5]]:
				ci.draw_circle(r.position + r.size * Vector2(q[0], q[1]), r.size.y * float(q[2]), Color("353b7a"))
			for q in [[0.05, 0.02, 0.26], [0.97, 0.12, 0.22], [0.22, 1.02, 0.3], [0.93, 1.0, 0.28]]:
				ci.draw_circle(r.position + r.size * Vector2(q[0], q[1]), r.size.y * float(q[2]), Color("414993"))
		"comic":
			rays(ci, r, r.get_center(), Color("5a34d8"), 18)
			dots(ci, r, Color(0, 0, 0, 0.16))
		"table":
			Art._tile(ci, "floor_desk", r)
			ci.draw_rect(r, Color(0.1, 0.04, 0.0, 0.28))
			Art.draw_light(ci, r.position + r.size * Vector2(0.45, 0.25), r.size.y, Color(1.0, 0.88, 0.62, 0.2))


static func rays(ci: CanvasItem, r: Rect2, c: Vector2, col: Color, n: int) -> void:
	var far := r.size.length()
	for i in n:
		var a := TAU * i / n
		var tri := PackedVector2Array([c, c + Vector2.from_angle(a) * far, c + Vector2.from_angle(a + PI / n) * far])
		for p in Geometry2D.intersect_polygons(tri, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])):
			ci.draw_colored_polygon(p, col)


## Растр: точки крупнее к нижнему краю.
static func dots(ci: CanvasItem, r: Rect2, col: Color, step := 18.0) -> void:
	var y := r.position.y + r.size.y * 0.45
	var row := 0
	while y < r.end.y:
		var k := (y - r.position.y - r.size.y * 0.45) / (r.size.y * 0.55)
		var x := r.position.x + (step / 2.0 if row % 2 else 0.0) + 4.0
		while x < r.end.x - 4.0:
			Art.draw_dot(ci, Vector2(x, y), 1.0 + 4.6 * k, col)
			x += step
		y += step / 2.0
		row += 1
