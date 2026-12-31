extends Control
## «Сообщить о баге»: снимок экрана, логи игры и сети, версия и описание собираются в
## архив bug_*.zip; затем открывается готовая страница GitHub (issue) — архив туда
## нужно перетащить. Папка с архивом открывается сама. Без интернета архив можно отправить вручную.

const ISSUE_URL := "https://github.com/Sell6ix/Rcft-game/issues/new"
const DIR := "user://bug_reports"
const URL_MAX := 7000          # длиннее GitHub не открывает
const C := preload("res://scripts/controls.gd")

var game: Node
var _shot: Image
var _edit: TextEdit
var _status: Label
var last_zip := ""


func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var bg: ColorRect = preload("res://scripts/backdrop.gd").new()
	bg.color = Color(0.02, 0.03, 0.05, 0.95)
	bg.size = size
	add_child(bg)
	var box := VBoxContainer.new()
	box.position = Vector2(240, 120)
	box.size = Vector2(800, 480)
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var t := Label.new()
	t.text = "Сообщить о баге"
	t.add_theme_font_size_override("font_size", 30)
	box.add_child(t)
	var h := Label.new()
	h.text = "Что случилось и что вы делали перед этим? Скриншот, логи и версия игры приложатся сами."
	if C.touch:
		h.text = "Что случилось и что вы делали перед этим? Версия игры, телефон и конец лога подставятся сами."
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.custom_minimum_size = Vector2(800, 0)
	h.modulate = Color(1, 1, 1, 0.7)
	box.add_child(h)
	_edit = TextEdit.new()
	_edit.custom_minimum_size = Vector2(800, 200)
	_edit.placeholder_text = "Например: в «Штурме» после покупки турели пропала кнопка «Готов»"
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var send := Button.new()
	send.text = "Открыть GitHub" if C.touch else "Собрать отчёт и открыть GitHub"
	send.custom_minimum_size = Vector2(360, 46)
	send.add_theme_font_size_override("font_size", 18)
	send.pressed.connect(func() -> void: make_report(_edit.text, true))
	row.add_child(send)
	var only := Button.new()
	only.text = "Отправить архив…" if C.touch else "Только сохранить архив"
	only.custom_minimum_size = Vector2(250, 46)
	only.add_theme_font_size_override("font_size", 18)
	only.pressed.connect(func() -> void: make_report(_edit.text, false))
	row.add_child(only)
	var close := Button.new()
	close.text = "Закрыть"
	close.custom_minimum_size = Vector2(150, 46)
	close.add_theme_font_size_override("font_size", 18)
	close.pressed.connect(func() -> void: visible = false)
	row.add_child(close)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(800, 0)
	_status.modulate = Color(0.75, 0.95, 1.0)
	box.add_child(_status)


## Снимок делаем до того, как окно (и меню паузы) появится поверх игры.
func open() -> void:
	var was_pause: bool = game.pause_panel != null and game.pause_panel.visible
	if was_pause:
		game.pause_panel.visible = false
	await RenderingServer.frame_post_draw
	_shot = get_viewport().get_texture().get_image()
	if was_pause:
		game.pause_panel.visible = true
	_status.text = ""
	visible = true
	move_to_front()
	if not C.touch:         # на телефоне сразу вылезла бы клавиатура
		_edit.grab_focus()


func make_report(desc: String, open_github: bool) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var d := Time.get_datetime_dict_from_system()
	var stamp := "%04d-%02d-%02d_%02d-%02d-%02d" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
	var path := DIR + "/bug_%s.zip" % stamp
	var zp := ZIPPacker.new()
	if zp.open(path) != OK:
		_status.text = tr("Не удалось создать архив.")
		return ""
	var info := _info_text(desc)
	_add(zp, "info.txt", info.to_utf8_buffer())
	if _shot:
		_add(zp, "screenshot.png", _shot.save_png_to_buffer())
	for f in _log_files():
		var fa := FileAccess.open(f, FileAccess.READ)
		if fa:
			var data := fa.get_buffer(mini(fa.get_length(), 3 * 1024 * 1024))
			_add(zp, "logs/" + f.get_file(), data)
	_add(zp, "profile_settings.txt", _settings_text().to_utf8_buffer())
	zp.close()
	last_zip = path
	var abs := ProjectSettings.globalize_path(path)
	if game.autotest or OS.get_cmdline_user_args().has("--bug-test"):
		print("[bug] архив: %s (%d байт)" % [abs, FileAccess.open(path, FileAccess.READ).get_length()])
		return abs
	if C.touch:
		_from_phone(desc, abs, open_github)
		return abs
	OS.shell_show_in_file_manager(abs)
	if open_github:
		var first := desc.strip_edges().split("\n")[0].left(60)
		var title := "[Баг] " + (first if first != "" else "без описания")
		var body := "%s\n\n---\nВерсия: %s · %s\nАрхив с логами: перетащите сюда файл `%s` (папка с ним уже открыта)." % [desc.strip_edges(), Profile.version_text(), OS.get_name(), abs.get_file()]
		OS.shell_open("%s?title=%s&body=%s" % [ISSUE_URL, title.uri_encode(), body.left(1500).uri_encode()])
		_status.text = tr("Открыта страница GitHub. Перетащите туда архив %s из открывшейся папки и нажмите «Submit new issue». Если GitHub-аккаунта нет — просто отправьте архив разработчику.") % abs.get_file()
	else:
		_status.text = tr("Архив сохранён: %s (папка открыта).") % abs
	return abs


