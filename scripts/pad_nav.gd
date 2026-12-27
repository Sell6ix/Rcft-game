extends Node
## Навигация по интерфейсу с геймпада: подсветка, крестовина/левый стик, A — нажать, B — назад,
## LB/RB — вкладки, правый стик — прокрутка. Работает сама для любого экрана внутри game.ui:
## экран — видимый Control с mouse_filter = STOP почти на всё окно, цели — его включённые кнопки,
## слайдеры и поля ввода. Новым экранам ничего подключать не нужно; по желанию — метки set_meta():
##   "pad_first"  — с этой кнопки начинать
##   "pad_back"   — её нажимает B ("focus" вместо true: B только переводит на неё, а не нажимает).
##                  Без метки B ищет кнопку «Назад» / «Закрыть» / «Готово»
##   "pad_skip"   — не подсвечивать
##   "pad_alt"    — Callable, вызывается по Y (карточка режима: в любимые)
##   "pad_focus"  — Callable, вызывается, когда игрок сам перешёл на кнопку

const C := preload("res://scripts/controls.gd")
const KeyboardScript := preload("res://scripts/pad_keyboard.gd")
const BACK_TEXTS := ["Назад", "Закрыть", "Готово"]
const REPEAT_FIRST := 380     # мс до автоповтора и между повторами
const REPEAT_NEXT := 120
const DIRS := {JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN}

signal device_changed(pad: bool)

var game: Node
var root: Control               # верхний экран (null — идёт бой, ввод забирает танк)
var focus: Control              # подсвеченный элемент
var poly_row := 0               # «Полигон»: выбранная строка прокачки
var _targets: Array = []
var _last_rect := Rect2()       # где была подсветка: кнопки часто пересоздаются
var _memory: Dictionary = {}    # id экрана -> последний элемент на нём
var _device := 0
var _axes := {}                 # ось -> значение (по событиям)
var _held := Vector2.ZERO       # зажатое направление (крестовина или стик)
var _dpad := Vector2.ZERO
var _next_repeat := 0
var _moved_frame := 0            # одиночное нажатие при подтормаживании — не автоповтор
var _overlay: Control
var _keyboard: Control
var _lost_at := -1000           # когда кнопка стройки погасла под подсветкой (кончились монеты)


func _ready() -> void:
	process_priority = 10       # после того, как экраны обновились
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	layer.add_child(_overlay)
	Input.joy_connection_changed.connect(func(dev: int, on: bool) -> void:
		if dev == _device and not on:
			_axes.clear()
			_dpad = Vector2.ZERO
			C.pad_stick = Vector2.ZERO)


## Танк не должен ехать и стрелять, пока геймпадом выбирают на экране.
func blocks_tank() -> bool:
	return C.pad and root != null


func _set_pad(on: bool) -> void:
	if C.pad == on:
		return
	C.pad = on
	game.pad_aiming = on
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if on else Input.MOUSE_MODE_VISIBLE
	if not on:
		_hover(focus, false)
		focus = null
		root = null
		_dpad = Vector2.ZERO
	device_changed.emit(on)
	_overlay.queue_redraw()


# ---------- Ввод ----------

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		if ev.relative.length() > 3.0:
			_set_pad(false)
	elif ev is InputEventMouseButton or ev is InputEventKey:
		if ev.pressed:
			_set_pad(false)
	elif ev is InputEventJoypadMotion:
		_on_axis(ev)
	elif ev is InputEventJoypadButton:
		_device = ev.device
		if DIRS.has(ev.button_index):
			_dpad = DIRS[ev.button_index] if ev.pressed else Vector2.ZERO
		if ev.pressed:
			_set_pad(true)
			_refresh()
			if _on_button(ev.button_index):
				get_viewport().set_input_as_handled()


