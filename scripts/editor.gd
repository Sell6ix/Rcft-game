extends Control
## Редактор арен для режимов «Раунды» (1 на 1 и 2 на 2). Карта 1280×720.
## Карты сохраняются в user://maps/<имя>.json и выбираются в меню/лобби.

signal closed
signal test_requested(map: Dictionary)

const ControlsScript := preload("res://scripts/controls.gd")
const DIR := "user://maps"
const GRID := 20.0
const SIZE := Vector2(1280, 720)
const TOOLS := [["wall", "Стена"], ["box", "Ящик"], ["barrel", "Бочка"], ["spawn0", "Старт A"], ["spawn1", "Старт B"], ["erase", "Ластик"]]

var map := {}
var tool := "wall"
var _drag_from := Vector2.INF
var _mouse := Vector2.ZERO
var _name_edit: LineEdit
var _load_btn: OptionButton
var _status: Label
var _tool_btns: Dictionary = {}


static func empty_map() -> Dictionary:
	return {"name": "", "walls": [], "boxes": [], "barrels": [], "spawns": [[110, 360], [1170, 360]]}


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
	for t in TOOLS:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		var id: String = t[0]
		b.pressed.connect(func() -> void: _set_tool(id))
		bar.add_child(b)
		_tool_btns[id] = b
	bar.add_child(VSeparator.new())
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "название карты"
	_name_edit.custom_minimum_size = Vector2(150, 0)
	bar.add_child(_name_edit)
	for pair in [["Сохранить", _save], ["Очистить", _clear], ["Играть с ботом", _test], ["Выход", _close]]:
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
	_load_btn.item_selected.connect(_on_load_selected)
	bar.add_child(_load_btn)
	for c in bar.get_children():
		if c is Button:
			preload("res://scripts/ui_theme.gd").compact(c)
	_name_edit.add_theme_font_size_override("font_size", 15)
	_status = Label.new()
	_status.position = Vector2(12, 694)
	_status.modulate = Color(1, 1, 1, 0.7)
	add_child(_status)
	_set_tool("wall")
	_refresh_list()


func open_editor() -> void:
	_refresh_list()
	visible = true
	if ControlsScript.pad:
		_status.text = "Рисовать карту можно только мышью или тачпадом. B — выход."
		return
	_status.text = "Стена — тянуть мышью. Ящик/бочка/старт — клик. Ластик — клик по объекту. ПКМ — тоже ластик."


func _set_tool(id: String) -> void:
	tool = id
	for k in _tool_btns:
		_tool_btns[k].button_pressed = k == id


func _refresh_list() -> void:
	_load_btn.clear()
	_load_btn.add_item("Открыть карту…")
	for m in list_maps():
		_load_btn.add_item(m)


func _on_load_selected(i: int) -> void:
	if i <= 0:
		return
	var m := load_map(_load_btn.get_item_text(i))
	if not m.is_empty():
		map = m
		_name_edit.text = str(map.get("name", ""))
		_status.text = tr("Открыта карта «%s»") % _name_edit.text
		queue_redraw()


func _snap(p: Vector2) -> Vector2:
	return (p / GRID).round() * GRID


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_mouse = ev.position
		queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and ev.position.y > 40:
		if ev.button_index == MOUSE_BUTTON_RIGHT:
			_erase_at(ev.position)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			match tool:
				"wall":
					_drag_from = _snap(ev.position)
				"box":
					map["boxes"].append([ev.position.x, ev.position.y])
				"barrel":
					map["barrels"].append([ev.position.x, ev.position.y])
				"spawn0":
					map["spawns"][0] = [ev.position.x, ev.position.y]
				"spawn1":
					map["spawns"][1] = [ev.position.x, ev.position.y]
				"erase":
					_erase_at(ev.position)
		queue_redraw()
	elif ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and _drag_from != Vector2.INF:
		var r := Rect2(_drag_from, Vector2.ZERO).expand(_snap(ev.position)).abs()
		if r.size.x >= GRID and r.size.y >= GRID:
			map["walls"].append([r.position.x, r.position.y, r.size.x, r.size.y])
		_drag_from = Vector2.INF
		queue_redraw()


func _erase_at(p: Vector2) -> void:
	for key in ["boxes", "barrels"]:
		for i in range(map[key].size() - 1, -1, -1):
			if Vector2(map[key][i][0], map[key][i][1]).distance_to(p) < 22:
				map[key].remove_at(i)
				return
	for i in range(map["walls"].size() - 1, -1, -1):
		var w: Array = map["walls"][i]
		if Rect2(w[0], w[1], w[2], w[3]).has_point(p):
			map["walls"].remove_at(i)
			return


func _validate() -> String:
	for s in map["spawns"]:
		var sp := Vector2(s[0], s[1])
		for w in map["walls"]:
			if Rect2(w[0], w[1], w[2], w[3]).grow(22).has_point(sp):
				return "Точка старта внутри стены — передвиньте её."
	return ""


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
	if _drag_from != Vector2.INF:
		var r := Rect2(_drag_from, Vector2.ZERO).expand(_snap(_mouse)).abs()
		draw_rect(r, Color(1, 1, 1, 0.25))
	elif tool == "wall":
		draw_circle(_snap(_mouse), 3, Color(1, 1, 1, 0.6))
