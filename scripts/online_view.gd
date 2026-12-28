extends ColorRect
## Окно «Играть онлайн»: своя комната, вход по коду, список открытых игр. Работает через посредника
## (relay_peer.gd), поэтому телефон и ПК играют вместе. На ПК здесь же быстрый матч через Steam.

const Invite := preload("res://scripts/invite.gd")
const RELOAD := 6.0

var game: Node
var code_edit: LineEdit
var create_btn: Button
var join_btn: Button
var public_btn: Button
var list: VBoxContainer
var note: Label
var _t := 0.0
var _shown := -1          # подпись списка, чтобы не перестраивать его под пальцем


func setup() -> void:
	var box: VBoxContainer = game._card_box(self, 14, 900)
	var title: Label = game._make_label(30)
	title.text = "Играть онлайн"
	box.add_child(title)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	box.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	left.custom_minimum_size = Vector2(400, 0)
	cols.add_child(left)
	left.add_child(_head("Своя игра"))
	create_btn = game._bar_button("Создать комнату", 400, Color("ff8a3d"), func() -> void: _go(""))
	create_btn.set_meta("pad_first", true)
	left.add_child(create_btn)
	public_btn = game._bar_button("", 400, Color(0.2, 0.24, 0.3), func() -> void:
		Net.room_public = not Net.room_public
		_refresh())
	public_btn.custom_minimum_size.y = 44
	public_btn.add_theme_font_size_override("font_size", 17)
	left.add_child(public_btn)
	left.add_child(_head("Войти по коду"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	left.add_child(row)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "6 цифр"
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	code_edit.custom_minimum_size = Vector2(230, 56)
	code_edit.add_theme_font_size_override("font_size", 26)
	code_edit.text_changed.connect(func(s: String) -> void:
		if Invite.has_link(s):   # вставили приглашение целиком
			code_edit.text = Invite.code_from(s)
			code_edit.caret_column = 6
		_refresh())
	code_edit.text_submitted.connect(func(_s: String) -> void:
		if not join_btn.disabled:
			_go(_code()))
	row.add_child(code_edit)
	join_btn = game._bar_button("Войти", 160, Color("3fae5a"), func() -> void: _go(_code()))
	join_btn.custom_minimum_size.y = 56
	row.add_child(join_btn)
	if Net.steam_available():
		left.add_child(_head("Через Steam"))
		left.add_child(game._bar_button("Быстрый матч", 400, Color(0.2, 0.4, 0.3), func() -> void:
			visible = false
			game._quick_play()))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.custom_minimum_size = Vector2(472, 330)
	cols.add_child(right)
	right.add_child(_head("Открытые игры"))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	note = game._make_label(16)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(440, 60)
	note.modulate = Color(1, 1, 1, 0.7)
	right.add_child(note)
	var back: Button = game._bar_button("Назад", 260, Color(0.2, 0.24, 0.3), func() -> void: visible = false)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back)
	Net.rooms_loaded.connect(_on_rooms)


func _head(t: String) -> Label:
	var l: Label = game.UiTheme.section("", 18)
	l.text = t
	return l


func open() -> void:
	_shown = -1
	_t = 0.0
	note.text = "Ищем открытые игры…"
	for c in list.get_children():
		c.queue_free()
	# на телефоне буфер обмена сам не читаем: Android показал бы об этом сообщение
	if not OS.has_feature("mobile") and Invite.has_link(DisplayServer.clipboard_get()):
		code_edit.text = Invite.code_from(DisplayServer.clipboard_get())
	_refresh()
	visible = true
	move_to_front()
	Net.load_rooms()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if _t >= RELOAD:
		_t = 0.0
		Net.load_rooms()


func _code() -> String:
	return Invite.code_from(code_edit.text)


func _refresh() -> void:
	join_btn.disabled = not Net.is_code(_code())
	public_btn.text = "Комнату видят все" if Net.room_public else "Вход только по коду"


func _go(code: String, direct := true) -> void:
	visible = false
	game.join_room(code, direct)


func _on_rooms(rooms: Array, ok: bool) -> void:
	if not visible:
		return
	if not ok:
		note.text = "Не удалось подключиться к серверу. Проверьте интернет."
		return
	note.text = "Открытых игр сейчас нет. Создайте свою: её увидят все, а друзьям можно сказать код." if rooms.is_empty() else ""
	note.visible = rooms.is_empty()
	if rooms.hash() == _shown:
		return
	_shown = rooms.hash()
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	for r in rooms:
		if not r is Dictionary or not Net.is_code(str(r.get("code", ""))):
			continue
		var b: Button = game._bar_button("", 452, Color(0.14, 0.2, 0.3), _go.bind(str(r["code"]), false))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = "%s · %s · %d/%d" % [str(r.get("name", "")).left(20), tr(str(r.get("mode", ""))), int(r.get("n", 1)), int(r.get("max", 4))]
		b.clip_text = true
		b.custom_minimum_size.y = 52
		b.add_theme_font_size_override("font_size", 18)
		list.add_child(b)