func _on_axis(ev: InputEventJoypadMotion) -> void:
	if ev.device != _device:
		if absf(ev.axis_value) < 0.5:
			return              # дрожание второго геймпада не мешает первому
		_device = ev.device
		_axes.clear()
	_axes[ev.axis] = ev.axis_value
	if absf(ev.axis_value) > 0.5:
		_set_pad(true)
	C.pad_stick = Vector2(_axes.get(JOY_AXIS_RIGHT_X, 0.0), _axes.get(JOY_AXIS_RIGHT_Y, 0.0))


func left_stick() -> Vector2:
	return Vector2(_axes.get(JOY_AXIS_LEFT_X, 0.0), _axes.get(JOY_AXIS_LEFT_Y, 0.0))


## true — нажатие забрал интерфейс.
func _on_button(b: int) -> bool:
	var sp: Control = game.settings_panel
	if sp != null and sp.visible and sp.cancel_waiting():
		return true             # ждали клавишу для переназначения: любая кнопка геймпада отменяет
	if root == null and b == JOY_BUTTON_B and is_instance_valid(game.hint_panel) and not game.hint_panel.is_queued_for_deletion():
		game.hint_panel.queue_free()
		return true
	var on_screen := root != null
	if root != _keyboard or root == null:
		if game.emotes.open and DIRS.has(b):
			_dpad = Vector2.ZERO        # колесо фраз выбирают стиком, крестовина ничего не двигает
		if (game.emotes.open or on_screen or game.arena.siege.tool == "") and game.emotes.pad_button(b, on_screen):
			return true
	if root == null and not _shop():
		return _poly_button(b)
	if DIRS.has(b):
		_start_move(DIRS[b])
		return true
	var sg: Node = game.arena.siege
	if root == null and b == JOY_BUTTON_A and Time.get_ticks_msec() - _lost_at < 500:
		return true             # ставили постройки подряд, монеты кончились — не жать соседнюю кнопку
	if root == null and sg.tool != "" and (b != JOY_BUTTON_A or focus == game.siege_btns[sg.tool]):
		match b:
			JOY_BUTTON_A: sg.pad_place()
			JOY_BUTTON_X: sg.tool_vertical = not sg.tool_vertical
			JOY_BUTTON_B: game._siege_button(sg.tool)
			_: return false
		return true
	match b:
		JOY_BUTTON_A:
			activate(focus)
		JOY_BUTTON_B:
			_go_back()
		JOY_BUTTON_LEFT_SHOULDER:
			_switch_tab(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			_switch_tab(1)
		JOY_BUTTON_X:
			if root == _keyboard and root != null:
				_keyboard.erase()
		JOY_BUTTON_START:
			if root != null and root == _keyboard:
				_keyboard.done()
			else:
				# поверх паузы открыто другое окно — Start его не закрывает
				return game.pause_open and root != game.pause_panel
		JOY_BUTTON_Y when root != null and is_instance_valid(focus) and focus.has_meta("pad_alt"):
			(focus.get_meta("pad_alt") as Callable).call()
		JOY_BUTTON_Y, JOY_BUTTON_BACK:
			return false
	return true


func _shop() -> bool:
	return game.siege_panel != null and game.siege_panel.is_visible_in_tree()


## «Полигон» в бою: вверх/вниз — строка, вправо — вложить очко.
## Строк в панели «Полигона»: у погибшего добавляется «Собрать танк заново».
func _poly_count() -> int:
	return 9 if game.poly_rows[9].visible else 8


func _poly_button(b: int) -> bool:
	if game.poly_panel == null or not game.poly_panel.is_visible_in_tree() or game.phase != game.Phase.FIGHT:
		return false
	match b:
		JOY_BUTTON_DPAD_UP: poly_row = posmod(poly_row - 1, _poly_count())
		JOY_BUTTON_DPAD_DOWN: poly_row = posmod(poly_row + 1, _poly_count())
		JOY_BUTTON_DPAD_RIGHT: activate(game.poly_rows[poly_row + 1])
		_: return false
	return true


func _process(delta: float) -> void:
	if not C.pad:
		return
	_refresh()
	var active := root != null or _shop()
	var dir := _dpad
	var placing: bool = root == null and game.arena.siege.tool != ""
	if dir == Vector2.ZERO and active and not placing:
		var s := left_stick()
		if s.length() > (0.35 if _held != Vector2.ZERO else 0.6):
			dir = Vector2(signf(s.x), 0) if absf(s.x) > absf(s.y) else Vector2(0, signf(s.y))
	if not active or dir == Vector2.ZERO:
		_held = Vector2.ZERO
	elif dir != _held:
		_start_move(dir)
	elif Time.get_ticks_msec() >= _next_repeat and Engine.get_process_frames() - _moved_frame >= 6:
		_next_repeat = Time.get_ticks_msec() + REPEAT_NEXT
		move(dir)
	if root != null and absf(C.pad_stick.y) > 0.3 and not C.pad_wheel:
		_scroll(C.pad_stick.y * 900.0 * delta / maxf(0.01, Engine.time_scale))
	_overlay.queue_redraw()


func _start_move(dir: Vector2) -> void:
	_held = dir
	_next_repeat = Time.get_ticks_msec() + REPEAT_FIRST
	_moved_frame = Engine.get_process_frames()
	move(dir)


# ---------- Экран и цели ----------

## Верхний экран — последний в порядке отрисовки видимый STOP-элемент почти на всё окно.
func _refresh() -> void:
	var state := {"root": null, "after": []}
	_walk(game.ui, state, game.ui.size)
	var r: Control = state["root"]
	if r != root:
		_hover(focus, false)
		if is_instance_valid(root) and is_instance_valid(focus):
			_memory[root.get_instance_id()] = focus
		focus = null
		_last_rect = Rect2()
		root = r
	if root != null:
		_targets = state["after"].filter(_is_target)
	elif _shop():
		_targets = game.siege_btns.values().filter(_is_target)
	else:
		_targets = []
	if not is_instance_valid(focus) or not _targets.has(focus):
		if is_instance_valid(focus):
			_hover(focus, false)
		if focus != null and root == null:
			_lost_at = Time.get_ticks_msec()
		focus = null
		_set_focus(_default_target(), false)
	if focus != null:
		_last_rect = rect_of(focus)


## Экран остался тем же, но на нём всё новое (карта и магазин «Похода»): начать с «pad_first».
func restart() -> void:
	_hover(focus, false)
	if is_instance_valid(root):
		_memory.erase(root.get_instance_id())
	focus = null
	_last_rect = Rect2()


func _walk(c: Control, state: Dictionary, full: Vector2) -> void:
	for n in c.get_children():
		if not (n is Control) or not n.visible or n.is_queued_for_deletion():
			continue
		var ctl: Control = n
		if ctl.mouse_filter == Control.MOUSE_FILTER_STOP and not (ctl is BaseButton) \
				and ctl.size.x * ctl.size.y * ctl.scale.x * ctl.scale.y > full.x * full.y * 0.7:
			# фон внутри того же экрана не меняет экран
			if state["root"] == null or not (state["root"] as Control).is_ancestor_of(ctl) or _has_window(ctl):
				state["root"] = ctl
			state["after"] = []
		else:
			state["after"].append(ctl)
		_walk(ctl, state, full)


## Вложенное окно (например, «Режим» внутри меню) — у него есть свои кнопки; у фона их нет.
func _has_window(c: Control) -> bool:
	return c.find_children("*", "BaseButton", true, false).size() > 0


func _is_target(c: Control) -> bool:
	if c.has_meta("pad_skip"):
		return false
	if c is BaseButton:
		return not c.disabled and not (c is OptionButton)
	return (c is Slider and c.editable) or ((c is LineEdit or c is TextEdit) and c.editable)


func _default_target() -> Control:
	if _targets.is_empty():
		return null
	if _last_rect.size != Vector2.ZERO:
		var best: Control = null
		for t in _targets:
			if best == null or rect_of(t).get_center().distance_to(_last_rect.get_center()) < rect_of(best).get_center().distance_to(_last_rect.get_center()):
				best = t
		return best
	if root != null:
		var mem = _memory.get(root.get_instance_id())
		if is_instance_valid(mem) and _targets.has(mem):
			return mem
	for t in _targets:
		if t.has_meta("pad_first"):
			return t
	for t in _targets:
		if t is BaseButton:
			return t
	return _targets[0]


func rect_of(c: Control) -> Rect2:
	return c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)


