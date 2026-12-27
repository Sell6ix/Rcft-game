extends Control
## Танки победителей в итогах матча: стоят в ряд и празднуют по-своему.

const Tile := preload("res://scripts/garage_tile.gd")
const LookWin := preload("res://scripts/look_win.gd")
const Pal := preload("res://scripts/look_pal.gd")
const MAX := 3

var game: Node
var _who: Array = []      # [цвет, раскраска, вид, анимация]
var _t := 0.0
var box: Control          # окно итогов: если с картинкой оно не входит в экран, картинка уступает место таблице
var _no_room := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 132)
	clip_contents = true
	visible = not _who.is_empty()


func show_ids(ids: Array) -> void:
	for w in _who:
		if w[3]:
			w[3].queue_free()
	_who = []
	_t = 0.0
	for id in ids.slice(0, MAX):
		if not game.tanks.has(id):
			continue
		var t: Node2D = game.tanks[id]
		var fx: Node2D = null
		if str(t.cos.get("win", "std")) != "std":
			fx = LookWin.new()
			fx.start(str(t.cos["win"]), t.color, 1.3)
			fx.loop = true
			fx.duration = 3.4
			add_child(fx)
		_who.append([t.color, t.skin, t.cos, fx])
	visible = not _who.is_empty() and not _no_room


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		if not _who.is_empty() and game.phase != game.Phase.MATCH_OVER:
			show_ids([])      # матч уже другой
		return
	if box and box.get_combined_minimum_size().y > 650.0:
		_no_room = true
		visible = false
	_t += delta
	queue_redraw()


func _draw() -> void:
	for i in _who.size():
		var w: Array = _who[i]
		var at := Vector2(size.x / 2.0 + (i - (_who.size() - 1) / 2.0) * 130.0, 68.0)
		var pose := Vector2.ZERO
		if w[3]:
			w[3].position = at
			pose = w[3].pose()
		var rot: float = -PI / 2 + sin(_t * 0.8) * 0.25 + pose.x
		Pal.draw_pal(self, at + Vector2(52, 14), -PI / 2, 1.3, w[0], w[2], _t, absf(sin(_t * 9.0)) * 5.0)
		Tile.draw_look(self, at, 1.5, rot, rot + sin(_t * 1.3) * 0.3 + pose.y, w[0], w[1], w[2])
