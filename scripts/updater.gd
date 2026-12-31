extends Control
## Автообновление (только сборка для Windows): при запуске читает version.json на ветке
## загрузки, предлагает «Обновить» / «Позже», качает архив, проверяет sha256, распаковывает
## и после выхода из игры заменяет файлы небольшим скриптом PowerShell, затем запускает игру.
## На телефоне свой файл версии (сборки для ПК и телефона выходят отдельно): игра качает APK, сверяет
## sha256 и открывает установщик Android. Чужую подпись и более старую сборку Android не поставит сам.

const INFO_URL := "https://raw.githubusercontent.com/Sell6ix/Rcft-game/claude/project-thread-bh5zi4/version.json"
const PHONE_INFO_URL := "https://raw.githubusercontent.com/Sell6ix/Rcft-game/claude/project-thread-37o6dt/version_android.json"
const DIR := "user://update"
const APK := DIR + "/Rcft.apk"
const RECHECK_MS := 1800000   # телефон держит игру в фоне сутками: вернулись в меню — проверяем снова

var game: Node
var info: Dictionary = {}
var _http: HTTPRequest
var _dl: HTTPRequest
var _box: VBoxContainer
var _title: Label
var _text: Label
var _bar: ProgressBar
var _go: Button
var _later: Button
var _web: Button       # телефон: скачать браузером, если из игры не вышло
var _checked := 0      # когда спрашивали в последний раз
var _apk_ok := false   # APK уже скачан и проверен
var _test := false      # --update-test: всё, кроме замены файлов и перезапуска
var _info_url := INFO_URL


static func newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false


func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var bg: ColorRect = preload("res://scripts/backdrop.gd").new()
	bg.color = Color(0.02, 0.03, 0.05, 0.8)
	bg.size = size
	add_child(bg)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.13)
	sb.border_color = Color(0.4, 0.85, 0.5)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(290, 190)
	panel.custom_minimum_size = Vector2(700, 300)
	add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	panel.add_child(_box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 28)
	_box.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(656, 0)
	_text.add_theme_font_size_override("font_size", 17)
	_box.add_child(_text)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(656, 18)
	_bar.visible = false
	_box.add_child(_bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	_box.add_child(row)
	_go = Button.new()
	_go.text = "Обновить"
	_go.custom_minimum_size = Vector2(220, 48)
	_go.add_theme_font_size_override("font_size", 20)
	_go.pressed.connect(_start_download)
	row.add_child(_go)
	_later = Button.new()
	_later.text = "Позже"
	_later.set_meta("pad_back", true)
	_later.custom_minimum_size = Vector2(180, 48)
	_later.add_theme_font_size_override("font_size", 20)
	_later.pressed.connect(func() -> void:
		_dl.cancel_request()
		visible = false)
	row.add_child(_later)
	_web = Button.new()
	_web.text = "Через браузер"
	_web.visible = false
	_web.custom_minimum_size = Vector2(200, 48)
	_web.add_theme_font_size_override("font_size", 20)
	_web.pressed.connect(func() -> void: OS.shell_open(str(info["url"])))
	row.add_child(_web)
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)
	_http.request_completed.connect(_on_info)
	_dl = HTTPRequest.new()
	_dl.download_chunk_size = 262144
	add_child(_dl)
	_dl.request_completed.connect(_on_downloaded)


func _phone() -> bool:
	return Profile.on_phone() or (_test and game.ControlsScript.touch)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _checked != 0 and not visible \
			and game.phase == game.Phase.MENU and Time.get_ticks_msec() - _checked > RECHECK_MS:
		check(_test)


## Проверка при запуске. В редакторе и не на Windows не обновляемся (кроме теста).
func check(test := false) -> void:
	_test = test
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--update-url="):
			_info_url = a.substr(13)
	if not _test and (not OS.get_name() in ["Windows", "Android"] or OS.has_feature("editor")):
		return
	if _phone() and _info_url == INFO_URL:
		_info_url = PHONE_INFO_URL
	_checked = Time.get_ticks_msec()
	_http.request(_info_url + "?t=%d" % Time.get_unix_time_from_system())


