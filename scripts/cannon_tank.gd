extends "res://scripts/tank.gd"
## Танк «Канонады»: вид сбоку, стоит на склоне. Поля общие с обычным танком, чтобы работали урон,
## таблица, итоги и возврат в матч; движением и стрельбой управляет cannon.gd.
## position — центр корпуса, земля под ним на BODY_UP ниже.

const Side := preload("res://scripts/look_side.gd")
const Sim := preload("res://scripts/cannon_sim.gd")

const K := 1.2              # спрайт нарисован под танк чуть меньше

var fall := {"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "from": 0.0}
var _tilt := 0.0
var _shown_hp := 100.0
var _kick := 0.0            # откат ствола
var _smoke := 0.0


func _ready() -> void:
	radius = Sim.BODY
	_shown_hp = hp
	_add_pal()


func _physics_process(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta)
	protect_left = maxf(0.0, protect_left - delta)


func _process(delta: float) -> void:
	_kick = maxf(0.0, _kick - delta * 4.0)
	_shown_hp = move_toward(_shown_hp, hp, delta * 60.0)
	var h: PackedInt32Array = game.cannon.h
	if h.is_empty():
		return
	var want := clampf(Sim.slope(h, position.x), -0.75, 0.75)
	_tilt = lerp_angle(_tilt, want, 1.0 - exp(-delta * 14.0))
	if hp < float(st["max_hp"]) * 0.35 and not dead and not Profile.fx_low:
		_smoke -= delta
		if _smoke <= 0.0:
			_smoke = 0.22
			game.cannon.view.smoke(position + Vector2(randf_range(-8, 8), -14), 7.0, Color(0.25, 0.24, 0.28, 0.6))
	queue_redraw()


## Земля под точкой x — для спутника.
func ground_at(x: float) -> float:
	var h: PackedInt32Array = game.cannon.h
	return position.y + Sim.BODY_UP if h.is_empty() else Sim.ground(h, x)


func kick() -> void:
	_kick = 1.0


func ground_y() -> float:
	return position.y + Sim.BODY_UP


func put(x: float, y: float) -> void:
	position = Vector2(x, y - Sim.BODY_UP)
	fall = {"x": x, "y": y, "vx": 0.0, "vy": 0.0, "from": y}


## Один такт падения: та же функция, что и в расчёте залпа.
func fall_tick(h: PackedInt32Array) -> void:
	fall["x"] = position.x
	fall["y"] = ground_y()
	Sim.fall_step(h, fall)
	position = Vector2(fall["x"], fall["y"] - Sim.BODY_UP)


func is_blazing() -> bool:
	return false


func _draw() -> void:
	var foot := Vector2(0, Sim.BODY_UP)
	var mod := Color(0.34, 0.32, 0.36) if dead else (Color(1.7, 1.7, 1.7) if hit_flash > 0.0 else Color.WHITE)
	var paint := color if not dead else color.darkened(0.6)
	var a := turret_angle
	# тень на земле
	draw_set_transform(foot + Vector2(3, 1), _tilt, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, 38.0, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO)
	var pivot := foot + Vector2(0, -Sim.BARREL_UP).rotated(_tilt)
	if dead:
		a = _tilt + (0.35 if cos(a) >= 0.0 else PI - 0.35)
	var pose := win_pose()
	foot.y -= absf(sin(pose.x * 2.0)) * 14.0      # сбоку танк не крутится, а подпрыгивает
	pivot.y -= absf(sin(pose.x * 2.0)) * 14.0
	a += pose.y
	pivot -= Vector2.from_angle(a) * _kick * _kick * 7.0
	if Art.has_part("side_hull"):
		Side.draw(self, foot, _tilt, pivot, a, K, paint, skin, cos, mod, dead)
	else:
		if not dead:
			Look.draw_glow(self, foot, _tilt, Vector2(1.15, 0.5) * K, paint, cos)
			if str(cos.get("rear", "none")) not in ["none", "pennant", "balloon"]:
				Side._part(self, "srear_" + str(cos["rear"]), foot, _tilt, Vector2(-K if cos(a) < 0.0 else K, K), Look.accent(paint, cos), mod)
		draw_line(pivot, pivot + Vector2.from_angle(a) * Sim.BARREL_LEN, Color("9aa0ae"), 7.0)
		draw_set_transform(foot, _tilt)
		draw_rect(Rect2(-27, -14, 54, 14), Color("4a4854"))
		draw_rect(Rect2(-25, -23, 50, 11), paint * mod)
		draw_circle(Vector2(0, -23), 14.0, paint * mod)
		draw_set_transform(Vector2.ZERO)
		if not dead:
			Side.extras(self, foot, _tilt, K, cos(a) < 0.0, paint, Look.accent(paint, cos), cos, mod)
	if dead:
		return
	if game.cannon.stuck.has(peer_id):
		_draw_goo(foot)
	_draw_bars()


## «Кисель» на гусеницах: видно, что танк прилип.
func _draw_goo(foot: Vector2) -> void:
	draw_set_transform(foot, _tilt)
	for pass_i in 2:
		for i in 7:
			var x := -33.0 + i * 11.0
			var r := 7.0 + 2.5 * sin(i * 2.1 + Time.get_ticks_msec() * 0.003)
			draw_circle(Vector2(x, -3.0 - (i % 2) * 3.0), r + (2.0 if pass_i == 0 else 0.0), Color("14121c") if pass_i == 0 else Color("5fd6a0"))
	for i in 3:
		draw_circle(Vector2(-22.0 + i * 20.0, -8.0), 2.2, Color(1, 1, 1, 0.65))
	draw_set_transform(Vector2.ZERO)


func _draw_bars() -> void:
	var mx := float(st["max_hp"])
	var w := 58.0
	var at := Vector2(-w / 2, -62)
	if turret_angle < -0.9 and turret_angle > -PI + 0.9:
		at.y -= 16.0      # ствол смотрит вверх — полоска не поверх него
	draw_rect(Rect2(at - Vector2(2, 2), Vector2(w + 4, 11)), Color(0.08, 0.07, 0.11, 0.92))
	draw_rect(Rect2(at, Vector2(w * clampf(_shown_hp / mx, 0, 1), 7)), Color(1, 1, 1, 0.85))
	var f := clampf(hp / mx, 0, 1)
	draw_rect(Rect2(at, Vector2(w * f, 7)), Color("6fdc5a") if f > 0.55 else (Color("ffc83a") if f > 0.28 else Color("ff5a4a")))
	draw_rect(Rect2(at, Vector2(w * f, 2)), Color(1, 1, 1, 0.35))
	for i in shield_left:
		draw_circle(Vector2(at.x + w + 9 + i * 11, at.y + 4), 4.5, Color("0f1420"))
		draw_circle(Vector2(at.x + w + 9 + i * 11, at.y + 4), 3.5, Color(0.4, 0.85, 1.0))
	var font := ThemeDB.fallback_font
	var nm := str(game.names.get(peer_id, display_name))
	var col := color.lightened(0.45)
	var p := at + Vector2(-60, -6)
	draw_string_outline(font, p, nm, HORIZONTAL_ALIGNMENT_CENTER, w + 120, 15, 5, Color(0.05, 0.05, 0.08))
	draw_string(font, p, nm, HORIZONTAL_ALIGNMENT_CENTER, w + 120, 15, col)
	if Profile.colorblind and marker >= 0:
		draw_marker(self, at + Vector2(-12, 4), marker, color, 7.0)
