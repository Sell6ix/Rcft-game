extends Node
## Приглашение ссылкой: https://…workers.dev/j/123456 (страница — server/src/page.js).
## Android открывает по ней саму игру (фильтры ссылок вписывает в APK tools/apk_links.py), на Windows страница
## зовёт игру адресом rcft://join/123456. У кого игры нет, тот скачает её с той же страницы.

const HANDOFF := "user://invite.txt"     # ПК: вторая копия игры отдаёт код уже запущенной
const HANDOFF_WAIT := 1500               # мс
const FROM_HISTORY := 0x00100000         # Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY: игру открыли из недавних, а не по ссылке

var game: Node
var _t := 0.0
var _pending := ""       # с этим кодом нас запустили: спрашиваем, нет ли уже открытой игры


func _ready() -> void:
	if OS.has_feature("windows") and not OS.has_feature("editor") and Net.relay_available():
		_register_windows()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("rcft:"):
			_pending = code_from(a)
	if _pending != "":
		_hand_off()
	elif OS.has_feature("android"):
		_check_android.call_deferred()


## Код из ссылки или из того, что набрали руками; "" — кода здесь нет.
static func code_from(t: String) -> String:
	var rx := RegEx.create_from_string("(?:/j/|rcft://join/)(\\d{6})(?!\\d)")
	var m := rx.search(t)
	if m != null:
		return m.get_string(1)
	var bare := t.replace(" ", "").strip_edges()
	return bare if Net.is_code(bare) else ""


static func has_link(t: String) -> bool:
	return (t.contains("/j/") or t.contains("rcft://")) and code_from(t) != ""


## Игру открыли обычным образом или по приглашению, а не с отладочными ключами.
static func plain_start() -> bool:
	return Array(OS.get_cmdline_user_args()).all(func(a): return a.begins_with("rcft:"))


static func link(code: String) -> String:
	return "http%s/j/%s" % [Net.relay_url.trim_prefix("ws"), code]


static func message(code: String) -> String:
	return TranslationServer.translate("Играем в Rcft! Код комнаты: %s") % (code.left(3) + " " + code.right(3)) + "\n" + link(code)


## Кнопка в лобби. Возвращает, что сказать игроку.
func send() -> String:
	var text := message(Net.room_code)
	if _share(text):
		return "Выберите, кому отправить приглашение."
	DisplayServer.clipboard_set(text)
	return "Приглашение скопировано. Отправьте его другу: по ссылке он сразу попадёт в комнату."


func _share(text: String) -> bool:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return false
	var act = Engine.get_singleton("AndroidRuntime").getActivity()
	var Intent = JavaClassWrapper.wrap("android.content.Intent")
	if act == null or Intent == null:
		return false
	var it = Intent.Intent()
	if it == null:
		return false
	it.setAction("android.intent.action.SEND")
	it.setType("text/plain")
	it.putExtra("android.intent.extra.TEXT", text)
	act.startActivity(Intent.createChooser(it, "Rcft"))
	return JavaClassWrapper.get_exception() == null


func join(code: String) -> void:
	if code == "" or not Net.relay_available():
		return
	if Net.mode == "relay" and Net.room_code == code:
		return   # мы уже в этой комнате
	game.join_by_link(code)


# ---------- Android ----------

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and OS.has_feature("android") and is_inside_tree():
		_check_android.call_deferred()


func _check_android() -> void:
	if not Engine.has_singleton("AndroidRuntime"):
		return
	var act = Engine.get_singleton("AndroidRuntime").getActivity()
	var it = act.getIntent() if act != null else null
	if it == null:
		return
	var url = it.getDataString()
	if url == null or str(url) == "" or it.getStringExtra("rcft_used") != null:
		return
	it.putExtra("rcft_used", "1")   # свернули и развернули игру — второй раз не входим
	if int(it.getFlags()) & FROM_HISTORY == 0:
		join(code_from(str(url)))


# ---------- ПК ----------

func _hand_off() -> void:
	var f := FileAccess.open(HANDOFF, FileAccess.WRITE)
	if f != null:
		f.store_string(_pending)
		f.close()
		# по часам, а не таймером: первый кадр после загрузки длится секунды и съел бы его целиком
		var till := Time.get_ticks_msec() + HANDOFF_WAIT
		while Time.get_ticks_msec() < till and FileAccess.file_exists(HANDOFF):
			await get_tree().process_frame
		if not FileAccess.file_exists(HANDOFF):
			get_tree().quit()   # код забрала уже открытая игра
			return
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HANDOFF))
	var code := _pending
	_pending = ""
	join(code)


func _process(delta: float) -> void:
	_t += delta / maxf(0.01, Engine.time_scale)
	if _t < 0.5 or _pending != "" or OS.has_feature("mobile") or not plain_start():
		return
	_t = 0.0
	if FileAccess.file_exists(HANDOFF):
		var code := FileAccess.get_file_as_string(HANDOFF)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HANDOFF))
		get_window().grab_focus()
		join(code_from(code))


## Windows узнаёт, какой программой открывать rcft://. Пишем только в раздел текущего пользователя.
func _register_windows() -> void:
	var exe := OS.get_executable_path().replace("/", "\\")
	if Profile.link_exe == exe:
		return
	var path := "user://rcft_link.reg"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer(PackedByteArray([0xFF, 0xFE]) + reg_text(exe).to_utf16_buffer())
	f.close()
	if OS.create_process("reg.exe", ["import", ProjectSettings.globalize_path(path).replace("/", "\\")]) > 0:
		Profile.link_exe = exe
		Profile.save()


static func reg_text(exe: String) -> String:
	var root := "HKEY_CURRENT_USER\\Software\\Classes\\rcft"
	return "\r\n".join(["Windows Registry Editor Version 5.00", "", "[%s]" % root, "@=\"URL:Rcft\"", "\"URL Protocol\"=\"\"", "",
		"[%s\\shell\\open\\command]" % root, "@=\"\\\"%s\\\" -- \\\"%%1\\\"\"" % exe.replace("\\", "\\\\"), "", ""])