func _on_info(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if _test:
			print("[update] нет файла версии: %d/%d" % [result, code])
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY or not d.has("version") or not d.has("url"):
		return
	info = d
	if _phone():
		_offer_phone()
		return
	var v := str(d["version"])
	if _test:
		print("[update] на сервере %s, у нас %s, новее: %s" % [v, Profile.GAME_VERSION, newer(v, Profile.GAME_VERSION)])
	if not newer(v, Profile.GAME_VERSION) and not _test:
		return
	if Profile.get("skip_version") == v and not _test:
		return
	_title.text = tr("Вышла новая версия: v%s") % v
	_text.text = tr("У вас v%s. Что нового: %s\n\nИгра скачает обновление (около %d МБ), закроется, заменит файлы и запустится снова. Профиль и настройки сохранятся.") % [Profile.GAME_VERSION, str(d.get("notes", "")), int(float(d.get("size", 45000000)) / 1048576.0)]
	_go.disabled = false
	_bar.visible = false
	visible = true
	move_to_front()


# ---------- Телефон ----------

func _offer_phone() -> void:
	var build := int(info.get("build", 0))
	if _test:
		print("[update] телефон: на сервере проба %d, у нас %d" % [build, Profile.ANDROID_BUILD])
	if build <= Profile.ANDROID_BUILD or str(info.get("sha256", "")).length() != 64:
		if FileAccess.file_exists(APK):
			DirAccess.remove_absolute(APK)   # уже установлено: 60+ МБ больше не нужны
		return
	if game.phase != game.Phase.MENU:
		_checked = -RECHECK_MS   # матч уже идёт: спросим, когда вернутся в игру
		return
	_apk_ok = FileAccess.file_exists(APK) and FileAccess.get_sha256(APK) == str(info["sha256"])
	_title.text = tr("Вышла новая версия: v%s") % str(info["version"])
	if _apk_ok:
		_text.text = tr("Обновление уже скачано. Нажмите «Установить» и подтвердите установку в окне Android. Профиль и настройки сохранятся.")
	else:
		_text.text = tr("У вас v%s. Что нового: %s\n\nИгра скачает обновление (около %d МБ) и откроет установку, её нужно подтвердить в окне Android. Профиль и настройки сохранятся.") % [Profile.GAME_VERSION, str(info.get("notes", "")), int(float(info.get("size", 0)) / 1048576.0)]
	_go.text = "Установить" if _apk_ok else "Обновить"
	_go.disabled = false
	_web.visible = false
	_bar.visible = false
	visible = true
	move_to_front()


func _install_apk() -> void:
	_apk_ok = true
	_bar.visible = false
	_go.disabled = false
	_go.text = "Установить"
	_web.visible = true
	_text.text = tr("Подтвердите установку в окне Android. В первый раз телефон попросит разрешить Rcft устанавливать приложения: включите переключатель и вернитесь назад.\n\nЕсли окно не появилось, нажмите «Установить» ещё раз или скачайте через браузер.")
	var path := ProjectSettings.globalize_path(APK)
	if _test:
		print("[update] APK проверен, открываем: ", path)
		return
	if OS.shell_open(path) != OK:
		_fail(tr("Не получилось открыть установку. Скачайте обновление через браузер."))


func _start_download() -> void:
	if _phone() and _apk_ok:
		_install_apk()
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	_dl.download_file = APK if _phone() else DIR + "/rcft_windows.zip"
	var err := _dl.request(str(info["url"]))
	if err != OK:
		_text.text = tr("Не удалось начать загрузку (%d).") % err
		return
	_go.disabled = true
	_bar.visible = true
	_text.text = tr("Скачиваем обновление…") if not _phone() else tr("Скачиваем обновление… Не сворачивайте игру.")


func _process(_d: float) -> void:
	if visible and _bar.visible and _dl.get_body_size() > 0:
		_bar.value = 100.0 * _dl.get_downloaded_bytes() / _dl.get_body_size()


func _on_downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail(tr("Загрузка не удалась (%d/%d). Попробуйте позже или скачайте по ссылке вручную.") % [result, code])
		return
	if _phone():
		if FileAccess.get_sha256(APK) != str(info["sha256"]):
			DirAccess.remove_absolute(APK)
			_fail(tr("Файл повреждён при загрузке (не совпала контрольная сумма). Попробуйте ещё раз."))
			return
		_install_apk()
		return
	var zpath := DIR + "/rcft_windows.zip"
	var want := str(info.get("sha256", ""))
	if want != "" and FileAccess.get_sha256(zpath) != want:
		_fail(tr("Файл повреждён при загрузке (не совпала контрольная сумма). Попробуйте ещё раз."))
		return
	_text.text = tr("Распаковываем…")
	await get_tree().process_frame
	var out := ProjectSettings.globalize_path(DIR + "/new")
	_rm_tree(out)
	DirAccess.make_dir_recursive_absolute(out)
	var zr := ZIPReader.new()
	if zr.open(zpath) != OK:
		_fail(tr("Не удалось открыть архив обновления."))
		return
	var n := 0
	for f in zr.get_files():
		if f.ends_with("/"):
			continue
		var rel := f.trim_prefix("Rcft_Windows/")
		var dst := out.path_join(rel)
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		var fa := FileAccess.open(dst, FileAccess.WRITE)
		if fa == null:
			zr.close()
			_fail(tr("Не удалось записать файлы обновления."))
			return
		fa.store_buffer(zr.read_file(f))
		fa.close()
		n += 1
	zr.close()
	if not FileAccess.file_exists(out.path_join("Rcft.exe")):
		_fail(tr("В архиве нет Rcft.exe — обновление пропущено."))
		return
	if _test:
		print("[update] распаковано файлов: %d, sha ok: %s" % [n, want == "" or FileAccess.get_sha256(zpath) == want])
		print(_script(out, OS.get_executable_path().get_base_dir(), 1234))
		visible = false
		return
	_text.text = tr("Готово. Игра перезапустится через секунду…")
	var ps := ProjectSettings.globalize_path(DIR + "/apply_update.ps1")
	var f2 := FileAccess.open(ps, FileAccess.WRITE)
	f2.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]))   # BOM: PowerShell 5 читает UTF-8 (русские пути)
	f2.store_string(_script(out, OS.get_executable_path().get_base_dir(), OS.get_process_id()))
	f2.close()
	var pid := OS.create_process("powershell.exe", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", ps])
	if pid <= 0:
		_fail(tr("Не удалось запустить установку. Файлы обновления лежат здесь: %s") % out)
		return
	await get_tree().create_timer(0.8).timeout
	get_tree().quit()


static func _q(p: String) -> String:
	return "'" + p.replace("'", "''") + "'"


static func _script(src: String, dst: String, pid: int) -> String:
	return "\n".join([
		"$p = %d" % pid,
		"while (Get-Process -Id $p -ErrorAction SilentlyContinue) { Start-Sleep -Milliseconds 300 }",
		"Start-Sleep -Milliseconds 500",
		"Copy-Item -Path (Join-Path %s '*') -Destination %s -Recurse -Force" % [_q(src), _q(dst)],
		"Start-Process -FilePath (Join-Path %s 'Rcft.exe') -WorkingDirectory %s" % [_q(dst), _q(dst)],
	])


func _fail(msg: String) -> void:
	_text.text = msg
	_bar.visible = false
	_go.disabled = false
	_web.visible = _phone()
	if _test:
		print("[update] ошибка: ", msg)


static func _rm_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_rm_tree(path.path_join(sub))
		d.remove(sub)
