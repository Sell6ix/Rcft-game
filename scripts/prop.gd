extends StaticBody2D
## Разрушаемый объект: ящик-укрытие или взрывоопасная бочка.

const BOX_SIZE := 38.0
const BARREL_R := 15.0

var game: Node
var prop_id := 0
var kind := "box"   # box | barrel | brick
var bsize := Vector2.ZERO   # размер блока стены
var hp := 60.0
var max_hp := 60.0
var _hit_flash := 0.0
var team_tint := Color(0, 0, 0, 0)   # «Штурм»: постройка команды — цветная полоса


func setup(p_game: Node, id: int, p_kind: String, pos: Vector2, rot: float) -> void:
	game = p_game
	prop_id = id
	kind = p_kind
	position = pos
	rotation = rot
	max_hp = 70.0 if kind == "box" else 25.0
	hp = max_hp
	name = "Prop_%d" % id


## «Стена»: временное укрытие, повёрнутое поперёк прицела; снаряды от него отскакивают.
const WALL_SIZE := Vector2(16, 110)


func setup_wall(p_game: Node, id: int, pos: Vector2, rot: float, col: Color) -> void:
	game = p_game
	prop_id = id
	kind = "wall"
	bsize = WALL_SIZE
	position = pos
	rotation = rot
	shape_col = col
	max_hp = 220.0
	hp = max_hp
	name = "Prop_%d" % id


func setup_brick(p_game: Node, id: int, r: Rect2) -> void:
	game = p_game
	prop_id = id
	kind = "brick"
	bsize = r.size
	position = r.get_center()
	max_hp = 110.0
	hp = max_hp
	name = "Prop_%d" % id


## «Полигон»: фигура-мишень (tri | sq | pent | gem).
var shape_spin := 0.0
var shape_r := 0.0
var shape_n := 3
var shape_col := Color.WHITE


func setup_shape(p_game: Node, id: int, p_kind: String, pos: Vector2, info: Array) -> void:
	game = p_game
	prop_id = id
	kind = p_kind
	position = pos
	max_hp = float(info[0])
	hp = max_hp
	shape_col = info[2]
	shape_n = int(info[3])
	shape_r = float(info[4])
	shape_spin = randf() * TAU
	name = "Prop_%d" % id


func is_shape() -> bool:
	return shape_r > 0.0


var wall_layer_bits := 1  # «Штурм»: стены команды — на своём слое (свои проезжают насквозь)


func _ready() -> void:
	collision_layer = wall_layer_bits
	collision_mask = 0
	var cs := CollisionShape2D.new()
	if shape_r > 0.0:
		var sc := CircleShape2D.new()
		sc.radius = shape_r * 0.85
		cs.shape = sc
	elif kind == "brick":
		var rb := RectangleShape2D.new()
		rb.size = bsize
		cs.shape = rb
		if Art.enabled():
			var w: Control = Art.make_wall(Rect2(Vector2.ZERO, bsize))
			w.position = -bsize / 2
			w.show_behind_parent = true
			add_child(w)
	elif kind == "wall":
		var rw := RectangleShape2D.new()
		rw.size = bsize
		cs.shape = rw
	elif kind == "box":
		var r := RectangleShape2D.new()
		r.size = Vector2.ONE * BOX_SIZE
		cs.shape = r
	else:
		var c := CircleShape2D.new()
		c.radius = BARREL_R
		cs.shape = c
	add_child(cs)


func set_hp(v: float) -> void:
	hp = v
	_hit_flash = 0.08
	queue_redraw()


func _process(delta: float) -> void:
	if shape_r > 0.0 and game.view.has_point(position):   # фигур на карте сотни, на экране — единицы
		shape_spin += delta * (0.5 if shape_n <= 4 else 0.25)
		queue_redraw()
	if _hit_flash > 0.0:
		_hit_flash -= delta
		queue_redraw()


