extends Node2D
## Следы гусениц: отрезки, которые медленно тают.

const MAX := 1600
const LIFE := 12.0

var segs: Array = []  # [a, b, born]
var time := 0.0
var game: Node
var _skip := 0


func add(a: Vector2, b: Vector2) -> void:
	segs.append([a, b, time])
	if segs.size() > MAX:
		segs.pop_front()


func _process(delta: float) -> void:
	time += delta
	while segs.size() > 0 and time - segs[0][2] > LIFE:
		segs.pop_front()
	_skip = (_skip + 1) % 3   # следы тают 12 с: каждый третий кадр глазу хватает
	if _skip == 0:
		queue_redraw()


func _draw() -> void:
	var view: Rect2 = game.view
	for s in segs:
		if not view.has_point(s[0]):
			continue
		var a: float = 0.13 * (1.0 - (time - float(s[2])) / LIFE)
		draw_line(s[0], s[1], Color(0, 0, 0, a * 2.0), 6.0)
