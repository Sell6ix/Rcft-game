extends ColorRect
## Экранная клавиатура для геймпада: ник, IP, название карты, текст отчёта.
## Открывает её pad_nav.gd по A на поле ввода; мышью тоже работает.

const ROWS := {
	"en": ["1234567890-", "qwertyuiop.", "asdfghjkl:_", "zxcvbnm,!?/"],
	"ru": ["1234567890-ё", "йцукенгшщзхъ", "фывапролджэ.", "ячсмитьбю,!?"],
}

var _target: Control
var _text := ""
var _lang := "en"
var _caps := false
var _view: Label
var _rows: VBoxContainer
var _lang_btn: Button
var _caps_btn: Button


func _ready() -> void:
	color = Color(0.03, 0.04, 0.06, 0.94)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	_view = Label.new()
	_view.custom_minimum_size = Vector2(860, 90)
	_view.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_view.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_view.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_view.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_view.add_theme_font_size_override("font_size", 28)
	box.add_child(_view)
	_rows = VBoxContainer.new()
	box.add_child(_rows)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(foot)
	_lang_btn = _key(foot, "", 90, func() -> void:
		_lang = "en" if _lang == "ru" else "ru"
		_build())
	_caps_btn = _key(foot, "Заглавные", 150, func() -> void:
		_caps = not _caps
		_build())
	_key(foot, "Пробел", 200, func() -> void: _add(" "))
	_key(foot, "Стереть", 130, erase)
	_key(foot, "Отмена", 120, func() -> void: visible = false).set_meta("pad_back", true)
	_key(foot, "Готово", 140, done)


func _key(parent: Control, t: String, w: float, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(w, 54)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func open(target: Control) -> void:
	_target = target
	_text = target.text
	# IP вводят латиницей; остальное — на языке игры
	_lang = "en" if Profile.lang == "en" or target.has_meta("pad_latin") else "ru"
	_caps = false
	_build()
	visible = true
	move_to_front()


func _build() -> void:
	for r in _rows.get_children():
		_rows.remove_child(r)
		r.queue_free()
	for line in ROWS[_lang]:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		_rows.add_child(row)
		for ch in line:
			var s: String = ch.to_upper() if _caps else ch
			_key(row, s, 64, func() -> void: _add(s)).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_lang_btn.text = "EN" if _lang == "ru" else "RU"
	_show()


func _show() -> void:
	_view.text = _text + "|"


func _add(s: String) -> void:
	if _target is LineEdit and _target.max_length > 0 and _text.length() >= _target.max_length:
		return
	_text += s
	_show()


func erase() -> void:
	_text = _text.left(-1) if _text.length() > 0 else ""
	_show()


func done() -> void:
	visible = false
	if not is_instance_valid(_target):
		return
	_target.text = _text
	if _target is LineEdit:
		_target.text_changed.emit(_text)
	else:
		_target.text_changed.emit()