func _draw() -> void:
	var dmg := 1.0 - hp / max_hp
	if shape_r > 0.0:
		_draw_shape(dmg)
		return
	if kind == "brick":
		_draw_brick(dmg)
		return
	if kind == "wall":
		_draw_temp_wall(dmg)
		return
	if Art.enabled():
		var mod := Color(1.5, 1.5, 1.5) if _hit_flash > 0.0 else Color.WHITE.lerp(Color(0.6, 0.55, 0.5), dmg * 0.6)
		if kind == "box":
			Art.draw_fit(self, "crate_wood", Vector2.ZERO, 0.0, BOX_SIZE, rotation, mod)
		else:
			Art.draw_fit(self, "barrel", Vector2.ZERO, 0.0, BARREL_R * 2.0, rotation, mod)
		return
	if kind == "box":
		var h := BOX_SIZE / 2.0
		var base := Color("8a5a2b").lerp(Color("4a3018"), dmg * 0.6)
		if _hit_flash > 0.0:
			base = base.lightened(0.5)
		draw_rect(Rect2(-h, -h, BOX_SIZE, BOX_SIZE), base)
		draw_rect(Rect2(-h, -h, BOX_SIZE, BOX_SIZE), base.darkened(0.45), false, 3.0)
		draw_line(Vector2(-h, -h), Vector2(h, h), base.darkened(0.35), 3.0)
		draw_line(Vector2(-h, h), Vector2(h, -h), base.darkened(0.35), 3.0)
		if dmg > 0.35:
			draw_line(Vector2(-h + 4, -4), Vector2(2, 6), Color(0, 0, 0, 0.5), 2.0)
		if dmg > 0.65:
			draw_line(Vector2(4, -h + 3), Vector2(h - 6, 4), Color(0, 0, 0, 0.5), 2.0)
	else:
		var base := Color("c0392b") if _hit_flash <= 0.0 else Color("ff8a6a")
		draw_circle(Vector2.ZERO, BARREL_R, base.darkened(0.35))
		draw_circle(Vector2.ZERO, BARREL_R - 3.0, base)
		draw_arc(Vector2.ZERO, BARREL_R - 7.0, 0, TAU, 20, base.darkened(0.3), 2.0)
		# значок опасности
		draw_colored_polygon(PackedVector2Array([Vector2(0, -6), Vector2(6, 5), Vector2(-6, 5)]), Color("ffd84a"))
		draw_line(Vector2(0, -2), Vector2(0, 2), Color.BLACK, 1.5)


func _draw_temp_wall(dmg: float) -> void:
	var r := Rect2(-bsize / 2, bsize)
	draw_rect(Rect2(r.position + Vector2(4, 6).rotated(-rotation), r.size), Color(0, 0, 0, 0.3))
	var base := Color("8d8f9a").darkened(dmg * 0.45) if _hit_flash <= 0.0 else Color.WHITE
	draw_rect(r.grow(2), Color(0.09, 0.08, 0.1))
	draw_rect(r, base)
	for i in 4:
		var y := r.position.y + bsize.y * (i + 0.5) / 4.0
		draw_line(Vector2(r.position.x + 1, y + 7), Vector2(r.end.x - 1, y - 7), shape_col, 5.0)
	draw_rect(Rect2(r.position, Vector2(3, bsize.y)), base.lightened(0.35))


