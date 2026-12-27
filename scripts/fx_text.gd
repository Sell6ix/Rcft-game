extends Node2D
## Всплывающая цифра урона.

const WIDTH := 200.0   # с запасом: слова длиннее цифр и не должны обрезаться

var text := ""
var color := Color.WHITE
var t := 0.0


func _process(delta: float) -> void:
	t += delta
	position.y -= 40.0 * delta
	if t > 0.8:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var c := color
	c.a = 1.0 - t / 0.8
	draw_string_outline(ThemeDB.fallback_font, Vector2(-WIDTH / 2, 0), text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, 18, 4, Color(0, 0, 0, c.a))
	draw_string(ThemeDB.fallback_font, Vector2(-WIDTH / 2, 0), text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, 18, c)