# ---------- Телефон ----------
# До папки игры на телефоне не добраться, поэтому перетащить архив нельзя: на GitHub уходит текст
# (версия, телефон, конец лога), а архив целиком отдаём через системное окно «Поделиться».

func _from_phone(desc: String, abs: String, open_github: bool) -> void:
	if open_github:
		OS.shell_open(issue_url(desc))
		_status.text = "Открыта страница GitHub: проверьте текст и нажмите «Submit new issue». Если нет аккаунта — «Отправить архив…» отдаст отчёт в любой чат."
	elif _share(abs):
		_status.text = "Выберите, куда отправить архив: чат, почта или «Файлы»."
	else:
		DisplayServer.clipboard_set("Rcft: %s\n\n%s\n\n%s" % [desc.strip_edges(), _info_text(desc), _log_tail(6000)])
		_status.text = "Окно «Поделиться» не открылось, поэтому текст отчёта скопирован: вставьте его в любой чат."


func issue_url(desc: String) -> String:
	var first := desc.strip_edges().split("\n")[0].left(60)
	var head := "%s?title=%s&body=" % [ISSUE_URL, ("[Баг] " + (first if first != "" else "без описания")).uri_encode()]
	var body := "%s\n\n---\n%s" % [desc.strip_edges().left(500), _info_text("").split("\n", true, 2)[2]]
	# русская буква в адресе — шесть знаков: лога кладём столько, сколько ещё влезает
	var tail := _log_tail(4000)
	while true:
		var full := head + (body + ("\n```\n%s\n```" % tail if tail != "" else "")).uri_encode()
		if full.length() <= URL_MAX or tail == "":
			return full
		tail = tail.right(int(tail.length() * 0.8)) if tail.length() > 40 else ""
	return ""


func _log_tail(n: int) -> String:
	var fa := FileAccess.open("user://logs/godot.log", FileAccess.READ)
	if fa == null:
		return ""
	var cut := fa.get_length() > n
	fa.seek(maxi(0, fa.get_length() - n))
	var data := fa.get_buffer(n)
	if cut:
		data = data.slice(data.find(10) + 1)   # начало обрезано посередине строки, а то и буквы
	return data.get_string_from_utf8().strip_edges()


## Системное окно «Поделиться». false — не вышло (не Android или система отказала).
func _share(abs: String) -> bool:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return false
	var act = Engine.get_singleton("AndroidRuntime").getActivity()
	var File = JavaClassWrapper.wrap("java.io.File")
	var Provider = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var Intent = JavaClassWrapper.wrap("android.content.Intent")
	if act == null or File == null or Provider == null or Intent == null:
		return false
	var uri = Provider.getUriForFile(act, str(act.getPackageName()) + ".fileprovider", File.File(abs))
	if uri == null or JavaClassWrapper.get_exception() != null:
		return false
	var it = Intent.Intent()
	if it == null:
		return false
	it.setAction("android.intent.action.SEND")
	it.setType("application/zip")
	it.putExtra("android.intent.extra.STREAM", uri)
	it.addFlags(1)   # FLAG_GRANT_READ_URI_PERMISSION
	act.startActivity(Intent.createChooser(it, "Rcft"))
	return JavaClassWrapper.get_exception() == null


func _add(zp: ZIPPacker, name: String, data: PackedByteArray) -> void:
	zp.start_file(name)
	zp.write_file(data)
	zp.close_file()


func _info_text(desc: String) -> String:
	var lines: Array = [
		"Описание: " + desc.strip_edges(),
		"",
		"Версия: Rcft " + Profile.version_text(),
		"ОС: %s %s" % [OS.get_name(), OS.get_version()],
		"Видео: %s" % RenderingServer.get_video_adapter_name(),
		"Экран: %s, окно %s" % [DisplayServer.screen_get_size(), DisplayServer.window_get_size()],
		"FPS: %d" % Engine.get_frames_per_second(),
		"Режим: %s / %s, фаза %s, раунд %d, бои %s" % [game.mode, str(game.arena.submode), str(game.phase), int(game.round_num), game.fights],
		"Сеть: %s, мой id %d, игроков %d" % [Net.mode, multiplayer.get_unique_id(), game.players.size()],
		"Steam: %s" % ("да" if Net.steam_ok else "нет"),
		"Мутатор: %s" % Cards.mutator,
	]
	return "\n".join(lines)


func _settings_text() -> String:
	var out: Array = []
	for k in ["lang", "fps_cap", "vsync", "fx_low", "shake_on", "show_fps", "mutator_on", "rating"]:
		out.append("%s = %s" % [k, str(Profile.get(k))])
	return "\n".join(out)


## Лог движка (user://logs/godot*.log) и два последних лога матчей.
func _log_files() -> Array:
	var out: Array = []
	var dir := DirAccess.open("user://logs")
	if dir == null:
		return out
	var godot_logs: Array = []
	var matches: Array = []
	for f in dir.get_files():
		if f.begins_with("godot") and f.ends_with(".log"):
			godot_logs.append(f)
		elif f.begins_with("match_"):
			matches.append(f)
	godot_logs.sort()
	matches.sort()
	if godot_logs.has("godot.log"):
		out.append("user://logs/godot.log")
	for f in matches.slice(maxi(0, matches.size() - 2)):
		out.append("user://logs/" + f)
	return out
