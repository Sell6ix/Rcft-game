extends Control
## Красные стрелки у края экрана: где враги, которых не видно. «Оборона» и «Поход» — там, где люди вместе
## против врагов: без стрелок после каждой волны приходилось искать последнего по всей карте.

const INSET := Vector2(46, 64)   # отступ от края: под надписями и кнопками стрелок быть не должно
const MAX := 6                   # только ближайшие, иначе у «Роя» весь край красный

var game: Node


func _process(_delta: float) -> void:
	visible = game.mode == "arena" and game.arena.active and game.arena.pve() and game.phase == game.Phase.FIGHT and not game.card_screen_open()
	if visible:
		queue_redraw()


## Враги за краем экрана, ближние первыми: [где на экране, расстояние, босс ли].
func hidden_foes() -> Array:
	var out: Array = []
	var to_me: Transform2D = get_global_transform_with_canvas().affine_inverse() * game.get_viewport().get_canvas_transform()
	var view := Rect2(Vector2.ZERO, size).grow(-6.0)
	var my_team: int = game.teams.get(multiplayer.get_unique_id(), 0)
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead or game.teams.get(id, -1) == my_team or game.arena.boss.hidden(id):
			continue
		var p: Vector2 = to_me * t.position
		if not view.has_point(p):
			out.append([p, p.distance_to(size / 2.0), game.arena.bosses.has(id)])
	out.sort_custom(func(a, b) -> bool: return a[1] < b[1])
	return out.slice(0, MAX)


## Где у края рисовать стрелку на врага, который на экране был бы в точке p.
func spot(p: Vector2) -> Vector2:
	var c := size / 2.0
	var half := c - INSET
	var d := p - c
	var k: float = minf(half.x / maxf(absf(d.x), 0.01), half.y / maxf(absf(d.y), 0.01))
	var tip: Vector2 = c + d * k
	var map: Rect2 = game.minimap.get_rect().grow(16.0) if game.minimap.visible else Rect2()
	if map.has_point(tip):   # под миникартой не видно: сдвинуть вдоль края
		if absf(d.x) * half.y > absf(d.y) * half.x:
			tip.y = map.end.y
		else:
			tip.x = map.end.x
	if game.touch != null:   # телефон: из-под стиков и кнопок — ближе к центру экрана
		for i in 60:
			if not game.touch.covers(tip):
				break
			tip = tip.lerp(c, 0.04)
	return tip


func _draw() -> void:
	var c := size / 2.0
	var taken: Array = []
	for f in hidden_foes():
		var d: Vector2 = f[0] - c
		var dir := d.normalized()
		var r := 19.0 if f[2] else 12.0
		var tip := spot(f[0])
		if taken.any(func(q) -> bool: return q.distance_to(tip) < 26.0):
			continue   # несколько врагов в одной стороне — хватит одной стрелки
		taken.append(tip)
		var side := dir.orthogonal() * r * 0.8
		var pts := PackedVector2Array([tip + dir * r, tip - dir * r * 0.7 + side, tip - dir * r * 0.25, tip - dir * r * 0.7 - side])
		var a := clampf(1.25 - f[1] / 2600.0, 0.55, 1.0)   # далёкие бледнее
		draw_colored_polygon(pts, Color(Color("ff9d3b") if f[2] else Color("ff4f45"), a))
		pts.append(pts[0])
		draw_polyline(pts, Color(0, 0, 0, 0.75 * a), 2.0, true)
