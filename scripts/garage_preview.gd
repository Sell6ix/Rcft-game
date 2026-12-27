extends Control
## Живой танк в гараже: крутит башней, а выбранный эффект сразу показывает.

const Tile := preload("res://scripts/garage_tile.gd")
const Look := preload("res://scripts/look.gd")
const LookFx := preload("res://scripts/look_fx.gd")
const LookWin := preload("res://scripts/look_win.gd")
const Pal := preload("res://scripts/look_pal.gd")
const K := 2.7
var t := 0.0
var look := {}           # примерка в магазине; пусто — вид из профиля
var _exhaust := 0.0      # сколько ещё показывать выхлоп
var _rot := 0.0
var _tur := 0.0
var _win: Node2D


func _process(delta: float) -> void:
	t += delta
	_exhaust -= delta
	_rot = -PI / 2 + sin(t * 0.8) * 0.5
	_tur = _rot + sin(t * 1.3) * 0.8
	queue_redraw()


func _look() -> Dictionary:
	return look if not look.is_empty() else {"color": Profile.color, "skin": Profile.skin, "cos": Profile.cos}


func _cos() -> Dictionary:
	return _look()["cos"]


## Показать только что выбранный эффект.
func demo(key: String) -> void:
	if key == "exhaust":
		_exhaust = 1.5
	if key == "win" and _cos()[key] != "std":
		if is_instance_valid(_win):
			_win.queue_free()
		_win = LookWin.new()
		_win.start(_cos()[key], Color(_look()["color"]), 1.7)
		add_child(_win)
		return
	if key not in ["flash", "boom"] or _cos()[key] == "std":
		return
	var fx: Node2D = LookFx.new()
	add_child(fx)
	fx.position = size / 2 + (Vector2.from_angle(_tur) * 40.0 * K if key == "flash" else Vector2.ZERO)
	fx.start(_cos()[key], Color(_look()["color"]), key == "boom", _tur, 1.0 if key == "boom" else 2.0)


func _draw() -> void:
	# пол — тот же, что в бою
	var r := Rect2(Vector2.ZERO, size)
	if Art.enabled():
		Art.draw_floor(self, r)
		draw_rect(r, Color(0, 0, 0, 0.12))
	else:
		draw_rect(r, Color("161a22"))
	if _exhaust > 0.0:
		var c := Look.exhaust_color(_cos()["exhaust"])
		for side in [-14.0, 14.0]:
			for i in 3:
				draw_circle(size / 2 + Vector2(-24.0 - i * 6.0, side).rotated(_rot) * K, (5.0 - i + randf() * 2.0) * K, Color(c, c.a * (1.0 - i * 0.3)))
	var pose := Vector2.ZERO
	if is_instance_valid(_win):
		_win.position = size / 2
		pose = _win.pose()
	Pal.draw_pal(self, size / 2 + Vector2(92, 62), -PI / 2, 2.0, Color(_look()["color"]), _cos(), t, absf(sin(t * 9.0)) * 7.0 if is_instance_valid(_win) else 0.0)
	Tile.draw_look(self, size / 2, K, _rot + pose.x, _tur + pose.x + pose.y, Color(_look()["color"]), _look()["skin"], _cos())
