extends Node2D
## Мяч «Танкового футбола»: рисунок катится по-настоящему (поворот шара — football._rot).
## В пиксельном стиле мяч собирается из крупных пикселей, в остальных — гладкий с толстым контуром.

const PX := 26              # пикселей в поперечнике пиксельного мяча
var football: Node2D
var _spots: Array = []      # 12 центров чёрных пятиугольников на шаре
var _img: Image
var _tex: ImageTexture


func _ready() -> void:
	var g := (1.0 + sqrt(5.0)) / 2.0
	for a in [-1.0, 1.0]:
		for b in [-g, g]:
			_spots.append(Vector3(0, a, b).normalized())
			_spots.append(Vector3(a, b, 0).normalized())
			_spots.append(Vector3(b, 0, a).normalized())
	_img = Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)


func _draw() -> void:
	if football == null or not football.on:
		return
	var r: float = football.BR
	draw_circle(Vector2(6, 8), r, Color(0, 0, 0, 0.35))
	if Art.style == "pixel":
		_draw_pixel(r)
		return
	draw_circle(Vector2.ZERO, r + 1.0, Color("14181f"))
	draw_circle(Vector2.ZERO, r - 2.0, Color("f3f3ee"))
	var rot: Basis = football._rot
	for s in _spots:
		var v: Vector3 = rot * s
		if v.z < -0.25:
			continue
		# пятиугольник на поверхности шара; края за горизонтом прижимаются к контуру
		var u := (rot * (Vector3.UP if absf(s.y) < 0.9 else Vector3.RIGHT)).cross(v).normalized()
		var w := v.cross(u)
		var pts := PackedVector2Array()
		for k in 5:
			var a := TAU * k / 5.0
			var p: Vector3 = (v + (u * cos(a) + w * sin(a)) * 0.38).normalized()
			var q := Vector2(p.x, p.y)
			if p.z < 0.0 and q.length() > 0.01:
				q = q.normalized()
			pts.append(q * (r - 2.0))
		if _area(pts) > 6.0 and not Geometry2D.triangulate_polygon(pts).is_empty():
			draw_colored_polygon(pts, Color("2b303a"))
	# объём: тень снизу справа и блик сверху слева
	draw_arc(Vector2.ZERO, r - 6.0, -0.5, 2.1, 20, Color(0, 0, 0, 0.16), 8.0)
	draw_circle(Vector2(-r * 0.36, -r * 0.4), r * 0.2, Color(1, 1, 1, 0.75))
	draw_arc(Vector2.ZERO, r - 0.5, 0, TAU, 40, Color("14181f"), 3.5)


func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return absf(s) / 2.0


func _draw_pixel(r: float) -> void:
	var inv: Basis = football._rot.inverse()
	var half := PX / 2.0
	for y in PX:
		for x in PX:
			var q := Vector2(x + 0.5 - half, y + 0.5 - half) / half
			var l := q.length()
			if l > 1.0:
				_img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			if l > 0.88:
				_img.set_pixel(x, y, Color("14181f"))
				continue
			var p := inv * Vector3(q.x, q.y, sqrt(1.0 - l * l))
			var c := Color("f3f3ee")
			var shade := q.x + q.y
			if shade > 0.55:
				c = Color("bfc3cb")
			for s in _spots:
				if p.dot(s) > 0.93:
					c = Color("2b303a") if shade <= 0.55 else Color("1b1f27")
					break
			if q.distance_to(Vector2(-0.38, -0.42)) < 0.17:
				c = Color.WHITE
			_img.set_pixel(x, y, c)
	_tex.update(_img)
	draw_texture_rect(_tex, Rect2(-r, -r, r * 2.0, r * 2.0), false)
