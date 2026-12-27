extends Node
## Магазин: детали внешнего вида за жетоны, которые дают матчи, задания и достижения. Список и цены — shop_items.gd.
## Купленное хранится в профиле. Второй источник — granted: то, что выдано извне (например, дополнение Steam).
## Реальных денег здесь нет; когда они появятся, источник заполняет granted, остальной код менять не нужно.

const Items := preload("res://scripts/shop_items.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const TileScript := preload("res://scripts/garage_tile.gd")
const PreviewScript := preload("res://scripts/garage_preview.gd")
const TokenTag := preload("res://scripts/token_tag.gd")
## Отдел → разделы [заголовок, ключ]
const TABS := [
	["Раскраски", [["Раскраска", "skin"], ["Наклейка на корпусе", "decal"], ["Эмблема на башне", "emblem"]]],
	["Детали", [["Корпус", "body"], ["Башня", "tower"], ["Ствол", "muz"], ["Сзади", "rear"]]],
	["Украшения", [["На башне", "deco"], ["Спутник", "pal"], ["Подсветка", "glow"]]],
	["Эффекты", [["Победа", "win"], ["Следы", "trail"], ["Вспышка выстрела", "flash"], ["Взрыв при гибели", "boom"]]],
]

var game: Node
var panel: ColorRect
var tab := 0
var chosen := ""                # «ключ/деталь» на примерке
var play_s := 0.0               # сколько длится матч с начала или с прошлой награды
var _back_to: Control           # откуда пришли
var _preview: Control
var _balance: Control
var _name: Label
var _note: Label
var _buy: Button
var _tab_bar: HFlowContainer
var _rows: VBoxContainer
var _tiles := {}


func _process(delta: float) -> void:
	if game.phase in [game.Phase.COUNTDOWN, game.Phase.FIGHT, game.Phase.ROUND_END, game.Phase.PICK]:
		play_s += delta
	elif game.phase != game.Phase.MATCH_OVER:
		play_s = 0.0


## Жетоны за матч, за который дали amount опыта. Продолженный матч платит только за новое время.
func match_tokens(amount: int) -> int:
	var n := Items.for_match(amount, play_s)
	play_s = 0.0
	Profile.tokens += n
	return n


func open(item := "") -> void:
	if panel == null:
		_build()
	_back_to = game.garage_panel if game.garage_panel.visible else game.menu_panel
	chosen = ""
	if item != "":
		for i in TABS.size():
			if TABS[i][1].any(func(s): return s[1] == item.get_slice("/", 0)):
				tab = i
	_fill()
	_select(item)
	_back_to.visible = false
	panel.visible = true
	panel.move_to_front()


func close() -> void:
	panel.visible = false
	if _back_to == game.garage_panel:
		game.garage.open()
	else:
		game.menu_panel.visible = true
		game.refresh_shop_btn()


func _fill() -> void:
	for box in [_tab_bar, _rows]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_tiles = {}
	for i in TABS.size():
		var all: Array = Items.ITEMS.keys().filter(func(it): return TABS[i][1].any(func(s): return s[1] == it.get_slice("/", 0)))
		var b := Button.new()
		b.text = "%s  %d/%d" % [tr(TABS[i][0]), all.filter(Profile.owns).size(), all.size()]
		b.toggle_mode = true
		b.button_pressed = i == tab
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 38)
		b.pressed.connect(func() -> void:
			tab = i
			_fill()
			_select(""))
		_tab_bar.add_child(b)
	for s in TABS[tab][1]:
		_rows.add_child(UiTheme.section(s[0], 17))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		_rows.add_child(flow)
		for item in Items.ITEMS:
			if item.get_slice("/", 0) != s[1]:
				continue
			var b: Button = TileScript.new()
			b.setup(s[1], item.get_slice("/", 1), Items.name_of(item), item == chosen)
			b.pressed.connect(_select.bind(item))
			flow.add_child(b)
			_tiles[item] = b