func _set_focus(c: Control, by_user := true) -> void:
	if c == focus:
		return
	_hover(focus, false)
	focus = c
	if c == null:
		return
	_last_rect = rect_of(c)
	_hover(c, true)
	var sc := _scroller(c)
	if sc:
		sc.ensure_control_visible(c)
	if by_user:
		if c.has_meta("pad_focus"):
			(c.get_meta("pad_focus") as Callable).call()
		else:
			Sfx.play("ui_hover", null, -14.0)


## Карточки и подписи к кнопкам живут на сигналах наведения мыши — подсветка шлёт их же.
func _hover(c: Variant, on: bool) -> void:
	if not is_instance_valid(c):
		return
	if on:
		c.mouse_entered.emit()
	else:
		c.mouse_exited.emit()


func _scroller(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p != null and p != game.ui:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


# ---------- Действия ----------

func move(dir: Vector2) -> void:
	if focus is Slider and dir.x != 0.0:
		var sl: Slider = focus
		sl.value += dir.x * maxf(sl.step, (sl.max_value - sl.min_value) / 20.0)
		return
	var n := neighbor(focus, dir)
	if n:
		_set_focus(n)


## Ближайшая цель в сторону dir. Внутри списка с прокруткой сначала ищем в нём же.
func neighbor(from: Control, dir: Vector2) -> Control:
	if from == null:
		return _default_target()
	var sc := _scroller(from)
	if sc and dir.y != 0.0:
		var inside := _best(from, dir, _targets.filter(func(t): return _scroller(t) == sc))
		if inside:
			return inside
	return _best(from, dir, _targets)


func _best(from: Control, dir: Vector2, list: Array) -> Control:
	var a := rect_of(from)
	var ax := 0 if dir.x != 0.0 else 1
	var sgn: float = dir[ax]
	var best: Control = null
	var best_score := INF
	for t in list:
		if t == from:
			continue
		var b := rect_of(t)
		var along: float = (b.get_center()[ax] - a.get_center()[ax]) * sgn
		if along < 6.0:
			continue
		var o := 1 - ax
		var gap: float = maxf(0.0, maxf(b.position[o] - a.end[o], a.position[o] - b.end[o]))
		var near: float = (b.position[ax] - a.end[ax]) if sgn > 0.0 else (a.position[ax] - b.end[ax])
		if near < -0.5 * minf(a.size[ax], b.size[ax]):
			continue            # почти на одной линии — это не «в ту сторону»
		if gap > maxf(0.0, near) * 2.5 + (40.0 if ax == 1 else 0.0):
			continue            # слишком в стороне
		var score: float = maxf(0.0, near) + gap * 3.0 + absf(b.get_center()[o] - a.get_center()[o]) * 0.3
		if score < best_score:
			best_score = score
			best = t
	return best


func activate(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	if c is LineEdit or c is TextEdit:
		if _keyboard == null:
			_keyboard = KeyboardScript.new()
			game.ui.add_child(_keyboard)
		_keyboard.open(c)
	elif c is BaseButton and not c.disabled:
		if c.toggle_mode:
			c.button_pressed = true if c.button_group != null else not c.button_pressed
		Sfx.play("ui_click", null, -8.0)
		c.pressed.emit()


func back_button() -> Control:
	for t in _targets:
		if t.has_meta("pad_back"):
			return t
	for t in _targets:
		if t is Button and BACK_TEXTS.has(t.text):
			return t
	return null


func _go_back() -> void:
	var b := back_button()
	if b == null:
		return
	if str(b.get_meta("pad_back", "")) == "focus":
		_set_focus(b)
	else:
		activate(b)


func _switch_tab(d: int) -> void:
	var tabs: Array = _targets.filter(func(t): return t is BaseButton and t.button_group != null)
	if tabs.is_empty():
		return
	var i := 0
	for k in tabs.size():
		if tabs[k].button_pressed:
			i = k
	_set_focus(tabs[posmod(i + d, tabs.size())])
	activate(focus)


func _scroll(dy: float) -> void:
	for sc in root.find_children("*", "ScrollContainer", true, false):
		if sc.is_visible_in_tree() and (focus == null or _scroller(focus) == null or _scroller(focus) == sc):
			sc.scroll_vertical += int(dy)


# ---------- Подсветка ----------

func _draw_overlay() -> void:
	if not C.pad:
		return
	var font := ThemeDB.fallback_font
	var vs := _overlay.size
	if root == null and not _shop():
		if game.poly_panel != null and game.poly_panel.is_visible_in_tree() and game.phase == game.Phase.FIGHT:
			poly_row = mini(poly_row, _poly_count() - 1)
			_overlay.draw_rect(rect_of(game.poly_rows[poly_row + 1]).grow(2), Color(1, 0.9, 0.4), false, 3.0)
		return
	if is_instance_valid(focus):
		var r := rect_of(focus).grow(4)
		var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 160.0)
		if not ("_hover" in focus and Art.enabled()):  # карточки сами рисуют рамку
			_overlay.draw_rect(r.grow(2), Color(0, 0, 0, 0.55), false, 7.0)
			_overlay.draw_rect(r, Color(1, 0.85, 0.3, pulse), false, 3.0)
		if focus.tooltip_text != "":
			_draw_tip(focus.tr(focus.tooltip_text), r, font, vs)
	if root == null:
		return                  # у стройки «Штурма» своя подсказка над кнопками
	var legend := legend_text()
	if legend == "":
		return
	var w := font.get_string_size(legend, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 24.0
	var p := Vector2((vs.x - w) / 2.0, vs.y - 24.0)
	_overlay.draw_rect(Rect2(p, Vector2(w, 24)), Color(0.02, 0.03, 0.05, 0.92))
	_overlay.draw_string(font, p + Vector2(12, 17), legend, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.92, 0.65))


func legend_text() -> String:
	if _targets.is_empty():
		return ""
	var parts: Array = []
	if focus is Slider:
		parts.append(tr("← → — изменить"))
	elif focus is LineEdit or focus is TextEdit:
		parts.append(tr("A — ввести текст"))
	else:
		parts.append(tr("A — выбрать"))
	if root == _keyboard:
		parts.append(tr("X — стереть"))
		parts.append(tr("Start — готово"))
	var b := back_button()
	if b != null and str(b.get_meta("pad_back", "")) != "focus":
		parts.append(tr("B — назад"))
	if _targets.any(func(t): return t is BaseButton and t.button_group != null):
		parts.append(tr("LB / RB — вкладки"))
	return "   ·   ".join(parts)


func _draw_tip(text: String, r: Rect2, font: Font, vs: Vector2) -> void:
	var lines := text.split("\n")
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x)
	var sz := Vector2(w + 20.0, lines.size() * 20.0 + 10.0)
	var p := Vector2(clampf(r.get_center().x - sz.x / 2.0, 6.0, maxf(6.0, vs.x - sz.x - 6.0)), r.position.y - sz.y - 6.0)
	if p.y < 4.0:
		p.y = r.end.y + 6.0
	_overlay.draw_rect(Rect2(p, sz), Color(0.05, 0.06, 0.09, 0.97))
	_overlay.draw_rect(Rect2(p, sz), Color(1, 0.78, 0.3, 0.6), false, 1.0)
	for i in lines.size():
		_overlay.draw_string(font, p + Vector2(10, 20 + i * 20), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.93, 0.95, 0.98))
