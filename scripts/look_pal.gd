extends Node2D
## Спутник танка: держится сзади-сбоку, ни с чем не сталкивается и ни на что не влияет.
## Каждый игрок двигает его у себя сам, по сети ничего не идёт. Дочерний узел танка.

const Look := preload("res://scripts/look.gd")
const FLY := {"bee": 7.0, "ufo": 9.0, "drone": 10.0}   # высота над землёй

var _at := Vector2.INF
var _dir := 0.0
var _t := randf() * 10.0


func _ready() -> void:
	show_behind_parent = true


func _process(delta: float) -> void:
	var tank: Node2D = get_parent()
	visible = not tank.dead
	if not visible:
		_at = Vector2.INF
		return
	_t += delta
	var k: float = tank.size_k
	var side: bool = tank.has_method("ground_at")   # «Канонада»: вид сбоку
	var want: Vector2
	if side:
		var back := 1.0 if cos(tank.turret_angle) < 0.0 else -1.0
		want = Vector2(tank.position.x + 52.0 * back, 0)
		want.y = tank.ground_at(want.x)
	else:
		want = tank.position + Vector2(-38, 26).rotated(tank.rotation) * k
	if _at == Vector2.INF or _at.distance_to(want) > 300.0:
		_at = want
	var was := _at
	_at = _at.lerp(want, 1.0 - exp(-delta * 5.0))
	if side:
		_at.y = tank.ground_at(_at.x)
	elif was.distance_to(_at) > 12.0 * delta:
		_dir = lerp_angle(_dir, (_at - was).angle(), 1.0 - exp(-delta * 10.0))
	else:
		_dir = lerp_angle(_dir, tank.rotation, 1.0 - exp(-delta * 3.0))
	global_transform = Transform2D(0.0, _at)
	queue_redraw()


func _draw() -> void:
	var tank: Node2D = get_parent()
	var hop: float = absf(sin(_t * 9.0)) * 7.0 if is_instance_valid(tank.win_fx) else 0.0
	draw_pal(self, Vector2.ZERO, _dir, tank.size_k, tank.color, tank.cos, _t, hop, tank.has_method("ground_at"), cos(tank.turret_angle) < 0.0)


## Спутник в точке p. side — вид сбоку («Канонада»), flip — смотрит влево.
static func draw_pal(ci: CanvasItem, p: Vector2, rot: float, k: float, paint: Color, cos_: Dictionary, t: float, hop := 0.0, side := false, flip := false) -> void:
	var id := str(cos_.get("pal", "none"))
	if id == "none":
		return
	var acc := Look.accent(paint, cos_)
	var up: float = hop
	if FLY.has(id):
		up += FLY[id] + sin(t * 3.0) * 1.8
	if side:
		if FLY.has(id):
			up += 14.0
		var part := "spal_" + id
		var s := Art.scale_of(part) * k * 1.2
		for layer in ["base", "paint"]:
			var tex := Art.tex(part, layer)
			if tex:
				ci.draw_set_transform(p - Vector2(0, up * k), 0.0, Vector2(-s if flip else s, s))
				ci.draw_texture(tex, -Art.pivot(part), acc if layer == "paint" else Color.WHITE)
		ci.draw_set_transform(Vector2.ZERO)
		return
	if up > 0.0:
		ci.draw_circle(p + Vector2(up * 0.5, up) * k, 6.5 * k, Color(0, 0, 0, 0.22))
	var wobble := 0.0 if FLY.has(id) or id == "mini" else sin(t * 8.0) * 0.08
	Art.draw_part(ci, "pal_" + id, p - Vector2(0, up * 0.3) * k, rot + wobble + (t if id == "ufo" else 0.0), k * (1.0 + up * 0.008), acc, 0.0, up <= 0.0)
