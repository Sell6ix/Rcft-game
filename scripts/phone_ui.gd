extends Node
## Меню и окна под палец (телефон). Экраны собраны для мыши, поэтому здесь одним проходом:
## мелкие кнопки и надписи становятся крупнее, окна по центру растут, пока помещаются на экран,
## а подсказки, которые на компьютере видны при наведении, показывает долгое касание.
## HUD боя не трогаем: его раскладывает _phone_layout() в main.gd.
## Проверка размеров: --pad-test --touch --touch-audit (touch_audit.gd).

const UiTheme := preload("res://scripts/ui_theme.gd")
const BTN_H := 48.0
const FONT := 16
const ZOOM_MAX := 1.3
const HOLD := 0.45           # сколько держать палец, чтобы увидеть подсказку
const HOLD_SLIP := 14.0

var game: Node
var _hold_at := Vector2.INF
var _hold_t := 0.0
var _tip: PanelContainer
var _tip_label: Label


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_tip = PanelContainer.new()
	_tip.add_theme_stylebox_override("panel", UiTheme.box(Color(0.05, 0.06, 0.09, 0.98), UiTheme.ACCENT, 8, 2, 16, 12))
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	layer.add_child(_tip)
	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 20)
	_tip.add_child(_tip_label)
	get_tree().node_added.connect(_added)
	_scan(game.ui)


# ---------- Размеры ----------

func _scan(n: Node) -> void:
	for c in n.get_children():
		if c == game.hud:
			continue
		if c is Control:
			_fit.call_deferred(c.get_instance_id())
		_scan(c)


func _added(n: Node) -> void:
	if n is Control and game.ui.is_ancestor_of(n) and not game.hud.is_ancestor_of(n):
		_fit.call_deferred(n.get_instance_id())   # размер и шрифт часто задают сразу после add_child


func _fit(id: int) -> void:
	var c := instance_from_id(id) as Control
	if c == null or not c.is_inside_tree():
		return
	if c.has_meta("phone_keep"):
		return
	var in_box := c.get_parent() is Container
	if in_box and (c is Button or c is Label) and c.get_theme_font_size("font_size") < FONT:
		c.add_theme_font_size_override("font_size", FONT)
	if not in_box:
		return
	if c is Button or c is LineEdit:
		var m := c.custom_minimum_size
		if c is Button and m.x > 0.0 and m.x < 42.0:
			m.x = 42.0                   # образцы цвета в гараже: их двадцать в ряд, крупнее не влезут
			m.y = maxf(m.y, 42.0)
		else:
			m.y = maxf(m.y, BTN_H)
		if c is Button and c.clip_text and m.x >= 100.0 and m.x < 260.0:
			m.x += 20.0                  # надпись стала крупнее и упиралась в край
		c.custom_minimum_size = m
		c.set_meta("phone_keep", true)
	elif c is HSlider:
		c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, BTN_H)


## Окно по центру экрана: крупнее, пока влезает. Зовёт _card_box() из main.gd.
static func zoom_box(p: PanelContainer) -> void:
	var fit := func() -> void:
		var room: Vector2 = p.get_parent_control().size * 0.97
		var s := minf(room.x / maxf(1.0, p.size.x), room.y / maxf(1.0, p.size.y))
		p.pivot_offset = p.size / 2.0
		p.scale = Vector2.ONE * clampf(s, 0.8, ZOOM_MAX)
	p.resized.connect(fit)
	p.get_parent_control().resized.connect(fit)


# ---------- Долгое касание ----------

func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		_tip.visible = false
		_hold_at = ev.position if ev.pressed and ev.index == 0 and Input.emulate_mouse_from_touch else Vector2.INF
		_hold_t = 0.0
	elif ev is InputEventScreenDrag and _hold_at != Vector2.INF and ev.position.distance_to(_hold_at) > HOLD_SLIP:
		_hold_at = Vector2.INF


func _process(d: float) -> void:
	if _tip.visible and not Input.emulate_mouse_from_touch:
		_tip.visible = false
	if _hold_at == Vector2.INF:
		return
	_hold_t += d / maxf(0.01, Engine.time_scale)
	if _hold_t < HOLD:
		return
	_hold_at = Vector2.INF
	var c := get_viewport().gui_get_hovered_control()
	while c != null and c.tooltip_text == "":
		c = c.get_parent_control()
	if c == null:
		return
	_cancel_press()
	_show_tip(c)


## Палец ещё на кнопке: уводим «мышь» с неё и отпускаем, чтобы подсказка не сработала как нажатие.
func _cancel_press() -> void:
	var away := Vector2(-500, -500)
	var mv := InputEventMouseMotion.new()
	mv.position = away
	mv.global_position = away
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(mv, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = away
	up.global_position = away
	get_viewport().push_input(up, true)


func _show_tip(c: Control) -> void:
	var vs := get_viewport().get_visible_rect().size
	_tip_label.text = game.ControlsScript.kt(c.tr(c.tooltip_text))
	_tip_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_tip_label.custom_minimum_size = Vector2.ZERO
	var w := _tip_label.get_combined_minimum_size().x
	if w > vs.x * 0.7:
		_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tip_label.custom_minimum_size.x = vs.x * 0.7
	_tip.reset_size()
	var r := Rect2(c.get_global_transform_with_canvas().origin, c.size * c.get_global_transform_with_canvas().get_scale())
	var p := Vector2(clampf(r.get_center().x - _tip.size.x / 2.0, 12.0, maxf(12.0, vs.x - _tip.size.x - 12.0)), r.position.y - _tip.size.y - 12.0)
	if p.y < 8.0:
		p.y = minf(r.end.y + 12.0, vs.y - _tip.size.y - 8.0)
	_tip.position = p
	_tip.visible = true
	if Profile.vibro_on:
		Input.vibrate_handheld(10)
