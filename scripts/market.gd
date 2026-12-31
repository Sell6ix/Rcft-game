extends "res://scripts/backdrop.gd"
## «Рынок карт»: каталог карт игроков из публичного репозитория игры + обмен кодами.
## Каталог — maps/catalog.json в ветке main. Новая карта попадает туда через
## «Предложить в каталог» (GitHub issue с кодом → автоматически добавляется в каталог).

const CATALOG_URL := "https://raw.githubusercontent.com/Sell6ix/Rcft-game/main/maps/catalog.json"
const SUBMIT_URL := "https://github.com/Sell6ix/Rcft-game/issues/new"
const PREFIX := "RCFT1:"
const LiveMapScript := preload("res://scripts/live_map.gd")

var game: Node
var _http: HTTPRequest
var _list: VBoxContainer
var _mine: VBoxContainer
var _status: Label
var _catalog: Array = []
var _offline_test := ""   # отладка: путь к локальному catalog.json вместо сети


static func encode(map: Dictionary) -> String:
	var m := {"name": str(map.get("name", "")), "walls": map.get("walls", []), "boxes": map.get("boxes", []),
		"barrels": map.get("barrels", []), "spawns": map.get("spawns", [])}
	for key in LiveMapScript.LIMITS:
		if not map.get(key, []).is_empty():
			m[key] = map[key]
	var raw := JSON.stringify(m).to_utf8_buffer()
	return PREFIX + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))


## Код → карта (пусто, если код битый). Проверяет формат, чтобы чужая карта не сломала игру.
static func decode(code: String) -> Dictionary:
	var c := code.strip_edges().replace("\n", "").replace(" ", "")
	var at := c.find(PREFIX)
	if at < 0:
		return {}
	c = c.substr(at + PREFIX.length())
	var bytes := Marshalls.base64_to_raw(c)
	if bytes.is_empty():
		return {}
	var raw := bytes.decompress_dynamic(200000, FileAccess.COMPRESSION_GZIP)
	var data = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return sanitize(data)


static func sanitize(d: Dictionary) -> Dictionary:
	var out := {"name": str(d.get("name", "карта")).validate_filename().left(32), "walls": [], "boxes": [], "barrels": [], "spawns": []}
	if out["name"] == "":
		out["name"] = "карта"
	for w in d.get("walls", []):
		if w is Array and w.size() == 4 and out["walls"].size() < 200:
			out["walls"].append([clampf(float(w[0]), 0, 1280), clampf(float(w[1]), 0, 720), clampf(float(w[2]), 4, 1280), clampf(float(w[3]), 4, 720)])
	for key in ["boxes", "barrels"]:
		for p in d.get(key, []):
			if p is Array and p.size() >= 2 and out[key].size() < 100:
				out[key].append([clampf(float(p[0]), 20, 1260), clampf(float(p[1]), 20, 700)])
	for p in d.get("spawns", []):
		if p is Array and p.size() >= 2 and out["spawns"].size() < 2:
			out["spawns"].append([clampf(float(p[0]), 30, 1250), clampf(float(p[1]), 30, 690)])
	if out["spawns"].size() < 2:
		out["spawns"] = [[110, 360], [1170, 360]]
	# порталы, ленты и движущиеся стены: только исправные
	var src := d.duplicate()
	src.merge(out, true)
	var parts: Dictionary = LiveMapScript.clean(src)
	for key in parts:
		if not parts[key].is_empty():
			out[key] = parts[key]
	return out


static func save_local(map: Dictionary) -> String:
	var n: String = str(map.get("name", "карта"))
	var dir: String = "user://maps"
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open("%s/%s.json" % [dir, n], FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(map))
	f.close()
	return n


