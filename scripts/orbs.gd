extends Node2D
## Все орбы энергии рисуются одним узлом.

var orbs: Dictionary = {}  # id -> [Vector2, value]
var crates: Dictionary = {}  # id -> [Vector2, type]
var t := 0.0
var arena: Node
var _view := Rect2()


## Рисуем только то, что на экране: на большой карте это десятая часть орбов.
func _seen(p: Vector2) -> bool:
	return arena == null or _view.has_point(p)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	if arena:
		_view = arena.game.view.grow(-110.0)
	if arena:
		for id in arena.meteors:
			var m: Array = arena.meteors[id]
			var k: float = 1.0 - m[1] / arena.METEOR_DELAY
			draw_circle(m[0], arena.METEOR_RADIUS, Color(1, 0.3, 0.1, 0.10 + 0.15 * k))
			draw_arc(m[0], arena.METEOR_RADIUS * (1.0 - k * 0.9), 0, TAU, 32, Color(1, 0.5, 0.2, 0.9), 2.0)
			draw_arc(m[0], arena.METEOR_RADIUS, 0, TAU, 32, Color(1, 0.4, 0.1, 0.6), 2.0)
		if arena.zone_active:
			var r: float = arena.zone_radius()
			draw_arc(arena.zone_center, r, 0, TAU, 128, Color(0.6, 0.3, 1.0, 0.9), 5.0)
			# затемнение снаружи: толстое кольцо
			draw_arc(arena.zone_center, r + 1500.0, 0, TAU, 128, Color(0.35, 0.1, 0.6, 0.28), 3000.0)
	if arena and arena.submode == "siege":
		_draw_coins()
		return
	if Art.enabled():
		_draw_sprites()
		return
	for id in orbs:
		var o: Array = orbs[id]
		if not _seen(o[0]):
			continue
		var p: Vector2 = o[0]
		var v: int = o[1]
		var r := 4.0 + v * 1.5
		var pulse := 1.0 + 0.15 * sin(t * 4.0 + float(id))
		var c := Color("ffd84a") if v <= 1 else Color("ff5ad1")
		c.a = 0.25
		draw_circle(p, r * 2.0 * pulse, c)
		c.a = 1.0
		draw_circle(p, r, c)
	for id in crates:
		var p: Vector2 = crates[id][0]
		var heal: bool = crates[id][1] == "repair"
		var c := Color("7ee081") if heal else Color("ff9a3d")
		var bob := sin(t * 3.0 + float(id)) * 2.0
		var r := Rect2(p + Vector2(-11, -11 + bob), Vector2(22, 22))
		draw_rect(r.grow(4), Color(c, 0.25))
		draw_rect(r, c.darkened(0.4))
		draw_rect(r, c, false, 2.0)
		if heal:
			draw_rect(Rect2(p + Vector2(-2, -7 + bob), Vector2(4, 14)), Color.WHITE)
			draw_rect(Rect2(p + Vector2(-7, -2 + bob), Vector2(14, 4)), Color.WHITE)
		else:
			draw_colored_polygon(PackedVector2Array([p + Vector2(2, -8 + bob), p + Vector2(-5, 1 + bob), p + Vector2(0, 1 + bob), p + Vector2(-2, 8 + bob), p + Vector2(5, -1 + bob), p + Vector2(0, -1 + bob)]), Color.WHITE)


func _draw_sprites() -> void:
	# орбов на экране около сотни: части спрайтов ищем один раз, а сначала все свечения, потом все орбы —
	# так видеокарта рисует их одной командой на картинку
	var seen: Array = []
	for id in orbs:
		var o: Array = orbs[id]
		if _seen(o[0]):
			seen.append([o[0], o[1] > 1, 1.0 + 0.12 * sin(t * 4.0 + float(id))])
	var glow := Art.tex("glow")
	if glow:
		var gs := glow.get_size() * Art.scale_of("glow") * 0.45
		var gp: Vector2 = Art.pivot("glow") * Art.scale_of("glow") * 0.45
		for o in seen:
			draw_texture_rect(glow, Rect2(o[0] - gp * o[2], gs * o[2]), false, Color(1.0, 0.353, 0.82, 0.35) if o[1] else Color(1.0, 0.847, 0.29, 0.35))
	for big in [false, true]:
		var part := "orb_big" if big else "orb_small"
		var tx := Art.tex(part)
		if tx == null:
			continue
		var sz := tx.get_size() * Art.scale_of(part)
		var pv: Vector2 = Art.pivot(part) * Art.scale_of(part)
		for o in seen:
			if o[1] == big:
				draw_texture_rect(tx, Rect2(o[0] - pv * o[2], sz * o[2]), false)
	for id in crates:
		var p: Vector2 = crates[id][0] + Vector2(0, sin(t * 3.0 + float(id)) * 2.0)
		var heal: bool = crates[id][1] == "repair"
		var gc2 := Color("7ee081") if heal else Color("ff9a3d")
		gc2.a = 0.4
		Art.draw_part(self, "glow", p, 0.0, 0.7, Color.WHITE, 0.0, false, gc2)
		Art.draw_part(self, "crate_repair" if heal else "crate_overdrive", p, 0.0, 1.0, Color.WHITE, 0.0)


## «Штурм»: монеты вместо энергии — вращаются (сжимаются по ширине).
func _draw_coins() -> void:
	if Art.enabled() and Art.has_part("coin"):
		for id in orbs:
			var cp: Vector2 = orbs[id][0]
			if not _seen(cp):
				continue
			draw_circle(cp, 12.0, Color(1, 0.85, 0.3, 0.15))
			Art.draw_frame(self, "coin", cp, 0.0, 1.0, int(t * 10.0 + float(id)))
		return
	for id in orbs:
		var p: Vector2 = orbs[id][0]
		if not _seen(p):
			continue
		var sx := absf(cos(t * 3.0 + float(id) * 0.7)) * 0.85 + 0.15
		draw_circle(p, 13.0, Color(1, 0.85, 0.3, 0.18))
		draw_set_transform(p, 0.0, Vector2(sx, 1.0))
		draw_circle(Vector2.ZERO, 8.0, Color("e0a82e"))
		draw_circle(Vector2.ZERO, 6.0, Color("ffd84a"))
		draw_rect(Rect2(-1.5, -4, 3, 8), Color("c48a1a"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
