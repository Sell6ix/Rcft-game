extends "res://scripts/backdrop.gd"
## Выбор дизайна: три картинки боя, нажатая сразу примеряется на всю игру.
## Показывается один раз при первом входе и открывается из настроек (там же и прежние стили).

const STYLES := [["comic", "Комикс", "Тушь, растр и БАБАХ!"], ["table", "Настольная", "Деревянные танки на сукне"], ["pop", "Сочная", "Солнце, дорога, пруд"]]
const CARD := Vector2(372, 372)

var game: Node
var _done := Callable()
var _cards := {}
var _pics := {}   # держим у себя: картинка из локальной переменной исчезает раньше, чем её нарисуют
var _old: HBoxContainer
var _old_btns := {}


func _ready() -> void:
	color = Color(0, 0, 0, 1)
	super._ready()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var box: VBoxContainer = game._center_box(self, 16)
	var t: Label = game._make_label(38)
	t.text = "Какой дизайн вам нравится?"
	box.add_child(t)
	var l: Label = game._make_label(18)
	l.text = "Нажмите на картинку, и игра сразу изменится. Потом дизайн можно сменить в настройках."
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	box.add_child(row)
	for s in STYLES:
		_pics[s[0]] = load("res://art/ui/design_%s.jpg" % s[0])
		var b := Button.new()
		b.text = s[1]
		b.custom_minimum_size = CARD
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("phone_keep", true)
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.TRANSPARENT)
		b.draw.connect(_draw_card.bind(b, s))
		b.pressed.connect(func() -> void: _pick(s[0]))
		b.mouse_entered.connect(b.queue_redraw)
		b.mouse_exited.connect(b.queue_redraw)
		_cards[s[0]] = b
		row.add_child(b)
	_old = HBoxContainer.new()
	_old.alignment = BoxContainer.ALIGNMENT_CENTER
	_old.add_theme_constant_override("separation", 10)
	box.add_child(_old)
	var ol := Label.new()
	ol.text = "Прежние:"
	ol.add_theme_font_size_override("font_size", 17)
	_old.add_child(ol)
	for s in game.GarageScript.STYLES:
		if _cards.has(s[0]):
			continue
		var b := Button.new()
		b.text = s[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(170, 46)
		b.pressed.connect(func() -> void: _pick(s[0]))
		_old_btns[s[0]] = b
		_old.add_child(b)
	var go: Button = game._bar_button("Готово", 320, Color("3fae5a"), _close)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.custom_minimum_size.y = 62
	go.add_theme_font_size_override("font_size", 26)
	go.set_meta("pad_back", true)
	box.add_child(go)


func open(done := Callable()) -> void:
	_done = done
	_old.visible = not done.is_valid()
	visible = true
	move_to_front()
	_mark()


func _pick(id: String) -> void:
	Sfx.play("ui_click", null, -6.0)
	game.set_gfx_style(id)
	_mark()


func _mark() -> void:
	for id in _cards:
		_cards[id].queue_redraw()
	for id in _old_btns:
		_old_btns[id].button_pressed = id == Profile.gfx_style


func _close() -> void:
	visible = false
	Profile.design_offered = true
	Profile.save()
	if game.settings_panel != null:
		game.settings_panel.refresh_style()
	if _done.is_valid():
		_done.call()


func _draw_card(b: Button, s: Array) -> void:
	var on: bool = Profile.gfx_style == s[0]
	var r := Rect2(Vector2(8, 8), b.size - Vector2(16, 16))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fffaf0")
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(8 if on else 4)
	sb.border_color = Color("ffcf3d") if on else (Color("ffe9a0") if b.is_hovered() else Color("17120f"))
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(3, 7)
	b.draw_style_box(sb, r)
	var win := Rect2(r.position + Vector2(12, 12), Vector2(r.size.x - 24, 238))
	b.draw_texture_rect(_pics[s[0]], win, false)
	var f := ThemeDB.fallback_font
	b.draw_string(f, Vector2(r.position.x + 10, win.end.y + 42), tr(s[1]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20, 30, Color("17120f"))
	b.draw_string(f, Vector2(r.position.x + 10, win.end.y + 72), tr("Выбрано") if on else tr(s[2]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20, 17, Color("1c7a35") if on else Color("4a4048"))
