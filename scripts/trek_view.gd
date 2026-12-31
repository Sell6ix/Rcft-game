extends Control
## «Поход»: экран карты с развилками и магазин. Показывает состояние trek.gd, решений не принимает:
## выбор и покупки уходят хосту. Карточки берут на обычном экране выбора, он открывается поверх карты.

const TrekMap := preload("res://scripts/trek_map.gd")
const UiFit := preload("res://scripts/ui_fit.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const ControlsScript := preload("res://scripts/controls.gd")
const CardButtonScript := preload("res://scripts/card_button.gd")

const MAP := Rect2(0, 96, 1280, 452)
const LAND := Rect2(24, 94, 1232, 462)
const NODE := 72.0
const BOSS := 112.0
const START := Vector2(76, 322)
const SERVICE := {"tk_repair": "Ремонт +60%", "tk_armor": "Укрепление +15", "tk_spare": "Запасной танк", "reroll": "Другие карточки"}

var trek: Node
var game: Node
var _col: Control            # колонка 1280×720
var _title: Label
var _purse: Label
var _team: Control
var _land: Control           # местность под картой: своя в каждом акте
var _map: Control
var _shop: Control
var _info: Label
var _hint: Label
var _news: Label             # чем кончилось событие и чего ждать дальше
var _go: Button
var _nodes: Dictionary = {}  # "ряд/номер" -> кнопка
var _sel := -1
var _map_sig := ""
var _shop_sig := ""
var _stage_was := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg: ColorRect = preload("res://scripts/backdrop.gd").new()
	bg.color = Color(0.055, 0.07, 0.1, 0.985)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_col = Control.new()
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.anchor_left = 0.5
	_col.anchor_right = 0.5
	_col.anchor_top = 0.5
	_col.anchor_bottom = 0.5
	_col.offset_left = -640
	_col.offset_right = 640
	_col.offset_top = -360
	_col.offset_bottom = 360
	add_child(_col)
	_title = _label(Rect2(40, 16, 620, 40), 30, HORIZONTAL_ALIGNMENT_LEFT)
	_purse = _label(Rect2(660, 20, 580, 34), 21, HORIZONTAL_ALIGNMENT_RIGHT)
	_purse.add_theme_color_override("font_color", UiTheme.ACCENT)
	_team = Control.new()
	_place(_team, Rect2(40, 60, 1200, 30))
	_team.draw.connect(_draw_team)
	_land = Control.new()
	_place(_land, LAND)
	_land.clip_contents = true
	_land.draw.connect(_draw_land)
	_map = Control.new()
	_place(_map, MAP)
	_map.draw.connect(_draw_map)
	_shop = Control.new()
	_place(_shop, Rect2(0, 108, 1280, 480))
	_info = _label(Rect2(40, 566, 900, 40), 25, HORIZONTAL_ALIGNMENT_LEFT)
	_hint = _label(Rect2(40, 604, 900, 80), 18, HORIZONTAL_ALIGNMENT_LEFT)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_hint.add_theme_color_override("font_color", UiTheme.MUTED)
	_news = _label(Rect2(40, 684, 1200, 28), 18, HORIZONTAL_ALIGNMENT_LEFT)
	_news.add_theme_color_override("font_color", Color("ffd84a"))
	_go = Button.new()
	_go.add_theme_font_size_override("font_size", 24)
	_go.focus_mode = Control.FOCUS_NONE
	_place(_go, Rect2(980, 582, 260, 64))
	_go.mouse_filter = Control.MOUSE_FILTER_STOP
	_go.pressed.connect(_on_go)
	_go.set_meta("pad_back", "focus")   # B не должен случайно закрывать магазин
	game._style_bar(_go, Color("3fae5a"))


func _place(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_child(c)


func _label(r: Rect2, fs: int, al: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.horizontal_alignment = al
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = false
	_place(l, r)
	return l


func _me() -> int:
	return multiplayer.get_unique_id()


# ---------- Обновление ----------

func refresh() -> void:
	var show: bool = trek.on and trek.stage in ["pick", "map", "shop"]
	if show and not visible:
		move_to_front()
		if game.pick_panel.visible:
			game.pick_panel.move_to_front()
		if game.pause_panel.visible:
			game.pause_panel.move_to_front()
	visible = show
	if not show:
		_stage_was = ""
		return
	var shopping: bool = trek.stage == "shop"
	_map.visible = not shopping
	_land.visible = not shopping
	_shop.visible = shopping
	_title.text = tr("Поход: акт %d") % trek.act + (tr(" из %d") % trek.acts if trek.acts > 0 else "") + ("   ·   " + tr(trek.DANGERS[trek.danger - 1][0]) if trek.danger > 1 else "")
	_news.text = "" if shopping else (trek.news_text() + "  " + trek.omen_text()).strip_edges()
	_purse.text = tr("Запчасти: %d     Запасных танков: %d") % [int(trek.parts.get(_me(), 0)), trek.spares]
	if _stage_was != trek.stage:
		game.pad_nav.restart()   # новый экран: подсветка снова на первом месте
		_stage_was = trek.stage
		_sel = -1
	if shopping:
		_fill_shop()
	else:
		_fill_map()
	_team.queue_redraw()
	_refresh_info()


func _process(_delta: float) -> void:
	if visible:
		_map.queue_redraw()
		if trek.left > 0.0:
			_refresh_info()


# ---------- Карта ----------

func spot(r: int, i: int) -> Vector2:
	var x := 214.0 + r * 184.0 if r < TrekMap.ROWS else 1184.0
	var n: int = trek.rows[r].size()
	return Vector2(x, MAP.size.y * 0.5 - 8.0 + (i - (n - 1) / 2.0) * (128.0 if n < 4 else 103.0)) if r < TrekMap.ROWS else Vector2(x - 20.0, START.y - MAP.position.y)


func _fill_map() -> void:
	var sig := "%d/%d" % [trek.act, trek.rows.hash()]
	if sig != _map_sig:
		_map_sig = sig
		_land.queue_redraw()
		_look = []
		for k in _nodes:
			_nodes[k].queue_free()
		_nodes.clear()
		for r in trek.rows.size():
			for i in trek.rows[r].size():
				_add_node(r, i)
	var open: Array = trek.options() if trek.stage == "map" else []
	for r in trek.rows.size():
		for i in trek.rows[r].size():
			var b: Button = _nodes["%d/%d" % [r, i]]
			b.disabled = not (r == trek.row + 1 and open.has(i))
			if not b.disabled and i == open[0]:
				b.set_meta("pad_first", true)
	if _sel < 0 and open.size() == 1:
		_sel = open[0]


func _add_node(r: int, i: int) -> void:
	var b := Button.new()
	var d := BOSS if r == TrekMap.ROWS else NODE
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.size = Vector2(d, d)
	b.position = spot(r, i) - b.size / 2.0
	b.set_meta("rc", [r, i])
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_entered.connect(func() -> void: _hover(r, i, true))
	b.mouse_exited.connect(func() -> void: _hover(r, i, false))
	b.pressed.connect(_press.bind(r, i))
	if game.ControlsScript.touch:   # пальцем не навести: касание рассказывает и про дальние остановки
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed:
				_hover(r, i, true))
	b.set_meta("pad_focus", func() -> void:
		if _sel != i:
			_press(r, i))
	_map.add_child(b)
	_nodes["%d/%d" % [r, i]] = b


var _look := []   # на какую остановку навели мышь: можно прочитать и про дальние


func _hover(r: int, i: int, on: bool) -> void:
	if not on and game.ControlsScript.touch:
		return   # палец убрали — рассказ остаётся до следующего касания
	_look = [r, i] if on else []
	_refresh_info()


## Первое нажатие выбирает и рассказывает, второе — едет.
func _press(r: int, i: int) -> void:
	if trek.stage != "map" or r != trek.row + 1 or not trek.options().has(i):
		return
	Sfx.play("ui_hover", null, -8.0)
	if _sel == i:
		_on_go()
		return
	_sel = i
	_refresh_info()


func _on_go() -> void:
	if trek.stage == "map" and _sel >= 0:
		Sfx.play("card_pick")
		trek.vote(_sel)
	elif trek.stage == "shop":
		trek.ready_shop()


func _names(ids: Array) -> String:
	return ", ".join(ids.map(func(id): return str(game._player_name(id))))


func _refresh_info() -> void:
	var sec: String = tr("  Осталось %d с") % int(ceil(trek.left)) if trek.left > 0.0 else ""
	if trek.stage == "shop":
		var wait: Array = trek.humans().filter(func(h): return not trek.shop.get(h, {"ready": true})["ready"])
		var mine: bool = trek.shop.get(_me(), {"ready": true})["ready"]
		_info.text = tr("Магазин") if not mine else tr("Ждём: %s") % _names(wait) + sec
		_hint.text = tr("Покупайте что угодно и сколько хватит запчастей. Непотраченное пригодится дальше.") + ("" if mine else sec)
		_go.visible = true
		_go.disabled = mine
		_go.text = "Готово"
		return
	if trek.stage == "pick":
		var who: Array = trek.picking()
		_go.visible = false
		_info.text = tr("Ждём: %s") % _names(who) if not who.is_empty() and arena_offers_empty() else ""
		_hint.text = ""
		return
	var at: Array = _look if not _look.is_empty() else ([trek.row + 1, _sel] if _sel >= 0 else [])
	var voted: bool = trek.votes.has(_me())
	_go.visible = true
	_go.disabled = _sel < 0 or (voted and int(trek.votes[_me()]) == _sel)
	if game.ControlsScript.touch and not _look.is_empty() and _look != [trek.row + 1, _sel]:
		_go.disabled = true   # читают про дальнюю остановку: туда ещё не едут
	_go.text = "В путь" if trek.humans().size() < 2 else ("Голос отдан" if voted and int(trek.votes[_me()]) == _sel else "Голосовать")
	if at.is_empty() or at[0] >= trek.rows.size() or at[1] >= trek.rows[at[0]].size():
		_info.text = "Куда едем?"
		_hint.text = game.ControlsScript.kt("Выберите одну из подсвеченных остановок. Наведите на любую, чтобы узнать, что там.") + sec
		return
	var t := describe(trek.rows[at[0]][at[1]])
	_info.text = t[0]
	_hint.text = t[1] + sec


func arena_offers_empty() -> bool:
	return trek.arena.my_offers.is_empty()


## [заголовок, что там и что дадут].
func describe(n: Dictionary) -> Array:
	var k: String = n["k"]
	var pay: int = trek.pay_for(_me(), k)
	match k:
		"fight":
			return [tr("Бой: %s") % tr(TrekMap.FIGHTS[n["v"]]["name"]), tr(TrekMap.FIGHTS[n["v"]]["hint"]) + "\n" + tr("Награда: карточка, запчасти: %d.") % pay]
		"elite":
			return [tr("Элита: %s") % tr(TrekMap.FIGHTS[n["v"]]["name"]), tr("Сильный отряд с командиром. %s") % tr(TrekMap.FIGHTS[n["v"]]["hint"]) + "\n" + tr("Награда: две карточки, запчасти: %d.") % pay]
		"boss":
			var b: Array = trek.boss_text(n["v"])
			return [tr("Босс акта: %s") % tr(b[0]), tr(b[1]) + "\n" + tr("Награда: редкая карточка, полный ремонт, запчасти: %d.") % pay]
	return [tr(TrekMap.KINDS[k][0]), tr(TrekMap.KINDS[k][1])]


# ---------- Рисование карты ----------

func _draw_land() -> void:
	var r := Rect2(Vector2.ZERO, LAND.size)
	if Art.enabled():
		Art.draw_ground(_land, r, (trek.act - 1) % 3, 40 + trek.act)
		_land.draw_rect(r, Color(0.05, 0.06, 0.1, 0.35 if Art.style == "neon" else 0.62))
	else:
		_land.draw_rect(r, Color(0.1, 0.12, 0.17))
	_land.draw_rect(r.grow(-2.0), Color("15111c"), false, 4.0)
	_land.draw_rect(r.grow(-5.0), Color(1, 1, 1, 0.12), false, 2.0)


func _on_path(r: int, i: int) -> bool:
	return trek.path.any(func(p): return p[0] == r and p[1] == i)


func _draw_map() -> void:
	if trek.rows.is_empty():
		return
	var open: Array = trek.options() if trek.stage == "map" else []
	var start := START - MAP.position
	for i in trek.rows[0].size():
		_trail(start, spot(0, i), trek.row < 0 and open.has(i), _on_path(0, i))
	for r in trek.rows.size() - 1:
		for i in trek.rows[r].size():
			for j in trek.rows[r][i]["to"]:
				_trail(spot(r, i), spot(r + 1, j), r == trek.row and i == trek.col and open.has(j), _on_path(r, i) and _on_path(r + 1, j))
	_map.draw_circle(start, 25.0, Color("15111c"))
	_map.draw_circle(start, 21.0, Color("7ee081") if trek.row < 0 else Color("4c5568"))
	var f := start + Vector2(-5, 11)
	_map.draw_line(f, f - Vector2(0, 23), Color("15111c"), 4.0)
	_map.draw_colored_polygon(PackedVector2Array([f - Vector2(0, 24), f + Vector2(15, -18), f - Vector2(0, 11)]), Color("15111c"))
	for r in trek.rows.size():
		for i in trek.rows[r].size():
			_draw_node(r, i, open.has(i) and r == trek.row + 1)


## Тропа пунктиром: пройденная — зелёная, открытая — жёлтая, остальные — серые.
func _trail(a: Vector2, b: Vector2, open: bool, walked: bool) -> void:
	var col := Color("7ee081") if walked else (Color("ffd84a") if open else Color(1, 1, 1, 0.38))
	var dir := (b - a).normalized()
	var from := a + dir * 44.0
	var length := maxf(0.0, a.distance_to(b) - 88.0)
	var shift := fmod(Time.get_ticks_msec() * 0.02, 18.0) if open else 0.0
	var x := shift - 18.0
	while x < length:
		var s := maxf(0.0, x)
		var e := minf(length, x + 10.0)
		if e > s:
			_map.draw_line(from + dir * s, from + dir * e, col, 5.0 if open or walked else 3.0)
		x += 18.0


func _draw_node(r: int, i: int, open: bool) -> void:
	var n: Dictionary = trek.rows[r][i]
	var c := spot(r, i)
	var rad := (BOSS if r == TrekMap.ROWS else NODE) / 2.0
	var here: bool = r == trek.row and i == trek.col
	var past: bool = r <= trek.row and not here
	var hov: bool = _look == [r, i]
	var sel: bool = open and _sel == i
	var col: Color = TrekMap.KINDS[n["k"]][3]
	var ink := Color("15111c")
	if open:
		_map.draw_circle(c, rad + 8.0 + 3.0 * sin(Time.get_ticks_msec() * 0.005), Color(1, 0.85, 0.3, 0.25))
	if sel or hov or here:
		_map.draw_circle(c, rad + 5.0, Color.WHITE if sel else (Color("7ee081") if here else Color(1, 1, 1, 0.5)))
	_map.draw_circle(c, rad, ink)
	var dim := 0.45 if past and not _on_path(r, i) else (1.0 if open or here else 0.8)
	_map.draw_circle(c, rad - 4.0, Color(col.darkened(0.45) if not open else col.darkened(0.2), 1.0) * Color(dim, dim, dim))
	_map.draw_arc(c, rad - 6.0, 0, TAU, 48, Color(col, dim), 3.0)
	_icon(n, c, rad, dim)
	if _on_path(r, i) and not here:
		var q := c + Vector2(rad * 0.7, -rad * 0.7)
		_map.draw_circle(q, 12.0, ink)
		_map.draw_polyline(PackedVector2Array([q + Vector2(-6, 0), q + Vector2(-1, 5), q + Vector2(7, -5)]), Color("7ee081"), 4.0)
	# голоса: цветные фишки игроков
	var who: Array = trek.votes.keys().filter(func(id): return open and int(trek.votes[id]) == i)
	for k in who.size():
		var p := c + Vector2((k - (who.size() - 1) / 2.0) * 22.0, -rad - 12.0)
		_map.draw_circle(p, 10.0, ink)
		_map.draw_circle(p, 7.5, game.team_color(who[k]))
	var font := ThemeDB.fallback_font
	var name := tr(trek.boss_text(n["v"])[0]) if n["k"] == "boss" else (tr(TrekMap.title_of(n)))
	var tc := Color(1, 1, 1, 1.0 if open or here or sel else 0.75)
	_map.draw_string_outline(font, c + Vector2(-90, rad + 21), name, HORIZONTAL_ALIGNMENT_CENTER, 180, 17, 6, Color(0.05, 0.06, 0.09))
	_map.draw_string(font, c + Vector2(-90, rad + 21), name, HORIZONTAL_ALIGNMENT_CENTER, 180, 17, tc)


func _icon(n: Dictionary, c: Vector2, rad: float, dim: float) -> void:
	var tex: Texture2D = Art.icon(TrekMap.icon_of(n)) if Art.enabled() else null
	if n["k"] == "boss" and Art.enabled():
		var kind: String = {"twins": "twin_a"}.get(n["v"], n["v"])
		if Art.has_part("hull_boss_" + kind):
			var paint := Color(str(trek.arena.boss.KINDS[n["v"]]["color"]))
			Art.draw_part(_map, "hull_boss_" + kind, c, -PI / 2.0, 1.25, paint, 0.0)
			if Art.has_part("turret_boss_" + kind):
				Art.draw_part(_map, "turret_boss_" + kind, c, -PI / 2.0, 1.25, paint, 0.0)
			return
	if tex != null:
		var s := rad * 1.25
		_map.draw_texture_rect(tex, Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s)), false, Color(dim, dim, dim))
		return
	# «Классическая» графика: простые знаки
	var w := Color(1, 1, 1, dim)
	match str(n["k"]):
		"fight", "elite":
			for a in [-0.785, 0.785]:
				var v := Vector2.UP.rotated(a) * rad * 0.5
				_map.draw_line(c - v, c + v, w, 5.0)
			if n["k"] == "elite":
				_map.draw_arc(c, rad * 0.62, 0, TAU, 32, w, 3.0)
		"chest":
			_map.draw_rect(Rect2(c - Vector2(17, 11), Vector2(34, 24)), w, false, 4.0)
			_map.draw_line(c + Vector2(-17, -2), c + Vector2(17, -2), w, 3.0)
		"shop":
			_map.draw_arc(c, 15.0, 0, TAU, 6, w, 5.0)
			_map.draw_circle(c, 5.0, w)
		"camp":
			_map.draw_line(c + Vector2(-13, 0), c + Vector2(13, 0), w, 8.0)
			_map.draw_line(c + Vector2(0, -13), c + Vector2(0, 13), w, 8.0)
		"event":
			_map.draw_line(c + Vector2(0, -15), c + Vector2(0, 5), w, 7.0)
			_map.draw_circle(c + Vector2(0, 14), 4.5, w)
		"deal":
			_map.draw_string(ThemeDB.fallback_font, c + Vector2(-20, 13), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 38, w)
		"boss":
			_map.draw_circle(c - Vector2(0, 5), 22.0, w)
			_map.draw_rect(Rect2(c + Vector2(-11, 10), Vector2(22, 14)), w)
			for x in [-8.0, 8.0]:
				_map.draw_circle(c + Vector2(x, -5), 6.0, Color("15111c"))


