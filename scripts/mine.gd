extends Node2D
## Мина способности «Мина»: взводится 0.6 с, срабатывает от врага рядом (проверяет хост).

var owner_id := 0
var color := Color.WHITE
var age := 0.0   # игровое время с момента установки


func _ready() -> void:
	z_index = -1


func is_armed() -> bool:
	return age > 0.6


func _process(delta: float) -> void:
	age += delta
	queue_redraw()


func _draw() -> void:
	var blink := is_armed() and int(Time.get_ticks_msec() / 300) % 2 == 0
	draw_circle(Vector2.ZERO, 10.0, Color(0.15, 0.15, 0.15))
	draw_circle(Vector2.ZERO, 10.0, color.darkened(0.2), false, 2.5)
	draw_circle(Vector2.ZERO, 3.5, Color(1, 0.2, 0.15) if blink else Color(0.4, 0.1, 0.1))
