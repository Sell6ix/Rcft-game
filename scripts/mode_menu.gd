extends VBoxContainer
## Выбор режима — один и тот же в главном меню и в лобби: сверху «Любимые» и «Случайный режим»,
## ниже карточки, разложенные по группам. Нажатие сообщает сигналом, что с ним делать, решает экран.
## Новый режим: дописать его номер (main.MENU_MODES) в одну из SECTIONS — `--menu-test` это проверяет.

const ModeCardScript := preload("res://scripts/mode_card.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const C := preload("res://scripts/controls.gd")

const TOUR := -1   # карточка «Турнир»: не режим, открывает своё окно
const SECTIONS := [
	["Бои по раундам", [0, 3, 4, 9]],
	["Большие карты", [1, 2, 5, 6]],
	["Необычные режимы", [7, 8, 10, TOUR]],
]
const WIDTH := 1240.0
const CARD_W := 190.0
const CHIP := Vector2(150, 44)   # карточка в ряду любимых; если любимых много, остаётся только иконка
const CHIP_GAP := 8
const RANDOM_W := 235

signal picked(mode: int, lucky: bool)   # lucky — выпал случайно
signal tour_pressed

var game: Node
var cards: Dictionary = {}        # номер режима -> карточка (и TOUR)
var random_btn: Button
var pool_btn: Button
var chips: HBoxContainer
var _hint: Label
var _lobby := false
var _selected := -1
var _shown: Array = []            # какие любимые сейчас в ряду
var _last := -1                   # что выпало в прошлый раз — два раза подряд не выпадает


func setup(p_game: Node, lobby: bool) -> void:
	game = p_game
	_lobby = lobby
	custom_minimum_size.x = WIDTH
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", 8)
	_build_top()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for s in SECTIONS:
		row.add_child(_build_section(s[0], s[1]))
	refresh()


func _build_top() -> void:
	var top := HBoxContainer.new()
	top.custom_minimum_size.y = CHIP.y
	top.add_theme_constant_override("separation", CHIP_GAP)
	add_child(top)
	var cap := UiTheme.section("Любимые", 18)
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.size_flags_vertical = Control.SIZE_FILL
	top.add_child(cap)
	chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", CHIP_GAP)
	top.add_child(chips)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.modulate = Color(1, 1, 1, 0.6)
	_hint.size_flags_vertical = Control.SIZE_FILL
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_hint)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	pool_btn = Button.new()
	pool_btn.focus_mode = Control.FOCUS_NONE
	pool_btn.custom_minimum_size = Vector2(130, 0)
	pool_btn.tooltip_text = "Из каких режимов выбирать случайный."
	UiTheme.compact(pool_btn, 15)
	pool_btn.pressed.connect(func() -> void:
		Profile.random_favs = not Profile.random_favs
		Profile.save()
		game.refresh_mode_menus())
	random_btn = game._bar_button("Случайный режим", RANDOM_W, Color(0.36, 0.28, 0.12), pick_random)
	random_btn.custom_minimum_size.y = CHIP.y
	random_btn.focus_mode = Control.FOCUS_NONE
	random_btn.expand_icon = true
	random_btn.add_theme_font_size_override("font_size", 17)
	random_btn.add_theme_constant_override("icon_max_width", 26)
	random_btn.add_theme_constant_override("h_separation", 8)
	top.add_child(random_btn)
	top.add_child(pool_btn)   # читается вместе: «Случайный режим» — «из любимых»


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
		if mi == TOUR:
			c.setup("Турнир", "несколько режимов\nподряд с общим\nсчётом", "mode_tour", Color("7fa8ff"), "", 1.0, sz)
			c.pressed.connect(func() -> void: tour_pressed.emit())
		else:
			var m: Array = game.MENU_MODES[mi]
			c.setup(m[0], m[1], m[2], m[3], "", 1.0, sz)
			c.pressed.connect(func() -> void: picked.emit(mi, false))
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
	var n := favs.size()
	if _shown != favs:
		_shown = favs.duplicate()
		_fill_chips(favs)
	for i in n:
		chips.get_child(i).selected = favs[i] == selected
		chips.get_child(i).queue_redraw()
	chips.visible = n > 0
	_hint.visible = n == 0
	_hint.text = C.kt("Нажмите на звёздочку на карточке режима, и он встанет сюда")
	pool_btn.visible = n >= 2
	pool_btn.text = "из любимых" if Profile.random_favs else "из всех"
	random_btn.icon = Art.icon("mode_random")


