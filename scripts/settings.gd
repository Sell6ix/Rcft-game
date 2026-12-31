extends ColorRect
## Окно «Настройки»: громкость, управление (переназначение клавиш), подсказки.

const C := preload("res://scripts/controls.gd")

var game: Node
var _sliders: Dictionary = {}
var _bind_btns: Dictionary = {}
var _waiting := ""         # действие, для которого ждём новую клавишу
var _hints_btn: Button
var _direct_note: Label
var _info: Label
var _gfx: Dictionary = {}   # ключ → кнопка
var _pages: Array = []
var _tabs: Dictionary = {}  # название страницы → вкладка
var _mute_box: VBoxContainer
const UI_STEPS := [0.8, 0.9, 1.0, 1.1, 1.2, 1.3]
var _touch_how: Label
const STICK_STEPS := [0.8, 1.0, 1.2, 1.4]
const FPS_STEPS := [0, 30, 60, 120, 144, 240]


func _ready() -> void:
	color = Color(0.04, 0.05, 0.08, 0.97)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	# колонка по центру: заголовок, слева вкладки, справа страница, внизу «Готово»
	var col := VBoxContainer.new()
	col.anchor_left = 0.5
	col.anchor_right = 0.5
	# высота окна не больше 660: на высоких экранах не остаётся пустой простыни
	col.anchor_top = 0.5
	col.anchor_bottom = 0.5
	col.offset_left = -520
	col.offset_right = 520
	col.offset_top = -330
	col.offset_bottom = 330
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.add_theme_constant_override("separation", 14)
	add_child(col)
	var title := Label.new()
	title.text = "Настройки"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	col.add_child(body)
	var tabs := VBoxContainer.new()
	tabs.custom_minimum_size = Vector2(220, 0)
	tabs.add_theme_constant_override("separation", 6)
	body.add_child(tabs)
	var page_box := PanelContainer.new()
	page_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(page_box)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_box.add_child(scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	var group := ButtonGroup.new()
	var add_page := func(name: String) -> VBoxContainer:
		var pg := VBoxContainer.new()
		pg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pg.add_theme_constant_override("separation", 10)
		pg.visible = _pages.is_empty()
		pages.add_child(pg)
		var tb := Button.new()
		tb.text = name
		tb.toggle_mode = true
		tb.button_group = group
		tb.button_pressed = _pages.is_empty()
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.custom_minimum_size = Vector2(220, 46)
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 19)
		tb.toggled.connect(func(on: bool) -> void:
			if on:
				for p2 in _pages:
					p2.visible = p2 == pg
				scroll.scroll_vertical = 0)
		tabs.add_child(tb)
		_tabs[name] = tb
		_pages.append(pg)
		return pg
	# --- Звук ---
	var snd: VBoxContainer = add_page.call("Звук")
	_head(snd, "Громкость")
	for spec in [["vol_master", "Общая громкость"], ["vol_music", "Музыка"], ["vol_sfx", "Эффекты"]]:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = spec[1]
		l.custom_minimum_size = Vector2(220, 0)
		l.add_theme_font_size_override("font_size", 18)
		row.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.custom_minimum_size = Vector2(320, 34)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.focus_mode = Control.FOCUS_NONE
		var key: String = spec[0]
		sl.value_changed.connect(func(v: float) -> void:
			Profile.set(key, v)
			Sfx.apply_volumes()
			Profile.save())
		row.add_child(sl)
		snd.add_child(row)
		_sliders[key] = sl
	# --- Экран и графика ---
	var gfx: VBoxContainer = add_page.call("Экран и графика")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	var gb := func(parent: Control, key: String, cb: Callable) -> void:
		var b := _btn(parent, "", func() -> void:
			cb.call()
			Profile.save()
			game.apply_graphics()
			_refresh())
		b.custom_minimum_size = Vector2(340, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		_gfx[key] = b
	_head(gfx, "Экран")
	gfx.add_child(grid)
	if not C.touch:
		gb.call(grid, "full", func() -> void: game._toggle_fullscreen())
	gb.call(grid, "uiscale", func() -> void:
		var i := UI_STEPS.find(snappedf(Profile.ui_scale, 0.1))
		Profile.ui_scale = UI_STEPS[(i + 1) % UI_STEPS.size()])
	gb.call(grid, "fps", func() -> void: Profile.fps_cap = FPS_STEPS[(FPS_STEPS.find(Profile.fps_cap) + 1) % FPS_STEPS.size()])
	if not C.touch:
		gb.call(grid, "vsync", func() -> void: Profile.vsync = not Profile.vsync)
	gb.call(grid, "showfps", func() -> void: Profile.show_fps = not Profile.show_fps)
	_head(gfx, "Картинка")
	var grid2 := GridContainer.new()
	grid2.columns = 2
	grid2.add_theme_constant_override("h_separation", 10)
	grid2.add_theme_constant_override("v_separation", 8)
	gfx.add_child(grid2)
	gb.call(grid2, "style", func() -> void:
		var ids: Array = game.GarageScript.STYLES.map(func(e): return e[0])
		game.set_gfx_style(ids[(ids.find(Profile.gfx_style) + 1) % ids.size()]))
	gb.call(grid2, "fx", func() -> void: Profile.fx_low = not Profile.fx_low)
	gb.call(grid2, "shake", func() -> void: Profile.shake_on = not Profile.shake_on)
	gb.call(grid2, "cb", func() -> void: Profile.colorblind = not Profile.colorblind)
	# --- Управление ---
	var ctl: VBoxContainer = add_page.call("Управление")
	if C.touch:
		_touch_page(ctl, gb)
	else:
		_keys_page(ctl)
	# --- Язык и подсказки ---
	var misc: VBoxContainer = add_page.call("Язык и подсказки")
	_head(misc, "Язык")
	gb.call(misc, "lang", func() -> void: game.set_language("en" if Profile.lang == "ru" else "ru"))
	_head(misc, "Подсказки")
	_hints_btn = _btn(misc, "", func() -> void:
		Profile.hints_on = not Profile.hints_on
		Profile.save()
		_refresh())
	_btn(misc, "Показать подсказки заново", func() -> void:
		Profile.hints_seen = []
		Profile.hints_on = true
		Profile.save()
		_info.text = "Подсказки к режимам покажутся снова при следующем запуске."
		_refresh())
	for b2 in [_gfx["lang"], _hints_btn, misc.get_child(misc.get_child_count() - 1)]:
		(b2 as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		(b2 as Button).custom_minimum_size = Vector2(360, 42)
	_head(misc, "Игра по коду")
	gb.call(misc, "direct", func() -> void: Profile.direct_on = not Profile.direct_on)
	(_gfx["direct"] as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	(_gfx["direct"] as Button).custom_minimum_size = Vector2(360, 42)
	_direct_note = Label.new()
	_direct_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_direct_note.custom_minimum_size = Vector2(600, 0)
	_direct_note.add_theme_font_size_override("font_size", 15)
	_direct_note.modulate = Color(1, 1, 1, 0.75)
	misc.add_child(_direct_note)
	# --- Фразы ---
	var say: VBoxContainer = add_page.call("Фразы")
	_head(say, "Фразы и смайлики других игроков")
	gb.call(say, "emotes", func() -> void: Profile.emotes_on = not Profile.emotes_on)
	(_gfx["emotes"] as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_mute_box = VBoxContainer.new()
	_mute_box.add_theme_constant_override("separation", 8)
	say.add_child(_mute_box)
	# --- низ: сообщение и «Готово» ---
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	col.add_child(foot)
	_info = Label.new()
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info.modulate = Color(1, 0.9, 0.5)
	foot.add_child(_info)
	var close := Button.new()
	close.text = "Готово"
	close.custom_minimum_size = Vector2(200, 50)
	close.add_theme_font_size_override("font_size", 20)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void:
		_waiting = ""
		visible = false)
	foot.add_child(close)


func _keys_page(ctl: VBoxContainer) -> void:
	_head(ctl, "Клавиши — нажмите на кнопку, затем новую клавишу")
	var kgrid := GridContainer.new()
	kgrid.columns = 4
	kgrid.add_theme_constant_override("h_separation", 12)
	kgrid.add_theme_constant_override("v_separation", 6)
	ctl.add_child(kgrid)
	for action in C.ACTIONS:
		var l2 := Label.new()
		l2.text = C.ACTIONS[action][0]
		l2.custom_minimum_size = Vector2(190, 0)
		l2.add_theme_font_size_override("font_size", 16)
		kgrid.add_child(l2)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 36)
		b.focus_mode = Control.FOCUS_NONE
		var act: String = action
		b.pressed.connect(func() -> void:
			_waiting = act
			_refresh())
		kgrid.add_child(b)
		_bind_btns[action] = b
	var rb := _btn(ctl, "Сбросить клавиши", func() -> void:
		C.reset()
		_refresh())
	rb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_head(ctl, "Геймпад")
	var pad := Label.new()
	pad.text = C.PAD_HINT
	pad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pad.custom_minimum_size = Vector2(600, 0)
	pad.add_theme_font_size_override("font_size", 15)
	pad.modulate = Color(1, 1, 1, 0.75)
	ctl.add_child(pad)


## Телефон: вместо клавиш — размер стиков, вибрация и памятка.
func _touch_page(ctl: VBoxContainer, gb: Callable) -> void:
	_head(ctl, "Стики и кнопки")
	gb.call(ctl, "auto", func() -> void: Profile.aim_auto = not Profile.aim_auto)
	gb.call(ctl, "float", func() -> void: Profile.stick_float = not Profile.stick_float)
	gb.call(ctl, "stick", func() -> void:
		Profile.stick_k = STICK_STEPS[(STICK_STEPS.find(snappedf(Profile.stick_k, 0.1)) + 1) % STICK_STEPS.size()])
	gb.call(ctl, "vibro", func() -> void: Profile.vibro_on = not Profile.vibro_on)
	_head(ctl, "Как играть")
	var how := Label.new()
	_touch_how = how
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size = Vector2(600, 0)
	how.add_theme_font_size_override("font_size", 18)
	ctl.add_child(how)


func _head(box: Control, t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(1, 0.8, 0.35))
	box.add_child(l)


func _btn(box: Control, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(360, 38)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17)
	if cb.is_valid():
		b.pressed.connect(cb)
	box.add_child(b)
	return b


func open(tab := "") -> void:
	if tab != "":
		_tabs[tab].button_pressed = true
	_waiting = ""
	_info.text = ""
	for key in _sliders:
		_sliders[key].set_value_no_signal(float(Profile.get(key)))
	visible = true
	_refresh()
	_fill_mutes()


func _refresh() -> void:
	_hints_btn.text = tr("Подсказки к режимам: %s") % tr("вкл" if Profile.hints_on else tr("выкл"))
	if _gfx.is_empty():
		return
	var on := func(v: bool) -> String: return tr("вкл") if v else tr("выкл")
	_gfx["lang"].text = "Язык / Language: " + ("Русский" if Profile.lang == "ru" else "English")
	_gfx["lang"].auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_gfx["fps"].text = tr("Лимит FPS: %s") % (tr("нет") if Profile.fps_cap == 0 else str(Profile.fps_cap))
	if C.touch:
		_gfx["stick"].text = tr("Размер стиков: %d%%") % int(round(Profile.stick_k * 100.0))
		_gfx["auto"].text = tr("Прицел: %s") % (tr("сам наводится на врага") if Profile.aim_auto else tr("вручную, правым стиком"))
		_gfx["float"].text = tr("Плавающий джойстик: %s") % on.call(Profile.stick_float)
		_touch_how.text = "\n".join([tr("Левый стик — езда: куда показали, туда танк и едет."),
			tr("Красная кнопка — огонь: держите её, танк целится сам. Повели палец в сторону — целитесь вы.") if Profile.aim_auto else tr("Правый стик — прицел. Дотянули до красного круга — огонь."),
			tr("Стик появляется там, куда вы поставили палец.") if Profile.stick_float else tr("Стик стоит на одном месте."),
			tr("Если подержать палец на кнопке в меню, появится подсказка."), tr("«Назад» на телефоне открывает и закрывает паузу.")])
		_gfx["vibro"].text = tr("Вибрация кнопок: %s") % on.call(Profile.vibro_on)
	else:
		_gfx["full"].text = tr("Полный экран (F11)")
		_gfx["vsync"].text = tr("Верт. синхр.: %s") % on.call(Profile.vsync)
	for st in game.GarageScript.STYLES:
		if st[0] == Profile.gfx_style:
			_gfx["style"].text = tr("Графика: %s") % tr(st[1]).to_lower()
	_gfx["style"].disabled = game.phase != game.Phase.MENU   # посреди боя карта осталась бы в старом стиле
	_gfx["fx"].text = tr("Эффекты: %s") % (tr("простые") if Profile.fx_low else tr("полные"))
	_gfx["shake"].text = tr("Тряска экрана: %s") % on.call(Profile.shake_on)
	_gfx["showfps"].text = tr("Счётчик FPS: %s") % on.call(Profile.show_fps)
	_gfx["emotes"].text = tr("Показывать фразы: %s") % on.call(Profile.emotes_on)
	_gfx["direct"].text = tr("Прямое соединение: %s") % on.call(Profile.direct_on)
	_direct_note.text = tr("Меньше задержка, но игроки, вошедшие по коду, могут узнать IP-адреса друг друга. Выключено — игра идёт через сервер. Действует со следующей комнаты.")
	if Net.mode == "relay":
		_direct_note.text += "\n" + tr("Сейчас игра идёт: %s") % Net.way()
	_gfx["cb"].text = tr("Для дальтоников: %s") % on.call(Profile.colorblind)
	_gfx["cb"].tooltip_text = tr("Цвета, различимые при любом типе дальтонизма, значки-фигуры над танками\nи обводка у вражеских снарядов")
	_gfx["uiscale"].text = tr("Размер интерфейса: %d%%") % int(round(Profile.ui_scale * 100.0))
	_gfx["uiscale"].tooltip_text = tr("Размер интерфейса: меню, окна, счёт, способность, мини-карта, ники над танками")
	for action in _bind_btns:
		var b: Button = _bind_btns[action]
		b.text = "… нажмите клавишу" if _waiting == action else C.key_name(C.primary(action))


## Кого из тех, кто сейчас в игре, не слышно. Действует до выхода в меню.
func _fill_mutes() -> void:
	for c in _mute_box.get_children():
		_mute_box.remove_child(c)
		c.queue_free()
	_head(_mute_box, "Заглушить на эту игру")
	var ids: Array = game.emotes.others()
	if game.phase != game.Phase.MENU:
		ids.append(game.emotes.BOTS)
	if ids.is_empty():
		var l := Label.new()
		l.text = "Здесь появятся игроки, когда вы зайдёте в лобби или матч."
		l.modulate = Color(1, 1, 1, 0.75)
		_mute_box.add_child(l)
	for id in ids:
		var row := HBoxContainer.new()
		_mute_box.add_child(row)
		var l2 := Label.new()
		l2.text = tr("Боты") if id == game.emotes.BOTS else str(game.names[id])
		l2.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l2.custom_minimum_size = Vector2(260, 0)
		l2.clip_text = true
		l2.add_theme_font_size_override("font_size", 18)
		row.add_child(l2)
		var b := _btn(row, "", Callable())
		var show := func() -> void: b.text = "Заглушён" if game.emotes.muted.has(id) else "Слышно"
		b.custom_minimum_size = Vector2(180, 38)
		b.pressed.connect(func() -> void:
			game.emotes.set_muted(id, not game.emotes.muted.has(id))
			show.call())
		show.call()


## Геймпад: отменить ожидание клавиши. true — если ждали.
func cancel_waiting() -> bool:
	var was := _waiting != ""
	_waiting = ""
	if was:
		_refresh()
	return was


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