## Полоски здоровья команды: по ним решают, куда ехать.
func _draw_team() -> void:
	var font := ThemeDB.fallback_font
	var x := 0.0
	for id in trek.team():
		var k: float = clampf(float(trek.hp.get(id, 1.0)), 0.0, 1.0)
		var full: float = float(game.stats.get(id, {}).get("max_hp", 100.0))
		var nm: String = str(game._player_name(id)).left(14)
		var col: Color = game.team_color(id)
		var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		_team.draw_string(font, Vector2(x, 20), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
		x += w + 10.0
		_team.draw_rect(Rect2(x, 7, 170, 16), Color("15111c"))
		_team.draw_rect(Rect2(x + 2, 9, 166.0 * k, 12), Color("7ee081") if k > 0.5 else (Color("ffd84a") if k > 0.25 else Color("ff5a5a")))
		var num := "%d / %d" % [int(round(full * k)), int(full)]
		_team.draw_string_outline(font, Vector2(x, 20), num, HORIZONTAL_ALIGNMENT_CENTER, 170, 14, 6, Color("15111c"))
		_team.draw_string(font, Vector2(x, 20), num, HORIZONTAL_ALIGNMENT_CENTER, 170, 14, Color.WHITE)
		x += 200.0


# ---------- Магазин ----------

func _fill_shop() -> void:
	var me := _me()
	if not trek.shop.has(me):
		return
	var items: Array = trek.shop[me]["items"]
	var sig := str([items, trek.parts.get(me, 0), trek.hp.get(me, 1.0), trek.spares, trek.shop[me]["ready"]])
	if sig == _shop_sig and _shop.get_child_count() > 0:
		return
	_shop_sig = sig
	for c in _shop.get_children():
		_shop.remove_child(c)
		c.queue_free()
	var ready: bool = trek.shop[me]["ready"]
	var cards: Array = range(items.size()).filter(func(i): return not SERVICE.has(items[i][0]))
	var rest: Array = range(items.size()).filter(func(i): return SERVICE.has(items[i][0]))
	var gap := 22.0
	var kk := 1.02
	var x := (1280.0 - cards.size() * 220.0 * kk - (cards.size() - 1) * gap) / 2.0
	for n in cards.size():
		var i: int = cards[n]
		var no: String = "Вы готовы" if ready else trek.why_not(me, i)
		var b: Button = CardButtonScript.new()
		game._set_ribbon(b, str(items[i][0]), game.cards_taken.get(me, []))
		b.setup(str(items[i][0]), "", kk)
		b.position = Vector2(x, 8)
		b.size = b.custom_minimum_size
		b.disabled = no != ""
		b.modulate = Color(1, 1, 1, 1.0 if no == "" else 0.45)
		b.pressed.connect(_buy.bind(i))
		if no == "":
			b.set_meta("pad_first", true)
		b.set_meta("item", i)
		_shop.add_child(b)
		_price(Rect2(x, 8 + b.size.y + 4, b.size.x, 30), i, items[i], no)
		x += b.size.x + gap
	var bw := 280.0
	x = (1280.0 - rest.size() * bw - (rest.size() - 1) * 16.0) / 2.0
	for i in rest:
		var no2: String = "Вы готовы" if ready else trek.why_not(me, i)
		var b2 := Button.new()
		b2.focus_mode = Control.FOCUS_NONE
		b2.position = Vector2(x, 372)
		b2.size = Vector2(bw, 50)
		b2.text = tr(SERVICE[items[i][0]])
		b2.add_theme_font_size_override("font_size", 18)
		b2.icon = Art.icon(str(items[i][0]) if items[i][0] != "reroll" else "mode_random") if Art.enabled() else null
		b2.expand_icon = true
		b2.add_theme_constant_override("icon_max_width", 34)
		b2.disabled = no2 != ""
		b2.pressed.connect(_buy.bind(i))
		b2.set_meta("item", i)
		_shop.add_child(b2)
		_price(Rect2(x, 424, bw, 28), i, items[i], no2)
		x += bw + 16.0


func _price(r: Rect2, _i: int, it: Array, no: String) -> void:
	var l := Label.new()
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 18)
	var price: String = tr("Цена: %d") % int(it[1])
	l.text = price if no == "" else (tr(no) if no != "Не хватает запчастей" else price)
	l.add_theme_color_override("font_color", UiTheme.ACCENT if no == "" else (Color("ff7a7a") if no == "Не хватает запчастей" else UiTheme.MUTED))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop.add_child(l)


func _buy(i: int) -> void:
	Sfx.play("crate")
	trek.buy(i)
