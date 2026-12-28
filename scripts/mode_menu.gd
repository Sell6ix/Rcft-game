extends VBoxContainer
## Выбор режима — один и тот же в главном меню и в лобби: сверху «Любимые», «Турнир» и «Рулетка режимов»,
## ниже карточки, разложенные по группам. Нажатие сообщает сигналом, что с ним делать, решает экран.
## Новый режим: дописать его номер (main.MENU_MODES) в одну из SECTIONS — `--menu-test` это проверяет.

const ModeCardScript := preload("res://scripts/mode_card.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const C := preload("res://scripts/controls.gd")

const TOUR := -1   # «Турнир»: не режим, открывает своё окно; стоит сверху рядом с рулеткой
const SECTIONS := [
	["Бои по раундам", [0, 3, 4, 9]],
	["Большие карты", [1, 2, 5, 6]],
	["Необычные режимы", [7, 8, 10, 11]],
]
const WIDTH := 1240.0
const LOBBY_WIDTH := 880.0      # в лобби слева колонка игроков: группы идут строками
const LOBBY_CARD := Vector2(172, 50)
const CARD_W := 190.0
const CHIP := Vector2(150, 44)   # карточка в ряду любимых; если любимых много, остаётся только иконка
const CHIP_GAP := 8
const ROULETTE_W := 240
const TOUR_W := 150

signal picked(mode: int)
signal roulette_pressed
signal tour_pressed

var game: Node
var cards: Dictionary = {}        # номер режима -> карточка (и TOUR)
var roulette_btn: Button
var chips: HBoxContainer
var _hint: Label
var _lobby := false
var _selected := -1
var _shown: Array = []            # какие любимые сейчас в ряду
var _shown_style := ""   # ширина надписей зависит от шрифта стиля
var _cap: Label
var _width := WIDTH


func setup(p_game: Node, lobby: bool) -> void:
	game = p_game
	_lobby = lobby
	_width = LOBBY_WIDTH if lobby else WIDTH
	custom_minimum_size.x = _width
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", 8)
	_build_top()
	if lobby:
		# лобби: одна панель, группа — строка «подпись + 4 карточки»
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.BG, 0.6), Color(1, 1, 1, 0.1), 12, 1, 12, 10))
		add_child(panel)
		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 10)
		panel.add_child(rows)
		for s in SECTIONS:
			rows.add_child(_build_row(s[0], s[1]))
		refresh()
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for s in SECTIONS:
		row.add_child(_build_section(s[0], s[1]))
	refresh()


func _build_row(caption: String, modes: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var head := Label.new()
	head.text = caption
	head.custom_minimum_size = Vector2(112, 0)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.size_flags_vertical = Control.SIZE_FILL
	head.add_theme_font_size_override("font_size", 15)
	head.add_theme_color_override("font_color", UiTheme.MUTED)
	row.add_child(head)
	for mi in modes:
		var c: Button = ModeCardScript.new()
		var m: Array = game.MENU_MODES[mi]
		c.setup(m[0], m[1], m[2], m[3], "", 1.0, LOBBY_CARD)
		c.pressed.connect(func() -> void: picked.emit(mi))
		c.add_star(toggle_fav.bind(mi))
		cards[mi] = c
		row.add_child(c)
	return row


func _build_top() -> void:
	var top := HBoxContainer.new()
	top.custom_minimum_size.y = CHIP.y
	top.add_theme_constant_override("separation", CHIP_GAP)
	add_child(top)
	var cap := UiTheme.section("Любимые", 18)
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.size_flags_vertical = Control.SIZE_FILL
	top.add_child(cap)
	_cap = cap
	chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", CHIP_GAP)
	top.add_child(chips)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.modulate = Color(1, 1, 1, 0.6)
	_hint.size_flags_vertical = Control.SIZE_FILL
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _lobby:
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hint.size_flags_stretch_ratio = 100.0
	top.add_child(_hint)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	var tour: Button = ModeCardScript.new()
	tour.setup("Турнир", "", "mode_tour", Color("7fa8ff"), "", 1.0, Vector2(TOUR_W, CHIP.y))
	tour.tooltip_text = "Несколько режимов подряд с общим счётом."
	tour.pressed.connect(func() -> void: tour_pressed.emit())
	cards[TOUR] = tour
	top.add_child(tour)
	roulette_btn = game._bar_button("Рулетка" if _lobby else "Рулетка режимов", 150 if _lobby else ROULETTE_W, Color("d9631e"), func() -> void: roulette_pressed.emit())
	roulette_btn.custom_minimum_size.y = CHIP.y
	roulette_btn.focus_mode = Control.FOCUS_NONE
	roulette_btn.tooltip_text = "Перед каждым матчем рулетка выбирает режим."
	roulette_btn.expand_icon = true
	roulette_btn.add_theme_constant_override("icon_max_width", 30)
	roulette_btn.add_theme_constant_override("h_separation", 10)
	top.add_child(roulette_btn)


func _build_section(caption: String, modes: Array) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.BG, 0.6), Color(1, 1, 1, 0.1), 12, 1, 8, 6 if _lobby else 8))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var head := Label.new()
	head.text = caption
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 15 if _lobby else 17)
	head.add_theme_color_override("font_color", UiTheme.MUTED)
	box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10 if _lobby else 12)
	box.add_child(grid)
	for mi in modes:
		var c: Button = ModeCardScript.new()
		var sz := Vector2(CARD_W, 60 if _lobby else 130)
		var m: Array = game.MENU_MODES[mi]
		c.setup(m[0], m[1], m[2], m[3], "", 1.0, sz)
		c.pressed.connect(func() -> void: picked.emit(mi))
		c.add_star(toggle_fav.bind(mi))
		cards[mi] = c
		grid.add_child(c)
	return panel


