extends Control
## Редактор арен для режимов «Раунды» (1 на 1 и 2 на 2). Карта 1280×720.
## Карты сохраняются в user://maps/<имя>.json и выбираются в меню/лобби.

signal closed
signal test_requested(map: Dictionary)

const ControlsScript := preload("res://scripts/controls.gd")
const DIR := "user://maps"
const GRID := 20.0
const SIZE := Vector2(1280, 720)
const LiveMapScript := preload("res://scripts/live_map.gd")
const DEFAULT_HINT := "Стена — тянуть мышью. Ящик/бочка/старт — клик. Ластик — клик по объекту. ПКМ — тоже ластик."
const TOUCH_HINT := "Стена — тяните пальцем. Ящик, бочка, старт — коснитесь места. «Ластик» — коснитесь объекта."
const TOUCH_HINTS := {
	"gate": "Портал: коснитесь места первого, потом второго. «Портал» ещё раз — отмена.",
	"mover": "Движущаяся стена: нарисуйте её пальцем (от 2×2 клеток), затем коснитесь места, докуда она поедет.",
	"belt": "Конвейер: тяните пальцем в ту сторону, куда лента повезёт танк.",
}
## [инструмент, надпись, подсказка при наведении, строка внизу]
const TOOLS := [
	["wall", "Стена", "Обычная стена", DEFAULT_HINT],
	["box", "Ящик", "Ящик-укрытие", DEFAULT_HINT],
	["barrel", "Бочка", "Взрывоопасная бочка", DEFAULT_HINT],
	["gate", "Портал", "Пара порталов", "Портал: клик — первый, ещё клик — второй. ПКМ — отмена."],
	["mover", "Поршень", "Движущаяся стена", "Движущаяся стена: нарисуйте её мышью (от 2×2 клеток), затем кликните, докуда она поедет. ПКМ — отмена."],
	["belt", "Лента", "Конвейер", "Конвейер: тяните мышью в ту сторону, куда лента повезёт танк."],
	["spawn0", "A", "Точка старта A", DEFAULT_HINT],
	["spawn1", "B", "Точка старта B", DEFAULT_HINT],
	["erase", "Ластик", "Стереть объект (или ПКМ)", DEFAULT_HINT],
]

var map := {}
var tool := "wall"
var _drag_from := Vector2.INF
var _gate_a := Vector2.INF   # первый портал поставлен, ждём второй
var _mover := Rect2()        # стена нарисована, ждём, докуда поедет
var _mouse := Vector2.ZERO
var _name_edit: LineEdit
var _load_btn: OptionButton
var _status: Label
var _bar: HBoxContainer
var _tool_btns: Dictionary = {}


static func empty_map() -> Dictionary:
	return {"name": "", "walls": [], "boxes": [], "barrels": [], "spawns": [[110, 360], [1170, 360]],
		"gates": [], "movers": [], "belts": []}


static func list_maps() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