## Блок стены: в стиле Art — текстура стены + трещины, в «классике» — кирпичная кладка.
func _draw_brick(dmg: float) -> void:
	var r := Rect2(-bsize / 2, bsize)
	if team_tint.a > 0.0 and Art.enabled() and Art.has_part("siege_wall"):
		# стена «Штурма»: свой спрайт (побитый при HP < 50%), вертикальная — повёрнута
		var part := "siege_wall_damaged" if dmg >= 0.5 else "siege_wall"
		var vert := bsize.y > bsize.x
		Art.draw_part(self, part, Vector2.ZERO, PI / 2.0 if vert else 0.0, 1.0)
		if _hit_flash > 0.0:
			draw_rect(r, Color(1, 1, 1, 0.3))
		draw_rect(r.grow(-1), Color(team_tint, 0.9), false, 2.0)
		return
	if not Art.enabled():
		var base := Color("4a4f5c").lerp(Color("2c2f36"), dmg * 0.5)
		if _hit_flash > 0.0:
			base = base.lightened(0.4)
		draw_rect(r, base)
		var line := base.darkened(0.35)
		var rows := maxi(2, int(bsize.y / 12.0))
		for i in rows:
			var y := r.position.y + bsize.y * i / rows
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), line, 1.0)
			var off := 0.0 if i % 2 == 0 else 9.0
			var x := r.position.x + off
			while x < r.end.x:
				draw_line(Vector2(x, y), Vector2(x, y + bsize.y / rows), line, 1.0)
				x += 18.0
		draw_rect(r, base.darkened(0.5), false, 2.0)
	elif _hit_flash > 0.0:
		draw_rect(r, Color(1, 1, 1, 0.35))
	if team_tint.a > 0.0:
		draw_rect(r, Color(team_tint, 0.16))
		draw_rect(r.grow(-2), Color(team_tint, 0.85), false, 2.0)
	# трещины по мере повреждения
	var c := Color(0, 0, 0, 0.55)
	if dmg > 0.25:
		draw_line(r.position + bsize * Vector2(0.2, 0.1), r.position + bsize * Vector2(0.5, 0.55), c, 2.0)
	if dmg > 0.5:
		draw_line(r.position + bsize * Vector2(0.5, 0.55), r.position + bsize * Vector2(0.85, 0.4), c, 2.0)
		draw_line(r.position + bsize * Vector2(0.5, 0.55), r.position + bsize * Vector2(0.4, 0.95), c, 2.0)
	if dmg > 0.75:
		draw_line(r.position + bsize * Vector2(0.1, 0.7), r.position + bsize * Vector2(0.35, 0.3), c, 2.5)


## Фигура: многоугольник с толстой обводкой и бликом; при уроне темнеет и видна полоска прочности.
func _draw_shape(dmg: float) -> void:
	var pts := PackedVector2Array()
	for i in shape_n:
		var a := shape_spin + TAU * i / shape_n
		pts.append(Vector2(cos(a), sin(a)) * shape_r)
	var col := shape_col.lerp(shape_col.darkened(0.4), dmg * 0.6)
	if _hit_flash > 0.0:
		col = col.lightened(0.5)
	var sh := PackedVector2Array()
	for p in pts:
		sh.append(p + Vector2(4, 6))
	draw_colored_polygon(sh, Color(0, 0, 0, 0.3))
	if Art.style == "neon":
		if game.view.has_point(position):
			Art.draw_light(self, Vector2.ZERO, shape_r * 2.0, Color(shape_col, 0.4))
		draw_colored_polygon(pts, col.darkened(0.72))
		pts.append(pts[0])
		draw_polyline(pts, col, 3.0)
		var core := PackedVector2Array()
		for p in pts:
			core.append(p * 0.55)
		draw_polyline(core, Color(col, 0.6), 1.5)
		_shape_bar(dmg)
		return
	draw_colored_polygon(pts, col)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(p * 0.55 + Vector2(-2, -3))
	draw_colored_polygon(inner, col.lightened(0.18))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, Color(0.1, 0.09, 0.08) if Art.style != "pixel" else col.darkened(0.6), 3.0 if shape_n < 6 else 4.0)
	if kind == "gem":
		draw_circle(Vector2.ZERO, shape_r * 0.25, Color(1, 1, 1, 0.5 + 0.3 * sin(shape_spin * 4.0)))
	_shape_bar(dmg)


func _shape_bar(dmg: float) -> void:
	if dmg > 0.01:
		var w := shape_r * 1.6
		draw_rect(Rect2(-w / 2, shape_r + 6, w, 4), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-w / 2, shape_r + 6, w * (1.0 - dmg), 4), Color(0.4, 1.0, 0.4))
