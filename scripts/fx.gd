extends Node2D
## Простой эффект: расширяющееся кольцо / вспышка.

var radius := 20.0
var color := Color.WHITE
var duration := 0.3
var t := 0.0
var filled := false
var anim := ""      # fx_explosion | fx_spark | fx_muzzle | fx_smoke (спрайтовый стиль)
var rot := 0.0
var anim_k := 1.0


func _process(delta: float) -> void:
	t += delta
	if t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := t / duration
	if anim != "" and Art.enabled():
		var a := 1.0 if k < 0.6 else 1.0 - (k - 0.6) / 0.4
		if anim == "fx_explosion" and not Profile.fx_low:
			# вспышка освещает землю, по ней расходится волна
			Art.draw_light(self, Vector2.ZERO, radius * 2.8, Color(1.0, 0.62, 0.3, (0.75 if Art.style == "neon" else 0.55) * (1.0 - k) * (1.0 - k)))
			draw_arc(Vector2.ZERO, radius * (0.5 + 1.3 * k), 0, TAU, 40, Color(1.0, 0.9, 0.7, 0.55 * (1.0 - k)), maxf(1.0, 5.0 * (1.0 - k)))
		Art.draw_anim(self, anim, Vector2.ZERO, rot, anim_k, k, Color(1, 1, 1, a))
		return
	var c := color
	c.a = 1.0 - k
	if filled:
		draw_circle(Vector2.ZERO, radius * (0.4 + 0.6 * k), c)
	else:
		draw_arc(Vector2.ZERO, radius * (0.3 + 0.7 * k), 0, TAU, 24, c, 3.0)
