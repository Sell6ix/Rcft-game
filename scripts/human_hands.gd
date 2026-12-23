extends Node
## Руки тестового игрока (human_player.gd): ведут мышь и жмут клавиши настоящими событиями ввода —
## ровно тем путём, каким это делает человек. Напрямую функции игры не вызываются.

var game: Node
var cursor := Vector2(640, 360)      # где мышь, в координатах окна
var want := Vector2(640, 360)
var smooth := 14.0                   # как быстро рука доводит прицел
var tremor := 2.0                    # дрожь, пикселей
var held := {}                       # действие -> true
var busy := false                    # сейчас щёлкает по меню: бой рукой не управляет
var _shake := Vector2.ZERO
var _shake_t := 0.0


func _physics_process(delta: float) -> void:
	_shake_t -= delta
	if _shake_t <= 0.0:
		_shake_t = randf_range(0.05, 0.15)
		_shake = Vector2(randfn(0.0, tremor), randfn(0.0, tremor))
	var to := cursor.lerp(want + _shake, 1.0 - exp(-smooth * delta))
	if to.distance_to(cursor) > 0.3:
		move(to)


func move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = p - cursor
	cursor = p
	e.position = p
	e.global_position = p
	if held.has("fire"):
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)


func mouse(button: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = cursor
	e.global_position = cursor
	if down and button == MOUSE_BUTTON_LEFT:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)


func key(code: int, down: bool, ch := 0) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.unicode = ch
	e.pressed = down
	Input.parse_input_event(e)


## Держать действие зажатым (или отпустить). Огонь и способность — кнопками мыши, остальное — клавишами.
func hold(action: String, on: bool) -> void:
	if held.has(action) == on:
		return
	if on:
		held[action] = true
	else:
		held.erase(action)
	match action:
		"fire": mouse(MOUSE_BUTTON_LEFT, on)
		"ability": mouse(MOUSE_BUTTON_RIGHT, on)
		_: key(game.ControlsScript.primary(action), on)


func release() -> void:
	for a in held.keys():
		hold(a, false)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, true).timeout


func tap(code: int, ch := 0) -> void:
	key(code, true, ch)
	await wait(randf_range(0.05, 0.1))
	key(code, false)


func type(text: String) -> void:
	for i in text.length():
		var c := text.unicode_at(i)
		await tap(c, c)
		await wait(0.05)


## Точка мира → точка окна.
func to_window(p: Vector2) -> Vector2:
	return get_viewport().get_screen_transform() * (get_viewport().get_canvas_transform() * p)


func center_of(c: Control) -> Vector2:
	return get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size * 0.5))


## Подвести мышь и щёлкнуть. Возвращает, что оказалось под курсором.
func click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> String:
	release()
	want = p
	var t := 0.0
	while cursor.distance_to(p) > 7.0 and t < 1.5:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	await wait(randf_range(0.06, 0.14))
	var c := get_viewport().gui_get_hovered_control()
	var under := "" if c == null else "%s «%s»" % [c.get_class(), str(c.get("text")).left(30)]
	mouse(button, true)
	await wait(randf_range(0.05, 0.1))
	mouse(button, false)
	await wait(0.05)
	return under
