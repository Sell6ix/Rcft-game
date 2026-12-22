extends Node2D
## Мина способности «Мина»: взводится 0.6 с, срабатывает от врага рядом (проверяет хост).
## Взведённую мину враг издали почти не видит (лишь бледный след), а вблизи она проступает и мигает.

const ARM_TIME := 0.6
const FLY_TIME := 0.2
const REVEAL := 130.0      # ближе этого враг видит мину ясно; боты замечают чужие мины только отсюда
const FAINT := 0.16        # насколько она видна издали

var game: Node
var owner_id := 0
var color := Color.WHITE
var thrown_from := Vector2.INF   # откуда разлетается ряд (только для отрисовки)
var age := 0.0   # игровое время с момента установки


func is_armed() -> bool:
	return age > ARM_TIME


func _process(delta: float) -> void:
	age += delta
	modulate.a = _visibility()
	queue_redraw()


## Насколько мина видна игроку за этим экраном: своим, погибшим и зрителям — полностью.
func _visibility() -> float:
	if game == null or not is_armed():
		return 1.0
	var me: int = multiplayer.get_unique_id()
	if me == owner_id or game.same_team(me, owner_id):
		return 1.0
	var t: Node2D = game.tanks.get(me)
	if t == null or t.dead:
		return 1.0
	var near := clampf((REVEAL + 25.0 - t.position.distance_to(position)) / 25.0, 0.0, 1.0)
	return maxf(lerpf(FAINT, 1.0, near), 1.0 - (age - ARM_TIME) / 0.4)   # после взвода гаснет плавно


func _draw() -> void:
	var blink := is_armed() and int(Time.get_ticks_msec() / 300) % 2 == 0
	if thrown_from != Vector2.INF and age < FLY_TIME:
		var k := age / FLY_TIME
		draw_set_transform((thrown_from - position) * (1.0 - k), 0.0, Vector2.ONE * (1.0 + 0.7 * sin(PI * k)))
	draw_circle(Vector2.ZERO, 10.0, Color(0.15, 0.15, 0.15))
	draw_circle(Vector2.ZERO, 10.0, color.darkened(0.2), false, 2.5)
	draw_circle(Vector2.ZERO, 3.5, Color(1, 0.2, 0.15) if blink else Color(0.4, 0.1, 0.1))
