extends Node2D
## Ядовитое облако («Токсичное облако»). У всех только рисуется, урон считает хост (main._host_tick_poison).

var game: Node
var key := ""
var owner_id := 0
var radius := 55.0
var life := 3.0
var age := 0.0
var _seed := 0.0


func _ready() -> void:
	self_modulate.a = 0.62
	_seed = position.x * 0.13 + position.y * 0.07


func _process(delta: float) -> void:
	age += delta
	if age >= life:
		game._remove_cloud(key)
		return
	queue_redraw()


## Опасно ли облако для игрока за этим экраном.
func _hostile() -> bool:
	var me := multiplayer.get_unique_id()
	return owner_id != me and not game.same_team(owner_id, me)


## Череп: чтобы облако не путали с кустом или дымом, в том числе без различения цветов.
func _draw_skull(r: float, ink: Color, hole: Color) -> void:
	draw_circle(Vector2(0, -r * 0.2), r, ink)
	draw_rect(Rect2(-r * 0.55, r * 0.4, r * 1.1, r * 0.75), ink)
	for sx in [-1.0, 1.0]:
		draw_circle(Vector2(sx * r * 0.42, -r * 0.1), r * 0.3, hole)
		draw_line(Vector2(sx * r * 0.2, r * 0.75), Vector2(sx * r * 0.2, r * 1.15), hole, r * 0.14)


func _draw() -> void:
	var k := minf(1.0, age / 0.25) * minf(1.0, (life - age) / 0.5)
	var col: Color = game.POISON_COL
	var r := radius * (0.7 + 0.3 * minf(1.0, age / 0.25))
	# клубы: сначала общий тёмный контур, потом непрозрачная заливка — иначе на зелёной траве облака не видно
	var puffs: Array = [[Vector2.ZERO, r * 0.6]]
	for i in 9:
		var a := TAU * i / 9.0 + _seed + age * 0.3
		puffs.append([Vector2.RIGHT.rotated(a) * r * (0.6 + 0.08 * sin(age * 2.0 + i * 2.3)), r * (0.24 + 0.09 * sin(age * 1.5 + i * 1.9))])
	for pf in puffs:
		draw_circle(pf[0], pf[1] + 2.0, Color(Color("26330a"), k))
	for pf in puffs:
		draw_circle(pf[0], pf[1], Color(Color("a3b81f"), k))
	draw_circle(Vector2.ZERO, r * 0.5, Color(Color("c9dc3c"), 0.7 * k))
	_draw_skull(r * 0.3, Color(Color("26330a"), k), Color(Color("c9dc3c"), k))
	for i in 4:
		var b := fposmod(age * 0.7 + i * 0.29, 1.0)
		var p := Vector2.RIGHT.rotated(_seed + i * 1.9) * r * (0.25 + 0.14 * i)
		draw_arc(p, 2.0 + 5.0 * b, 0, TAU, 12, Color(Color("e6ff9a"), (1.0 - b) * k), 2.0)
	# чужое облако обведено пунктиром по границе урона, своё — без обводки
	if _hostile():
		for i in 12:
			var a0 := TAU * i / 12.0 + age * 0.4
			draw_arc(Vector2.ZERO, radius, a0, a0 + TAU / 24.0, 5, Color(0.05, 0.12, 0.0, 0.8 * k), 4.0)
			draw_arc(Vector2.ZERO, radius, a0, a0 + TAU / 24.0, 5, Color(col.lightened(0.3), 0.95 * k), 2.0)
