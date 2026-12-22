extends Node2D
## «Липкая бомба»: прилипла к танку или стене и тикает. У всех только рисуется, взрывает хост (main._host_bombs).

const FUSE := 1.0

var game: Node
var owner_id := 0
var stuck_to := 0            # танк, к которому прилипла (0 — стена)
var offset := Vector2.ZERO   # место на корпусе в его системе координат
var mover := -1              # движущаяся стена, на которой едет (offset — от её центра)
var damage := 0.0            # считает хост
var color := Color.WHITE
var age := 0.0


func _physics_process(delta: float) -> void:
	age += delta
	var t: Variant = game.tanks.get(stuck_to)
	if t != null and is_instance_valid(t) and not t.dead:
		position = t.position + offset.rotated(t.rotation)
	elif mover >= 0 and mover < game.live.movers.size():
		position = game.live.movers[mover]["pos"] + offset
	if age > FUSE + 1.5:
		queue_free()   # команда хоста не пришла (например, раунд закончился)
	queue_redraw()


func _draw() -> void:
	var k := clampf(age / FUSE, 0.0, 1.0)
	var blink := int(age * lerpf(6.0, 24.0, k)) % 2 == 0
	draw_arc(Vector2.ZERO, lerpf(26.0, 9.0, k), 0, TAU, 20, Color(1, 0.35, 0.2, 0.8), 2.0)   # сжимается к моменту взрыва
	draw_circle(Vector2.ZERO, 7.5, Color(0.08, 0.06, 0.06))
	draw_circle(Vector2.ZERO, 5.5, color.darkened(0.25))
	draw_circle(Vector2.ZERO, 3.0, Color(1, 0.9, 0.5) if blink else Color(0.5, 0.1, 0.05))
