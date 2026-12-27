extends Control
## Холст своей эмблемы: клетки красятся мышью (правой — стираются) или кнопками с геймпада.
## Рисунок — строка из look.gd (OWN_N, OWN_COLORS). Верх холста — перёд башни.

const Look := preload("res://scripts/look.gd")
const CELL := 28.0
const UNDO_MAX := 40

signal painted(s: String)      # закончен один мазок

var cells := ""
var color := 5                 # номер цвета, 0 — ластик
var mirror := true
var undo: Array = []
var _brush := -1               # чем сейчас ведут; -1 — не рисуют
var _last := Vector2i(-1, -1)
var _was := ""


func setup(s: String) -> void:
	var n := Look.OWN_N
	cells = s if Look.own_ok(s) else "0".repeat(n * n)
	custom_minimum_size = Vector2(n, n) * CELL
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	# для геймпада: клетка — обычная кнопка, но прозрачная и без мыши
	for i in n * n:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.position = Vector2(i % n, i / n) * CELL
		b.size = Vector2(CELL, CELL)
		b.pressed.connect(func() -> void:
			_begin(color)
			_dab(Vector2i(i % n, i / n))
			_end())
		add_child(b)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		if ev.pressed:
			_begin(color if ev.button_index == MOUSE_BUTTON_LEFT else 0)
			_stroke(ev.position)
		else:
			_end()
	elif ev is InputEventMouseMotion and _brush >= 0:
		accept_event()
		_stroke(ev.position)


func _begin(c: int) -> void:
	_brush = c
	_last = Vector2i(-1, -1)
	_was = cells


func _end() -> void:
	_brush = -1
	if cells != _was:
		_push(_was)
		painted.emit(cells)


func _push(s: String) -> void:
	undo.append(s)
	if undo.size() > UNDO_MAX:
		undo.pop_front()


## Быстрое движение мыши пропускает клетки, поэтому красим всю линию от прошлой точки.
func _stroke(p: Vector2) -> void:
	var to := Vector2i((p / CELL).floor())
	var from := to if _last.x < 0 else _last
	var n := maxi(1, maxi(absi(to.x - from.x), absi(to.y - from.y)))
	for i in n + 1:
		_dab(Vector2i(Vector2(from).lerp(Vector2(to), float(i) / n).round()))
	_last = to.clampi(0, Look.OWN_N - 1)


func _dab(c: Vector2i) -> void:
	var n := Look.OWN_N
	if c.x < 0 or c.y < 0 or c.x >= n or c.y >= n:
		return
	cells[c.y * n + c.x] = Look.OWN_DIGITS[_brush]
	if mirror:
		cells[c.y * n + n - 1 - c.x] = Look.OWN_DIGITS[_brush]
	queue_redraw()


## Заменить весь рисунок (очистка, заготовка).
func replace(s: String) -> void:
	if s == cells:
		return
	_push(cells)
	cells = s
	queue_redraw()
	painted.emit(cells)


func step_back() -> void:
	if undo.is_empty():
		return
	cells = undo.pop_back()
	queue_redraw()
	painted.emit(cells)


func _draw() -> void:
	var n := Look.OWN_N
	for i in n * n:
		var x := i % n
		var y := i / n
		var c := Look.OWN_DIGITS.find(cells[i])
		var r := Rect2(Vector2(x, y) * CELL, Vector2(CELL, CELL))
		draw_rect(r, Color(Look.OWN_COLORS[c]) if c > 0 else (Color("2a313d") if (x + y) % 2 else Color("232a35")))
	for i in n + 1:
		draw_line(Vector2(i * CELL, 0), Vector2(i * CELL, n * CELL), Color(1, 1, 1, 0.08))
		draw_line(Vector2(0, i * CELL), Vector2(n * CELL, i * CELL), Color(1, 1, 1, 0.08))
	if mirror:
		draw_line(Vector2(n * CELL / 2, 0), Vector2(n * CELL / 2, n * CELL), Color(1, 1, 1, 0.35), 2.0)
	draw_rect(Rect2(Vector2.ZERO, Vector2(n, n) * CELL), Color(1, 1, 1, 0.3), false, 2.0)