func _ready() -> void:
	color = Color(0.03, 0.04, 0.06, 0.95)
	super._ready()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_on_catalog)
	var title := Label.new()
	title.text = "Рынок карт"
	title.add_theme_font_size_override("font_size", 34)
	title.position = Vector2(40, 16)
	add_child(title)
	var sub := Label.new()
	sub.text = "Карты игроков для «Раундов», «Дуэли» и «2 на 2». Скачанная карта выбирается кнопкой «Карта раундов»."
	sub.modulate = Color(1, 1, 1, 0.6)
	sub.position = Vector2(42, 62)
	add_child(sub)
	# левая колонка — каталог
	var lh := Label.new()
	lh.text = "Каталог"
	lh.add_theme_font_size_override("font_size", 22)
	lh.position = Vector2(40, 96)
	add_child(lh)
	var refresh := _btn("Обновить", fetch)
	refresh.position = Vector2(560, 96)
	add_child(refresh)
	var sc := ScrollContainer.new()
	sc.position = Vector2(40, 136)
	sc.size = Vector2(640, 500)
	add_child(sc)
	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(620, 0)
	_list.add_theme_constant_override("separation", 6)
	sc.add_child(_list)
	# правая колонка — свои карты и коды
	var rh := Label.new()
	rh.text = "Мои карты"
	rh.add_theme_font_size_override("font_size", 22)
	rh.position = Vector2(720, 96)
	add_child(rh)
	var paste := _btn("Вставить код карты", _paste_code)
	paste.position = Vector2(960, 96)
	add_child(paste)
	var sc2 := ScrollContainer.new()
	sc2.position = Vector2(720, 136)
	sc2.size = Vector2(520, 500)
	add_child(sc2)
	_mine = VBoxContainer.new()
	_mine.custom_minimum_size = Vector2(500, 0)
	_mine.add_theme_constant_override("separation", 6)
	sc2.add_child(_mine)
	_status = Label.new()
	_status.position = Vector2(40, 646)
	_status.size = Vector2(900, 50)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(0.75, 0.95, 1.0)
	add_child(_status)
	var back := _btn("Назад", func() -> void: visible = false)
	back.custom_minimum_size = Vector2(200, 44)
	back.position = Vector2(1040, 650)
	add_child(back)


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb)
	return b


func open() -> void:
	visible = true
	move_to_front()
	_refresh_mine()
	fetch()


func fetch() -> void:
	_status.text = "Загружаем каталог…"
	if _offline_test != "":
		var f := FileAccess.open(_offline_test, FileAccess.READ)
		_parse_catalog(f.get_as_text() if f else "")
		return
	_http.cancel_request()
	var err := _http.request(CATALOG_URL + "?t=%d" % Time.get_unix_time_from_system())
	if err != OK:
		_status.text = tr("Не удалось начать загрузку каталога (%d). Коды карт работают и без сети.") % err