func _fill_chips(favs: Array) -> void:
	for c in chips.get_children():
		chips.remove_child(c)
		c.queue_free()
	var n := favs.size()
	# место между подписью и кнопками справа
	var free := WIDTH - 90.0 - RANDOM_W - 130.0 - 4 * CHIP_GAP
	var w := minf(CHIP.x, floorf((free - CHIP_GAP * (n - 1)) / maxi(n, 1)))
	if w < 120.0:
		w = CHIP.y
	for mi in favs:
		var m: Array = game.MENU_MODES[mi]
		var c: Button = ModeCardScript.new()
		c.setup(m[0], m[1], m[2], m[3], "", 1.0, Vector2(w, CHIP.y))
		c.set_meta("pad_alt", toggle_fav.bind(mi))
		if w == CHIP.y:
			c.tooltip_text = m[0]
		c.pressed.connect(func() -> void: picked.emit(mi, false))
		chips.add_child(c)
	# геймпад начинает с первого любимого, а без любимых — с первой карточки
	cards[SECTIONS[0][1][0]].set_meta("pad_first", true)
	if n > 0:
		chips.get_child(0).set_meta("pad_first", true)


## Из чего выбирать: любимые (если их хотя бы два и так настроено) или все; blocked сейчас не запустить.
static func random_pool(count: int, favs: Array, only_favs: bool, blocked: Array) -> Array:
	var fit := func(mi: int) -> bool: return not blocked.has(mi)
	if only_favs and favs.size() >= 2:
		var f: Array = favs.filter(fit)
		if f.size() >= 2:
			return f
	return range(count).filter(fit)


func pick_random() -> void:
	# дуэль в лобби — только ровно вдвоём
	var blocked: Array = [3] if _lobby and game._lobby_humans().size() != 2 else []
	var pool := random_pool(game.MENU_MODES.size(), Profile.fav_modes, Profile.random_favs, blocked)
	pool.erase(_selected if _lobby else _last)
	_last = pool.pick_random()
	picked.emit(_last, true)


## Проверка `--menu-test`: группы, любимые, случайный выбор.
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
	ok.call("каждый режим ровно в одной группе", all == [TOUR] + range(n))
	ok.call("мусор в любимых", clean([3, 3, 77, -1, "x", 5.0], n) == [3, 5] and clean("x", n) == [])
	ok.call("случайный из всех", random_pool(n, [1, 2], false, []).size() == n)
	ok.call("случайный из любимых", random_pool(n, [1, 2, 3], true, [3]) == [1, 2])
	ok.call("мало любимых — из всех", random_pool(n, [1, 3], true, [3]).size() == n - 1 and random_pool(n, [1], true, []).size() == n)
	var was: Array = [Profile.fav_modes, Profile.random_favs, Profile.persist]
	Profile.persist = false
	Profile.fav_modes = [8, 1]
	Profile.random_favs = true
	refresh()
	var got: Array = []
	var take := func(mi: int, lucky: bool) -> void: got.append([mi, lucky])
	picked.connect(take)
	for i in 6:
		pick_random()
	picked.disconnect(take)
	var twice := false
	for i in range(1, got.size()):
		twice = twice or got[i][0] == got[i - 1][0]
	ok.call("не выпадает два раза подряд %s" % [got], got.size() == 6 and not twice and got.all(func(g): return g[1] and g[0] in [1, 8]))
	for k in [0, 1, 5, n]:
		Profile.fav_modes = range(k)
		refresh()
		await get_tree().process_frame
		await get_tree().process_frame
		ok.call("любимых %d: ряд помещается (%d)" % [k, size.x], size.x <= WIDTH + 0.5 and chips.get_child_count() == k)
	Profile.fav_modes = was[0]
	Profile.random_favs = was[1]
	Profile.persist = was[2]
	refresh()
	return fails[0]
