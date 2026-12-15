extends ColorRect
## Окно «Настройки»: громкость, управление (переназначение клавиш), подсказки.

const C := preload("res://scripts/controls.gd")

var game: Node
var _sliders: Dictionary = {}
var _bind_btns: Dictionary = {}
var _waiting := ""         # действие, для которого ждём новую клавишу
var _hints_btn: Button
var _info: Label


func _ready() -> void:
	color = Color(0.04, 0.05, 0.08, 0.97)
	position = Vector2.ZERO
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var title := Label.new()
	title.text = "Настройки"
	title.add_theme_font_size_override("font_size", 34)
	title.position = Vector2(0, 22)
	title.size = Vector2(1280, 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	# левая колонка — звук и подсказки
	var left := VBoxContainer.new()
	left.position = Vector2(90, 100)
	left.size = Vector2(440, 520)
	left.add_theme_constant_override("separation", 10)
	add_child(left)
	_head(left, "Звук")
	for spec in [["vol_master", "Общая громкость"], ["vol_music", "Музыка"], ["vol_sfx", "Эффекты"]]:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = spec[1]
		l.custom_minimum_size = Vector2(170, 0)
		l.add_theme_font_size_override("font_size", 17)
		row.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.custom_minimum_size = Vector2(240, 30)
		sl.focus_mode = Control.FOCUS_NONE
		var key: String = spec[0]
		sl.value_changed.connect(func(v: float) -> void:
			Profile.set(key, v)
			Sfx.apply_volumes()
			Profile.save())
		row.add_child(sl)
		left.add_child(row)
		_sliders[key] = sl
	_head(left, "Подсказки")
	_hints_btn = _btn(left, "", func() -> void:
		Profile.hints_on = not Profile.hints_on
		Profile.save()
		_refresh())
	_btn(left, "Показать подсказки заново", func() -> void:
		Profile.hints_seen = []
		Profile.hints_on = true
		Profile.save()
		_info.text = "Подсказки к режимам покажутся снова при следующем запуске."
		_refresh())
	_head(left, "Экран")
	_btn(left, "Полный экран (F11)", func() -> void: game._toggle_fullscreen())
	# правая колонка — управление
	var right := VBoxContainer.new()
	right.position = Vector2(640, 100)
	right.size = Vector2(560, 520)
	right.add_theme_constant_override("separation", 6)
	add_child(right)
	_head(right, "Управление (нажмите на кнопку и затем новую клавишу)")
	for action in C.ACTIONS:
		var row2 := HBoxContainer.new()
		var l2 := Label.new()
		l2.text = C.ACTIONS[action][0]
		l2.custom_minimum_size = Vector2(250, 0)
		l2.add_theme_font_size_override("font_size", 17)
		row2.add_child(l2)
		var b := Button.new()
		b.custom_minimum_size = Vector2(200, 34)
		b.focus_mode = Control.FOCUS_NONE
		var act: String = action
		b.pressed.connect(func() -> void:
			_waiting = act
			_refresh())
		row2.add_child(b)
		right.add_child(row2)
		_bind_btns[action] = b
	_btn(right, "Сбросить клавиши", func() -> void:
		C.reset()
		_refresh())
	var pad := Label.new()
	pad.text = C.PAD_HINT
	pad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pad.custom_minimum_size = Vector2(540, 0)
	pad.add_theme_font_size_override("font_size", 14)
	pad.modulate = Color(1, 1, 1, 0.7)
	right.add_child(pad)
	_info = Label.new()
	_info.position = Vector2(0, 600)
	_info.size = Vector2(1280, 26)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.modulate = Color(1, 0.9, 0.5)
	add_child(_info)
	var close := Button.new()
	close.text = "Готово"
	close.position = Vector2(540, 640)
	close.size = Vector2(200, 50)
	close.add_theme_font_size_override("font_size", 20)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void:
		_waiting = ""
		visible = false)
	add_child(close)


func _head(box: Control, t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 20)
	l.modulate = Color(1, 0.85, 0.5)
	box.add_child(l)


func _btn(box: Control, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(360, 38)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(cb)
	box.add_child(b)
	return b


func open() -> void:
	_waiting = ""
	_info.text = ""
	for key in _sliders:
		_sliders[key].set_value_no_signal(float(Profile.get(key)))
	visible = true
	_refresh()


func _refresh() -> void:
	_hints_btn.text = "Подсказки к режимам: %s" % ("вкл" if Profile.hints_on else "выкл")
	for action in _bind_btns:
		var b: Button = _bind_btns[action]
		b.text = "… нажмите клавишу" if _waiting == action else C.key_name(C.primary(action))


func _input(ev: InputEvent) -> void:
	if not visible or _waiting == "":
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		get_viewport().set_input_as_handled()
		if ev.physical_keycode == KEY_ESCAPE:
			_waiting = ""
		else:
			C.rebind(_waiting, ev.physical_keycode)
			_info.text = "%s — %s" % [C.ACTIONS[_waiting][0], C.key_name(ev.physical_keycode)]
			_waiting = ""
		_refresh()