static func load_map(map_name: String) -> Dictionary:
	var f := FileAccess.open("%s/%s.json" % [DIR, map_name], FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	return data if typeof(data) == TYPE_DICTIONARY else {}


func _ready() -> void:
	# Явный размер: при создании до входа в дерево якоря давали размер 0×0,
	# и клики по полю не доходили до редактора (кнопки работали, а рисовать было нельзя).
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	map = empty_map()
	var bar := HBoxContainer.new()
	bar.position = Vector2(8, 4)
	bar.add_theme_constant_override("separation", 4)
	add_child(bar)
	_bar = bar
	for t in TOOLS:
		var b := Button.new()
		b.text = t[1]
		b.tooltip_text = t[2]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		var id: String = t[0]
		b.pressed.connect(func() -> void: _set_tool(id))
		bar.add_child(b)
		_tool_btns[id] = b
	bar.add_child(VSeparator.new())
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "название карты"
	_name_edit.custom_minimum_size = Vector2(145, 0)
	bar.add_child(_name_edit)
	for pair in [["Сохранить", _save], ["Очистить", _clear], ["Проверить", _test], ["Выход", _close]]:
		var b := Button.new()
		b.text = pair[0]
		if pair[0] == "Выход":
			b.set_meta("pad_first", true)
			b.set_meta("pad_back", true)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(pair[1])
		bar.add_child(b)
	_load_btn = OptionButton.new()
	_load_btn.focus_mode = Control.FOCUS_NONE
	_load_btn.fit_to_longest_item = false
	_load_btn.clip_text = true
	_load_btn.custom_minimum_size = Vector2(168, 0)
	_load_btn.item_selected.connect(_on_load_selected)
	bar.add_child(_load_btn)
	for c in bar.get_children():
		if c is Button:
			preload("res://scripts/ui_theme.gd").compact(c)
	# шрифт «Сочной» шире: с обычным размером строка не помещается в 16:9
	var fit := func() -> void:
		for c in bar.get_children():
			if c is Button:
				c.add_theme_font_size_override("font_size", 13 if Art.style == "pop" else 15)
	Art.style_changed.connect(fit)
	fit.call()
	_name_edit.add_theme_font_size_override("font_size", 15)
	if ControlsScript.touch:
		for c in bar.get_children():
			c.set_meta("phone_keep", true)   # крупнее строка не влезет в 16:9
		_phone_bars.call_deferred()
	_status = Label.new()
	_status.position = Vector2(12, 694)
	_status.modulate = Color(1, 1, 1, 0.7)
	if ControlsScript.touch:
		_status.add_theme_font_size_override("font_size", 18)
		_status.position.y = 690
	add_child(_status)
	_set_tool("wall")
	_refresh_list()


## Телефон: экран шире карты, поэтому инструменты встают столбиком слева, а команды — справа.
func _phone_bars() -> void:
	var spare: float = (get_parent_control().size.x - SIZE.x) / 2.0
	if spare < 116.0:
		return
	var w := minf(spare - 8.0, 150.0)
	for right in [false, true]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		col.position = Vector2(SIZE.x + 4.0 if right else -w - 4.0, 60)
		col.size = Vector2(w, 0)
		add_child(col)
		for c in _bar.get_children():
			if c is VSeparator or (_tool_btns.values().has(c) == right):
				continue
			c.reparent(col, false)
			c.custom_minimum_size = Vector2(w, 56)
			c.add_theme_font_size_override("font_size", 17)
	_bar.visible = false
	_name_edit.placeholder_text = "Название"


func open_editor() -> void:
	_refresh_list()
	visible = true
	if ControlsScript.pad:
		_status.text = "Рисовать карту можно только мышью или тачпадом. B — выход."
		return
	_set_tool(tool)


func _set_tool(id: String) -> void:
	tool = id
	_cancel_step()
	if _status and not ControlsScript.pad:
		_status.text = _tool_hint()
	for k in _tool_btns:
		_tool_btns[k].button_pressed = k == id


func _tool_hint() -> String:
	for t in TOOLS:
		if t[0] == tool:
			return TOUCH_HINTS.get(tool, TOUCH_HINT) if ControlsScript.touch else t[3]
	return ""


## Бросить начатое (половину пары порталов, стену без пути). true — было что бросать.
func _cancel_step() -> bool:
	var had := _gate_a != Vector2.INF or _mover.has_area() or _drag_from != Vector2.INF
	_gate_a = Vector2.INF
	_mover = Rect2()
	_drag_from = Vector2.INF
	queue_redraw()
	return had


func _refresh_list() -> void:
	_load_btn.clear()
	_load_btn.add_item("Открыть…" if ControlsScript.touch else "Открыть карту…")
	for m in list_maps():
		_load_btn.add_item(m)


func _on_load_selected(i: int) -> void:
	if i <= 0:
		return
	var m := load_map(_load_btn.get_item_text(i))
	if not m.is_empty():
		_cancel_step()
		map = empty_map()
		map.merge(m, true)   # у старых карт нет порталов, лент и движущихся стен
		map.merge(LiveMapScript.clean(m), true)
		_name_edit.text = str(map.get("name", ""))
		_status.text = tr("Открыта карта «%s»") % _name_edit.text
		queue_redraw()


func _snap(p: Vector2) -> Vector2:
	return (p / GRID).round() * GRID


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_mouse = ev.position
		queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and (ev.position.y > 40 or not _bar.visible):
		if ev.button_index == MOUSE_BUTTON_RIGHT:
			if not _cancel_step():
				_erase_at(ev.position)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			match tool:
				"wall":
					_drag_from = _snap(ev.position)
				"belt":
					_drag_from = _snap(ev.position)
				"mover":
					if _mover.has_area():
						_add_mover(ev.position)
					else:
						_drag_from = _snap(ev.position)
				"gate":
					_click_gate(_snap(ev.position))
				"box":
					_put("boxes", [ev.position.x, ev.position.y])
				"barrel":
					_put("barrels", [ev.position.x, ev.position.y])
				"spawn0":
					_put_spawn(0, ev.position)
				"spawn1":
					_put_spawn(1, ev.position)
				"erase":
					_erase_at(ev.position)
		queue_redraw()
	elif ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and _drag_from != Vector2.INF:
		var r := Rect2(_drag_from, Vector2.ZERO).expand(_snap(ev.position)).abs()
		match tool:
			"belt":
				var b := _belt_to(_snap(ev.position))
				if not b.is_empty():
					_put("belts", b)
			"mover":
				var body := r.intersection(LiveMapScript.FIELD)
				if minf(body.size.x, body.size.y) >= LiveMapScript.MOVER_MIN:
					_mover = body
					_status.text = "Теперь коснитесь места, докуда стена поедет. «Поршень» ещё раз — отмена." if ControlsScript.touch else "Теперь кликните, докуда стена поедет. ПКМ — отмена."
				elif r.size != Vector2.ZERO:
					_status.text = "Движущаяся стена слишком тонкая: нужно хотя бы 2 клетки."
			_:
				if r.size.x >= GRID and r.size.y >= GRID:
					_put("walls", [r.position.x, r.position.y, r.size.x, r.size.y])
		_drag_from = Vector2.INF
		queue_redraw()


## Добавляет объект, если карта от этого не ломается; иначе внизу видно почему.
func _put(key: String, it: Array) -> bool:
	var err: String = LiveMapScript.problem(map, key, it) if LiveMapScript.LIMITS.has(key) else ""
	if err == "":
		map[key].append(it)
		if not LiveMapScript.LIMITS.has(key):
			err = LiveMapScript.first_problem(map)
			if err != "":
				map[key].pop_back()
	_status.text = err if err != "" else _tool_hint()
	return err == ""


func _put_spawn(i: int, p: Vector2) -> void:
	var was: Array = map["spawns"][i]
	map["spawns"][i] = [p.x, p.y]
	var err: String = LiveMapScript.first_problem(map)
	_status.text = err if err != "" else _tool_hint()
	if err != "":
		map["spawns"][i] = was


func _click_gate(p: Vector2) -> void:
	if _gate_a == Vector2.INF:
		var err: String = LiveMapScript.gate_problem(map, p)   # место первого проверяем сразу, а не после второго клика
		if err != "":
			_status.text = err
			return
		_gate_a = p
		_status.text = "Теперь коснитесь места для второго портала. «Портал» ещё раз — отмена." if ControlsScript.touch else "Теперь кликните, где будет второй портал. ПКМ — отмена."
	elif _put("gates", [_gate_a.x, _gate_a.y, p.x, p.y]):
		_gate_a = Vector2.INF


## Лента от точки нажатия до p: направление — по более длинной стороне, ширина постоянная.
func _belt_to(p: Vector2) -> Array:
	var d := p - _drag_from
	var horiz := absf(d.x) >= absf(d.y)
	var f: Rect2 = LiveMapScript.FIELD
	var half: float = LiveMapScript.BELT_WIDE / 2.0
	var from := _drag_from.clamp(f.position, f.end)
	p = p.clamp(f.position, f.end)
	var len := absf(p.x - from.x) if horiz else absf(p.y - from.y)
	if len < LiveMapScript.TILE:
		return []
	if horiz:
		var y := clampf(from.y, f.position.y + half, f.end.y - half)
		return [minf(from.x, p.x), y - half, len, half * 2.0, 0 if d.x > 0.0 else 2]
	var x := clampf(from.x, f.position.x + half, f.end.x - half)
	return [x - half, minf(from.y, p.y), half * 2.0, len, 1 if d.y > 0.0 else 3]


## Сдвиг стены к точке p: по одной оси и не дальше края карты.
func _mover_shift(p: Vector2) -> Vector2:
	var f: Rect2 = LiveMapScript.FIELD
	var d := _snap(p - _mover.get_center())
	if absf(d.x) >= absf(d.y):
		return Vector2(clampf(d.x, f.position.x - _mover.position.x, f.end.x - _mover.end.x), 0)
	return Vector2(0, clampf(d.y, f.position.y - _mover.position.y, f.end.y - _mover.end.y))


func _add_mover(p: Vector2) -> void:
	var to := _mover_shift(p)
	if _put("movers", [_mover.position.x, _mover.position.y, _mover.size.x, _mover.size.y, to.x, to.y]):
		_mover = Rect2()


func _erase_at(p: Vector2) -> void:
	for key in ["boxes", "barrels"]:
		for i in range(map[key].size() - 1, -1, -1):
			if Vector2(map[key][i][0], map[key][i][1]).distance_to(p) < 22:
				map[key].remove_at(i)
				return
	for i in range(map["gates"].size() - 1, -1, -1):
		var g: Array = map["gates"][i]
		if minf(Vector2(g[0], g[1]).distance_to(p), Vector2(g[2], g[3]).distance_to(p)) < LiveMapScript.GATE_R:
			map["gates"].remove_at(i)   # портал без пары не нужен
			return
	for i in range(map["movers"].size() - 1, -1, -1):
		var m: Array = map["movers"][i]
		if Rect2(m[0], m[1], m[2], m[3]).has_point(p) or Rect2(m[0] + m[4], m[1] + m[5], m[2], m[3]).has_point(p):
			map["movers"].remove_at(i)
			return
	for i in range(map["walls"].size() - 1, -1, -1):
		var w: Array = map["walls"][i]
		if Rect2(w[0], w[1], w[2], w[3]).has_point(p):
			map["walls"].remove_at(i)
			return
	for i in range(map["belts"].size() - 1, -1, -1):
		var b: Array = map["belts"][i]
		if Rect2(b[0], b[1], b[2], b[3]).has_point(p):
			map["belts"].remove_at(i)
			return


func _validate() -> String:
	for s in map["spawns"]:
		var sp := Vector2(s[0], s[1])
		for w in map["walls"]:
			if Rect2(w[0], w[1], w[2], w[3]).grow(22).has_point(sp):
				return "Точка старта внутри стены — передвиньте её."
	if _gate_a != Vector2.INF:
		return "Поставьте второй портал или отмените первый (ПКМ)."
	if _mover.has_area():
		return "Покажите, докуда едет стена, или отмените её (ПКМ)."
	return LiveMapScript.first_problem(map)


func _save() -> void:
	var n := _name_edit.text.strip_edges().validate_filename()
	if n == "":
		_status.text = "Введите название карты."
		return
	var err := _validate()
	if err != "":
		_status.text = err
		return
	map["name"] = n
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open("%s/%s.json" % [DIR, n], FileAccess.WRITE)
	f.store_string(JSON.stringify(map))
	f.close()
	_status.text = tr("Сохранено: «%s». Выберите её кнопкой «Карта раундов» в меню или лобби.") % n
	_refresh_list()


func _clear() -> void:
	_cancel_step()
	map = empty_map()
	_name_edit.text = ""
	queue_redraw()


func _test() -> void:
	var err := _validate()
	if err != "":
		_status.text = err
		return
	visible = false
	test_requested.emit(map.duplicate(true))


func _close() -> void:
	visible = false
	closed.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color("161a22"))
	for x in range(0, 1281, int(GRID)):
		draw_line(Vector2(x, 0), Vector2(x, 720), Color(1, 1, 1, 0.05 if x % 80 else 0.1))
	for y in range(0, 721, int(GRID)):
		draw_line(Vector2(0, y), Vector2(1280, y), Color(1, 1, 1, 0.05 if y % 80 else 0.1))
	var wc := Color("2b3240")
	draw_rect(Rect2(0, 0, 1280, 20), wc)
	draw_rect(Rect2(0, 700, 1280, 20), wc)
	draw_rect(Rect2(0, 0, 20, 720), wc)
	draw_rect(Rect2(1260, 0, 20, 720), wc)
	LiveMapScript.sketch(self, map, 1.0)
	for w in map["walls"]:
		draw_rect(Rect2(w[0], w[1], w[2], w[3]), Color("3a4458"))
		draw_rect(Rect2(w[0], w[1], w[2], w[3]), Color(1, 1, 1, 0.15), false, 1.0)
	for b in map["boxes"]:
		draw_rect(Rect2(b[0] - 19, b[1] - 19, 38, 38), Color("8a5a2b"))
	for b in map["barrels"]:
		draw_circle(Vector2(b[0], b[1]), 15, Color("c0392b"))
	var cols := [Color("ff8a3d"), Color("3dd6ff")]
	for i in 2:
		var s: Array = map["spawns"][i]
		draw_circle(Vector2(s[0], s[1]), 20, Color(cols[i], 0.35))
		draw_string(ThemeDB.fallback_font, Vector2(s[0] - 6, s[1] + 6), "AB"[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, cols[i])
	if _gate_a != Vector2.INF:
		LiveMapScript.sketch_gate(self, _gate_a, map["gates"].size(), 1.0)
		draw_dashed_line(_gate_a, _snap(_mouse), Color(1, 1, 1, 0.5), 2.0, 8.0)
	if _mover.has_area():
		var to := _mover_shift(_mouse)
		LiveMapScript.sketch(self, {"movers": [[_mover.position.x, _mover.position.y, _mover.size.x, _mover.size.y, to.x, to.y]]}, 1.0)
	elif tool == "belt" and _drag_from != Vector2.INF:
		var b := _belt_to(_snap(_mouse))
		if not b.is_empty():
			LiveMapScript.sketch(self, {"belts": [b]}, 1.0)
	elif _drag_from != Vector2.INF:
		var r := Rect2(_drag_from, Vector2.ZERO).expand(_snap(_mouse)).abs()
		draw_rect(r, Color(1, 1, 1, 0.25))
	elif tool in ["wall", "gate", "mover", "belt"]:
		draw_circle(_snap(_mouse), 3, Color(1, 1, 1, 0.6))
