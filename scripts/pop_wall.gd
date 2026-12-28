extends Control
## Стена стиля «Сочная»: крупные каменные блоки со скосом и мягкой тенью. Цвет камня зависит от земли раунда,
## поэтому картинка выбирается при рисовании, а не при постройке. Всё с одного листа — один вызов видеокарты.

const BLOCK := 64.0
const MARGIN := 27.0        # поля картинки блока в её точках (9 игровых)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Art.ground_changed.connect(queue_redraw)


func _draw() -> void:
	var wall: AtlasTexture = Art.tex(Art.land("wall_block"))
	var sh: AtlasTexture = Art.tex("wall_shadow")
	if wall == null or sh == null:
		return
	_nine(sh, Rect2(Vector2(5, 7), size).grow(8.0), 20.0, 20.0, Color(Art.POP_SHADE, 0.42))
	var nx := maxi(1, int(round(size.x / BLOCK)))
	var ny := maxi(1, int(round(size.y / BLOCK)))
	var cell := Vector2(size.x / nx, size.y / ny)
	var k := minf(1.0, minf(cell.x, cell.y) / 30.0)   # тонкие блоки — тоньше и скос
	for x in nx:
		for y in ny:
			_nine(wall, Rect2(Vector2(x, y) * cell, cell), MARGIN, 9.0 * k, Color.WHITE)
	# мох, песок или снег на части блоков; место зависит только от самой стены
	var rg := RandomNumberGenerator.new()
	rg.seed = hash(global_position.round())
	for x in nx:
		for y in ny:
			var pick := rg.randi() % 5
			if pick < 3:
				var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * cell
				var corner: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)][pick]
				Art.draw_part(self, "wall_cap%d_%d" % [Art.ground + 1, 1 + rg.randi() % 2], c + corner * (cell / 2.0 - Vector2(9, 8) * k), 0.0, k * minf(1.4, minf(cell.x, cell.y) / 36.0), Color.WHITE, 0.0, false)


## Прямоугольник из девяти частей: углы не тянутся. m — поле в точках картинки, d — на экране.
func _nine(t: AtlasTexture, r: Rect2, m: float, d: float, c: Color) -> void:
	var q := t.region
	d = minf(d, minf(r.size.x, r.size.y) / 2.0)
	var sx := [q.position.x, q.position.x + m, q.end.x - m, q.end.x]
	var sy := [q.position.y, q.position.y + m, q.end.y - m, q.end.y]
	var dx := [r.position.x, r.position.x + d, r.end.x - d, r.end.x]
	var dy := [r.position.y, r.position.y + d, r.end.y - d, r.end.y]
	for i in 3:
		for j in 3:
			var w: float = dx[i + 1] - dx[i]
			var h: float = dy[j + 1] - dy[j]
			if w > 0.0 and h > 0.0:
				draw_texture_rect_region(t.atlas, Rect2(dx[i], dy[j], w, h), Rect2(sx[i], sy[j], sx[i + 1] - sx[i], sy[j + 1] - sy[j]), c)