## Примерка: на танке слева только эта деталь, остальное — как у игрока.
func _select(item: String) -> void:
	chosen = item
	for it in _tiles:
		_tiles[it].set_pressed_no_signal(it == item)
	_balance.amount = Profile.tokens
	_balance.refresh()
	_preview.look = {}
	_buy.visible = item != ""
	if item == "":
		_name.text = "Выберите деталь — танк её примерит"
		_note.text = "Жетоны дают матчи, задания дня и достижения. Всё в магазине меняет только вид танка."
		return
	var key := item.get_slice("/", 0)
	var id := item.get_slice("/", 1)
	_preview.look = Profile.look_with(key, id)
	_preview.demo(key)
	_name.text = tr(Items.name_of(item))
	var price: int = Items.ITEMS[item]
	var short := price - Profile.tokens
	_buy.disabled = false
	if Profile.owns(item):
		var on := Profile.wears(key, id)
		_buy.text = "Уже на танке" if on else "Надеть"
		_buy.disabled = on
		_note.text = "Куплено. Снять или сменить можно в гараже."
	elif short > 0:
		_buy.text = tr("Цена: %d") % price
		_buy.disabled = true
		_note.text = tr("Не хватает жетонов: %d. Их дают матчи, задания дня и достижения.") % short
	else:
		_buy.text = tr("Купить за %d") % price
		_note.text = tr("После покупки останется жетонов: %d") % -short


func _on_buy() -> void:
	var item := chosen
	if item == "":
		return
	if not Profile.owns(item):
		if not Profile.buy(item):
			return
		Sfx.play("level", null, -4.0)
	if item.begins_with("emblem/"):
		Profile.cos["deco"] = "none"   # как на примерке: украшение закрыло бы эмблему
	Profile.wear(item.get_slice("/", 0), item.get_slice("/", 1))
	_fill()
	_select(item)


func _build() -> void:
	panel = game._overlay(0.94)
	var root := VBoxContainer.new()
	root.anchor_left = 0.5     # по центру и на широком экране
	root.anchor_right = 0.5
	root.offset_left = -600
	root.offset_right = 600
	root.offset_top = 16
	root.offset_bottom = 706
	root.add_theme_constant_override("separation", 8)
	panel.add_child(root)
	var title: Label = game._make_label(32)
	title.text = "Магазин"
	root.add_child(title)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)
	var frame := UiTheme.box(Color(UiTheme.BG, 0.94), Color(1, 1, 1, 0.12), 14, 1, 16, 14)
	var lp := PanelContainer.new()
	lp.add_theme_stylebox_override("panel", frame)
	cols.add_child(lp)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	left.add_theme_constant_override("separation", 10)
	lp.add_child(left)
	_balance = TokenTag.new()
	_balance.setup(Profile.tokens, 26)
	left.add_child(_balance)
	_preview = PreviewScript.new()
	_preview.custom_minimum_size = Vector2(300, 240)
	_preview.clip_contents = true
	left.add_child(_preview)
	_name = game._make_label(22)
	_note = game._make_label(15)
	_note.modulate = Color(1, 1, 1, 0.75)
	for l in [_name, _note]:
		l.custom_minimum_size = Vector2(300, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(l)
	_buy = game._bar_button("", 300, Color("3fae5a"), _on_buy)
	_buy.custom_minimum_size.y = 50
	left.add_child(_buy)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(gap)
	var back: Button = game._bar_button("Назад", 300, Color(0.2, 0.24, 0.3), close)
	back.custom_minimum_size.y = 46
	left.add_child(back)
	var rp := PanelContainer.new()
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp.add_theme_stylebox_override("panel", frame)
	cols.add_child(rp)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	rp.add_child(right)
	_tab_bar = HFlowContainer.new()
	_tab_bar.add_theme_constant_override("h_separation", 4)
	right.add_child(_tab_bar)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 12)
	sc.add_child(_rows)
	panel.visible = false
