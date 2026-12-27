extends Node2D
## Анимация победы: танк крутится или танцует, вокруг летят фигурки, сверху опускается корона.
## Только картинка: где танк на самом деле и куда смотрит пушка, она не меняет.

const LookFx := preload("res://scripts/look_fx.gd")
const INK := Color(0.09, 0.075, 0.115)

var kind := "spin"
var color := Color.WHITE
var k := 1.0
var duration := 2.6
var t := 0.0
var tank: Node2D         # за кем следовать; null — стоит на месте (гараж, итоги)
var loop := false
var _next := 0.0


func start(p_kind: String, col: Color, p_k: float) -> void:
	kind = p_kind
	color = col
	k = p_k


## Добавочный поворот корпуса и башни относительно корпуса.
func pose() -> Vector2:
	return pose_at(kind, t)


static func pose_at(p_kind: String, at: float) -> Vector2:
	match p_kind:
		"spin":
			var u := clampf(at / 1.8, 0.0, 1.0)
			return Vector2(TAU * 2.0 * u * u * (3.0 - 2.0 * u), 0.0)
		"dance":
			var a := clampf(at * 3.0, 0.0, 1.0) * clampf((2.4 - at) * 3.0, 0.0, 1.0)
			return Vector2(sin(at * 9.0) * 0.35, sin(at * 18.0) * 0.5) * a
	return Vector2.ZERO


func _process(delta: float) -> void:
	t += delta
	if is_instance_valid(tank):
		position = tank.position
		if tank.dead:
			queue_free()
	if t >= duration:
		if not loop:
			queue_free()
			return
		t = 0.0
		_next = 0.0
	if kind in ["firework", "confetti", "hearts", "coins"] and t >= _next and t < 1.6 and not Profile.fx_low:
		_next = t + (0.35 if kind == "firework" else 0.5)
		var fx: Node2D = LookFx.new()
		fx.start(kind, color, true, 0.0, k * (0.6 if kind == "firework" else 0.8))
		fx.position = Vector2.from_angle(randf() * TAU) * (randf_range(30.0, 60.0) if kind == "firework" else 8.0) * k
		add_child(fx)
	if kind == "king":
		queue_redraw()


func _draw() -> void:
	if kind != "king":
		return
	var u := clampf(t / 0.6, 0.0, 1.0)
	var fade := clampf(t * 5.0, 0.0, 1.0) * clampf((duration - t) * 4.0, 0.0, 1.0)
	var bounce := 1.0 - absf(cos(u * PI * 1.5)) * (1.0 - u)
	var at := Vector2(0, -46.0 - 60.0 * (1.0 - bounce)) * k
	for i in 8:
		var d := Vector2.from_angle(i * TAU / 8.0 + t * 1.2)
		draw_line(at + d * 20.0 * k, at + d * (27.0 + 4.0 * sin(t * 8.0 + i)) * k, Color(1.0, 0.88, 0.4, fade * u), 2.5 * k)
	var pts := PackedVector2Array()
	for v in [Vector2(-14, 8), Vector2(-16, -7), Vector2(-7, 0), Vector2(0, -12), Vector2(7, 0), Vector2(16, -7), Vector2(14, 8)]:
		pts.append(at + v * k)
	draw_colored_polygon(pts, Color(1.0, 0.78, 0.24, fade))
	draw_rect(Rect2(at + Vector2(-14, 4) * k, Vector2(28, 4) * k), Color(0.9, 0.6, 0.15, fade))
	pts.append(pts[0])
	draw_polyline(pts, Color(INK, fade), 2.4 * k)
	for v in [Vector2(-8, 6), Vector2(0, 6), Vector2(8, 6)]:
		draw_circle(at + v * k, 1.9 * k, Color(0.88, 0.27, 0.25, fade))