func _on_catalog(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_status.text = tr("Каталог недоступен (нет сети? код %d/%d). Коды карт работают и без сети.") % [result, code]
		return
	_parse_catalog(body.get_string_from_utf8())


func _parse_catalog(text: String) -> void:
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY or not data.has("maps"):
		_status.text = "Каталог повреждён."
		return
	_catalog = data["maps"]
	for c in _list.get_children():
		c.queue_free()
	var have: Array = game.MapEditorScript.list_maps()
	for e in _catalog:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var m := decode(str(e.get("code", "")))
		row.add_child(_thumb(m))
		var l := Label.new()
		l.text = tr("%s\n%s · автор: %s") % [str(e.get("name", "?")), str(e.get("desc", "")), str(e.get("author", "?"))]
		l.custom_minimum_size = Vector2(320, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 15)
		row.add_child(l)
		var b := _btn("Есть" if have.has(m.get("name", "")) else "Скачать", func() -> void: _download(e))
		b.custom_minimum_size = Vector2(130, 40)
		b.disabled = m.is_empty()
		row.add_child(b)
		_list.add_child(row)
		_list.add_child(HSeparator.new())
	_status.text = tr("В каталоге карт: %d.") % _catalog.size() if not _catalog.is_empty() else tr("Каталог пока пуст — предложите свою карту!")
	if game.autotest or _offline_test != "":
		print(tr("[market] каталог: %d карт") % _catalog.size())


## Миниатюра карты 128×72: стены, ящики, точки старта.
func _thumb(m: Dictionary) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(128, 72)
	c.draw.connect(func() -> void:
		var k := 0.1
		c.draw_rect(Rect2(0, 0, 128, 72), Color(0.16, 0.24, 0.14))
		LiveMapScript.sketch(c, m, k)
		for w in m.get("walls", []):
			c.draw_rect(Rect2(w[0] * k, w[1] * k, maxf(1.0, w[2] * k), maxf(1.0, w[3] * k)), Color(0.8, 0.82, 0.86))
		for b in m.get("boxes", []):
			c.draw_rect(Rect2(b[0] * k - 1.5, b[1] * k - 1.5, 3, 3), Color(0.65, 0.48, 0.28))
		for b in m.get("barrels", []):
			c.draw_circle(Vector2(b[0], b[1]) * k, 1.6, Color(0.85, 0.3, 0.2))
		var cols := [Color(0.3, 0.8, 1.0), Color(1.0, 0.55, 0.25)]
		var sp: Array = m.get("spawns", [])
		for i in sp.size():
			c.draw_circle(Vector2(sp[i][0], sp[i][1]) * k, 3.0, cols[i % 2])
		c.draw_rect(Rect2(0, 0, 128, 72), Color(1, 1, 1, 0.3), false, 1.0))
	return c


func _download(e: Dictionary) -> void:
	var m := decode(str(e.get("code", "")))
	if m.is_empty():
		_status.text = "Код карты повреждён."
		return
	if str(e.get("name", "")) != "":
		m["name"] = str(e["name"]).validate_filename().left(32)
	var n := save_local(m)
	_status.text = tr("Карта «%s» скачана. Выберите её кнопкой «Карта раундов».") % n
	_refresh_mine()
	_parse_catalog(JSON.stringify({"maps": _catalog}))


func _refresh_mine() -> void:
	for c in _mine.get_children():
		c.queue_free()
	var maps: Array = game.MapEditorScript.list_maps()
	if maps.is_empty():
		var l := Label.new()
		l.text = "Своих карт пока нет. Нарисуйте в «Редакторе» или вставьте код от друга."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(480, 0)
		_mine.add_child(l)
		return
	for n in maps:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var l := Label.new()
		l.text = str(n)
		l.custom_minimum_size = Vector2(170, 0)
		l.clip_text = true
		row.add_child(l)
		var nm: String = n
		row.add_child(_btn("Копировать код", func() -> void: _copy_code(nm)))
		row.add_child(_btn("В каталог", func() -> void: _submit(nm)))
		_mine.add_child(row)


func _copy_code(n: String) -> void:
	var m: Dictionary = game.MapEditorScript.load_map(n)
	DisplayServer.clipboard_set(encode(m))
	_status.text = tr("Код карты «%s» скопирован — отправьте его другу, он нажмёт «Вставить код карты».") % n


func _paste_code() -> void:
	var m := decode(DisplayServer.clipboard_get())
	if m.is_empty():
		_status.text = tr("В буфере обмена нет кода карты (он начинается с %s).") % PREFIX
		return
	var n := save_local(m)
	_status.text = tr("Карта «%s» добавлена из кода.") % n
	_refresh_mine()


func _submit(n: String) -> void:
	var m: Dictionary = game.MapEditorScript.load_map(n)
	var code := encode(m)
	DisplayServer.clipboard_set(code)
	var body := tr("Карта для каталога Rcft.\nОписание: (пара слов о карте)\n\n```\n%s\n```") % code
	var url := "%s?title=%s&body=%s" % [SUBMIT_URL, ("[Карта] " + n).uri_encode(), body.uri_encode()]
	OS.shell_open(url)
	_status.text = "Открыта страница GitHub: нажмите «Submit new issue» — карта появится в каталоге за пару минут. Код тоже скопирован."
