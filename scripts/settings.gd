extends ColorRect
## Окно «Настройки»: громкость, управление (переназначение клавиш), подсказки.

const C := preload("res://scripts/controls.gd")

var game: Node
var _sliders: Dictionary = {}
var _bind_btns: Dictionary = {}
var _waiting := ""         # действие, для которого ждём новую клавишу
var _hints_btn: Button
var _info: Label
var _gfx: Dictionary = {}   # ключ → кнопка
const UI_STEPS := [0.8, 0.9, 1.0, 1.1, 1.2, 1.3]
const FPS_STEPS := [0, 30, 60, 120, 144, 240]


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
	left.add_theme_constant_override("separation", 8)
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
	_head(left, "Экран, графика и язык")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	var gb := func(key: String, cb: Callable) -> void:
		var b := _btn(grid, "", func() -> void:
			cb.call()
			Profile.save()
			game.apply_graphics()
			_refresh())
		b.custom_minimum_size = Vector2(218, 36)
		b.add_theme_font_size_override("font_size", 15)
		_gfx[key] = b
	gb.call("full", func() -> void: game._toggle_fullscreen())
	gb.call("lang", func() -> void: game.set_language("en" if Profile.lang == "ru" else "ru"))
	gb.call("fps", func() -> void: Profile.fps_cap = FPS_STEPS[(FPS_STEPS.find(Profile.fps_cap) + 1) % FPS_STEPS.size()])
	gb.call("vsync", func() -> void: Profile.vsync = not Profile.vsync)
	gb.call("fx", func() -> void: Profile.fx_low = not Profile.fx_low)
	gb.call("shake", func() -> void: Profile.shake_on = not Profile.shake_on)
	gb.call("showfps", func() -> void: Profile.show_fps = not Profile.show_fps)
	gb.call("killcam", func() -> void: Profile.killcam_on = not Profile.killcam_on)
	gb.call("cb", func() -> void: Profile.colorblind = not Profile.colorblind)
	gb.call("uiscale", func() -> void:
		var i := UI_STEPS.find(snappedf(Profile.ui_scale, 0.1))
		Profile.ui_scale = UI_STEPS[(i + 1) % UI_STEPS.size()])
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
	_hints_btn.text = tr("Подсказки к режимам: %s") % tr("вкл" if Profile.hints_on else tr("выкл"))
	if _gfx.is_empty():
		return
	var on := func(v: bool) -> String: return tr("вкл") if v else tr("выкл")
	_gfx["full"].text = tr("Полный экран (F11)")
	_gfx["lang"].text = "Язык / Language: " + ("Русский" if Profile.lang == "ru" else "English")
	_gfx["lang"].auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_gfx["fps"].text = tr("Лимит FPS: %s") % (tr("нет") if Profile.fps_cap == 0 else str(Profile.fps_cap))
	_gfx["vsync"].text = tr("Верт. синхр.: %s") % on.call(Profile.vsync)
	_gfx["fx"].text = tr("Эффекты: %s") % (tr("простые") if Profile.fx_low else tr("полные"))
	_gfx["shake"].text = tr("Тряска экрана: %s") % on.call(Profile.shake_on)
	_gfx["showfps"].text = tr("Счётчик FPS: %s") % on.call(Profile.show_fps)
	_gfx["killcam"].text = tr("Повтор гибели: %s") % on.call(Profile.killcam_on)
	_gfx["cb"].text = tr("Для дальтоников: %s") % on.call(Profile.colorblind)
	_gfx["cb"].tooltip_text = tr("Цвета, различимые при любом типе дальтонизма, значки-фигуры над танками\nи обводка у вражеских снарядов")
	_gfx["uiscale"].text = tr("Размер интерфейса: %d%%") % int(round(Profile.ui_scale * 100.0))
	_gfx["uiscale"].tooltip_text = tr("Размер игрового интерфейса: счёт, способность, мини-карта, ники над танками")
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