func toggle_fav(mi: int) -> void:
	if Profile.fav_modes.has(mi):
		Profile.fav_modes.erase(mi)
	else:
		Profile.fav_modes.append(mi)
	Profile.save()
	game.refresh_mode_menus()


## Номера из профиля: мусор и повторы выбрасываются.
static func clean(list: Variant, count: int) -> Array:
	var out: Array = []
	if list is Array:
		for v in list:
			if (v is int or v is float) and int(v) >= 0 and int(v) < count and not out.has(int(v)):
				out.append(int(v))
	return out


func refresh(selected := _selected) -> void:
	_selected = selected
	var favs: Array = Profile.fav_modes
	for mi in cards:
		cards[mi].selected = mi == selected and mi != TOUR
		cards[mi].set_fav(favs.has(mi))
	roulette_btn.icon = Art.icon("mode_random")   # до расчёта места под любимые: значок входит в ширину кнопки
	var n := favs.size()
	if _shown != favs or _shown_style != Art.style:
		_shown = favs.duplicate()
		_shown_style = Art.style
		_fill_chips(favs)
	for i in n:
		chips.get_child(i).selected = favs[i] == selected
		chips.get_child(i).queue_redraw()
	chips.visible = n > 0
	_hint.visible = n == 0
	_hint.text = C.kt("Нажмите на звёздочку на карточке режима, и он встанет сюда")


func _fill_chips(favs: Array) -> void:
	for c in chips.get_children():
		chips.remove_child(c)
		c.queue_free()
	var n := favs.size()
	# место между подписью и кнопкой справа
	# ширину надписей меряем: у «Сочной» шрифт шире
	var free := _width - ceilf(_cap.get_combined_minimum_size().x) - roulette_btn.get_combined_minimum_size().x - TOUR_W - 4 * CHIP_GAP
	var w := minf(CHIP.x, floorf((free - CHIP_GAP * (n - 1)) / maxi(n, 1)))
	var tiny := w < 120.0
	if tiny:
		w = minf(CHIP.y, w)
	for mi in favs:
		var m: Array = game.MENU_MODES[mi]
		var c: Button = ModeCardScript.new()
		c.setup(m[0], m[1], m[2], m[3], "", 1.0, Vector2(w, CHIP.y))
		c.set_meta("pad_alt", toggle_fav.bind(mi))
		if tiny:
			c.tooltip_text = m[0]
		c.pressed.connect(func() -> void: picked.emit(mi))
		chips.add_child(c)
	# геймпад начинает с первого любимого, а без любимых — с первой карточки
	cards[SECTIONS[0][1][0]].set_meta("pad_first", true)
	if n > 0:
		chips.get_child(0).set_meta("pad_first", true)


## Проверка `--menu-test`: группы и любимые.
func self_test() -> int:
	var fails := [0]
	var ok := func(what: String, good: bool) -> void:
		fails[0] += 0 if good else 1
		print("[menu-test] %s %s" % ["OK  " if good else "FAIL", what])
	var n: int = game.MENU_MODES.size()
	var all: Array = []
	for s in SECTIONS:
		all += s[1]
	all.sort()
	ok.call("каждый режим ровно в одной группе", all == range(n))
	ok.call("мусор в любимых", clean([3, 3, 77, -1, "x", 5.0], n) == [3, 5] and clean("x", n) == [])
	var was: Array = [Profile.fav_modes, Profile.persist]
	Profile.persist = false
	for k in [0, 1, 5, n]:
		Profile.fav_modes = range(k)
		refresh()
		await get_tree().process_frame
		await get_tree().process_frame
		ok.call("любимых %d: ряд помещается (%d)" % [k, size.x], size.x <= _width + 0.5 and chips.get_child_count() == k)
	Profile.fav_modes = was[0]
	Profile.persist = was[1]
	refresh()
	return fails[0]
