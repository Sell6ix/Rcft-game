extends Node
## Гараж: вкладки справа, живой танк, ник и комплекты слева. Плитки показывают сам танк с этой деталью.

const Look := preload("res://scripts/look.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Controls := preload("res://scripts/controls.gd")
const TileScript := preload("res://scripts/garage_tile.gd")
const DrawScript := preload("res://scripts/garage_draw.gd")
const STYLES := [["pop", "Сочная"], ["comic", "Комикс"], ["table", "Настольная"], ["cartoon", "Мультяшная"], ["pixel", "Пиксельная"], ["neon", "Неоновая"], ["classic", "Простая"]]
## Вкладка → разделы: [заголовок, ключ]. skin, emblem и exhaust берутся из списков профиля, остальное из look.gd.
const TABS := [
	["Цвета", []],
	["Корпус", [["Корпус", "body"], ["Сзади", "rear"]]],
	["Башня", [["Башня", "tower"], ["Цвет башни", "tower_col"], ["Ствол", "muz"]]],
	["Раскраска", [["Раскраска", "skin"]]],
	["Наклейки", [["Наклейка на корпусе", "decal"], ["Эмблема на башне", "emblem"]]],
	["Рисунок", []],
	["Украшения", [["На башне", "deco"], ["Спутник", "pal"]]],
	["Эффекты", [["Подсветка", "glow"], ["Победа", "win"], ["Следы", "trail"], ["Вспышка выстрела", "flash"], ["Взрыв при гибели", "boom"], ["Выхлоп при ускорении", "exhaust"]]],
	["Графика", []],
]

var game: Node
var rows: VBoxContainer        # содержимое вкладки
var tab_bar: HFlowContainer
var slot_row: HBoxContainer
var preview: Control
var tab := 0
var _canvas: Control           # холст вкладки «Рисунок»
var _color := 5                # выбранный на ней цвет
var _mirror := true


func open() -> void:
	refresh()
	game.garage_panel.visible = true
	game.menu_panel.visible = false


func refresh() -> void:
	_clear(tab_bar)
	for i in TABS.size():
		var b := _btn(TABS[i][0], i == tab, true, func() -> void:
			tab = i
			refresh())
		b.custom_minimum_size = Vector2(0, 38)
		b.add_theme_font_size_override("font_size", 14)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:   # поля уже: все вкладки должны войти в одну строку
			var sb: StyleBox = tab_bar.get_theme_stylebox(st, "Button").duplicate()
			sb.content_margin_left = 9.0
			sb.content_margin_right = 9.0
			b.add_theme_stylebox_override(st, sb)
		tab_bar.add_child(b)
	_clear(slot_row)
	for i in Profile.LOOK_SLOTS:
		var b := _btn(tr("Танк %d") % (i + 1), i == Profile.look_slot, true, func() -> void:
			Profile.use_look(i)
			refresh())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_row.add_child(b)
	_clear(rows)
	match TABS[tab][0]:
		"Цвета": _colors()
		"Графика": _graphics()
		"Рисунок": _drawing()
		_:
			for s in TABS[tab][1]:
				_tiles(s[0], s[1])
	if TABS[tab][0] == "Эффекты" and Profile.fx_low:
		rows.add_child(_note("В настройках включены упрощённые эффекты: следы, вспышка и взрыв не видны вам, но видны друзьям."))
	if TABS[tab][0] in ["Корпус", "Башня"]:
		rows.add_child(_note("Форма ничего не меняет в бою. Классы, боссы и турели показывают свой корпус и свою башню." if Art.enabled() else "В простой графике у всех одинаковая форма. Другие игроки видят ваш выбор в своей графике."))
	_info()


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _set_cos(key: String, v: Variant) -> void:
	Profile.cos[key] = v
	Profile.save()
	refresh()


func _colors() -> void:
	var row := _row("Цвет")
	for hex in Profile.COLORS:
		row.add_child(_swatch(hex, hex == Profile.color, func() -> void:
			Profile.color = hex
			Profile.save()
			refresh()))
	for pair in [["Второй цвет", "accent"], ["Третий цвет", "accent2"]]:
		var key: String = pair[1]
		var r2 := _row(pair[0])
		r2.add_child(_btn("Авто", Profile.cos[key] == "", true, _set_cos.bind(key, "")))
		for hex in Profile.ACCENTS:
			r2.add_child(_swatch(hex, hex == Profile.cos[key], _set_cos.bind(key, hex)))
	rows.add_child(_note("Второй цвет — узор, украшения, следы. Третий — эмблема и вторая часть узора."))
	var nrow := _row("Номер")
	var num: int = Profile.cos["num"]
	nrow.add_child(_btn("Нет", num < 0, true, _set_cos.bind("num", -1)))
	for d in [-10, -1, 1, 10]:
		if d == 1:
			var l := Label.new()
			l.text = str(num) if num >= 0 else "–"
			l.custom_minimum_size = Vector2(44, 34)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", 20)
			nrow.add_child(l)
		nrow.add_child(_btn("%+d" % d, false, true, func() -> void:
			_set_cos("num", posmod(maxi(num, 0) + d, Look.NUMBER_MAX + 1) if num >= 0 else 1)))


## Своя эмблема. Во время рисования вкладка не пересобирается, чтобы не потерять холст и отмену.
func _drawing() -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	rows.add_child(box)
	_canvas = DrawScript.new()
	_canvas.setup(Profile.cos["own"] if Profile.cos["own"] != "" else Look.OWN_START)
	_canvas.color = _color
	_canvas.mirror = _mirror
	_canvas.painted.connect(func(s: String) -> void:
		Profile.cos["own"] = s
		var first: bool = Profile.cos["emblem"] != "own"
		Profile.cos["emblem"] = "own"
		Profile.save()
		if first:
			_sync_own())
	box.add_child(_canvas)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	box.add_child(right)
	right.add_child(UiTheme.section("Цвет", 17))
	var pal := HFlowContainer.new()
	pal.add_theme_constant_override("h_separation", 6)
	pal.add_theme_constant_override("v_separation", 6)
	right.add_child(pal)
	for i in range(1, Look.OWN_COLORS.size()):
		pal.add_child(_swatch(Look.OWN_COLORS[i], i == _color, _pick_color.bind(i)))
	var tools := HFlowContainer.new()
	tools.add_theme_constant_override("h_separation", 6)
	tools.add_theme_constant_override("v_separation", 6)
	right.add_child(tools)
	tools.add_child(_btn("Ластик", _color == 0, true, _pick_color.bind(0)))
	var mir := _btn("Зеркально", _mirror, true, Callable())
	mir.toggled.connect(func(on: bool) -> void:
		_mirror = on
		_canvas.mirror = on
		_canvas.queue_redraw())
	tools.add_child(mir)
	for a in [["Отменить", func() -> void: _canvas.step_back()], ["Очистить", func() -> void: _canvas.replace("0".repeat(Look.OWN_N * Look.OWN_N))], ["Смайлик", func() -> void: _canvas.replace(Look.OWN_START)]]:
		var b := _btn(a[0], false, true, a[1])
		b.toggle_mode = false
		tools.add_child(b)
	var show := _btn("Показывать на башне", Profile.cos["emblem"] == "own", true, Callable())
	show.set_meta("own_show", true)
	show.toggled.connect(func(on: bool) -> void:
		if on and Profile.cos["own"] == "":
			Profile.cos["own"] = _canvas.cells
		Profile.cos["emblem"] = "own" if on else "none"
		Profile.save())
	right.add_child(show)
	right.add_child(_note("Рисуйте мышью, правая кнопка стирает. Верх рисунка смотрит вперёд, туда же, куда ствол. Рисунок увидят все, с кем вы играете."))
	if Profile.cos["deco"] != "none":
		right.add_child(_note("Сейчас рисунок закрыт украшением на башне. Снять его можно на вкладке «Украшения»."))


func _pick_color(i: int) -> void:
	_color = i
	var undo: Array = _canvas.undo
	refresh()
	_canvas.undo = undo


func _sync_own() -> void:
	for b in rows.find_children("*", "Button", true, false):
		if b.has_meta("own_show"):
			b.set_pressed_no_signal(true)


func _graphics() -> void:
	var row := _row("Графика")
	for st in STYLES:
		row.add_child(_btn(st[1], Profile.gfx_style == st[0], true, func() -> void:
			game.set_gfx_style(st[0])
			refresh()))
	var mrow := _row("Музыка")
	mrow.add_child(_btn("Музыка: вкл" if Profile.music_on else "Музыка: выкл", Profile.music_on, true, func() -> void:
		Profile.music_on = not Profile.music_on
		Profile.save()
		Sfx.play_music("menu")
		refresh()))


func _tiles(title: String, key: String) -> void:
	var l := UiTheme.section(title, 17)
	rows.add_child(l)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	rows.add_child(flow)
	for e in Profile.ShopItems.list(key):
		var id: String = e[0]
		var b: Button = TileScript.new()
		b.setup(key, id, e[1], (Profile.skin if key == "skin" else str(Profile.cos[key])) == id)
		b.pressed.connect(func() -> void:
			if not Profile.owns(key + "/" + id):
				game.shop.open(key + "/" + id)
				return
			if key == "skin":
				Profile.skin = id
				Profile.save()
				refresh()
			else:
				if id == "own" and Profile.cos["own"] == "":
					Profile.cos["own"] = Look.OWN_START
				_set_cos(key, id)
			preview.demo(key))
		flow.add_child(b)


func randomize_look() -> void:
	Profile.set_look(Look.random_look())
	Profile.save()
	refresh()


func _info() -> void:
	game.garage_tokens.amount = Profile.tokens
	game.garage_tokens.refresh()
	var locked: Array = []
	var lvls: Array = Profile.UNLOCKS.keys()
	lvls.sort()
	for lvl in lvls:
		if Profile.level() < lvl:
			for id in Profile.UNLOCKS[lvl]:
				locked.append(tr("ур. %d — %s") % [lvl, Profile.display_name(id)])
	var near := 2 if Controls.touch else 4   # на телефоне текст крупнее, места меньше
	var more: int = locked.size() - near
	game.garage_info.text = tr("Уровень профиля %d · опыт %d. Опыт дают любые матчи.\n%s") % [Profile.level(), Profile.xp,
		(tr("Впереди: ") + "; ".join(locked.slice(0, near)) + (tr(" и ещё %d") % more if more > 0 else "")) if locked.size() > 0 else tr("Всё открыто!")]


func _note(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", UiTheme.MUTED)
	return l


func _row(title: String) -> HFlowContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(120, 34)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", UiTheme.MUTED)
	row.add_child(l)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	row.add_child(flow)
	rows.add_child(row)
	return flow


func _swatch(hex: String, selected: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(36, 36)
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(hex)
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(3 if selected else 1)
	sb.border_color = Color.WHITE if selected else Color(1, 1, 1, 0.25)
	for st_name in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st_name, sb)
	b.pressed.connect(cb)
	return b


func _btn(text: String, selected: bool, open_: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.button_pressed = selected
	b.disabled = not open_
	b.custom_minimum_size = Vector2(0, 34)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b
