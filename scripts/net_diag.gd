extends Node
## Сетевая диагностика.
## F3 (или Back на геймпаде) — таблица по игрокам: пинг, разброс, потери, обновления/с, ошибка позиции, пауза в данных.
## Во время сетевой игры каждый матч пишется в user://logs/match_*.txt — этот файл можно прислать разработчику.

var VERSION: String = Profile.version_text()
const KEEP_LOGS := 15
const PHASES := ["меню", "лобби", "отсчёт", "бой", "конец раунда", "выбор карточек", "конец матча"]

var game: Node
var layer: CanvasLayer
var panel: PanelContainer
var grid: GridContainer
var head_label: Label
var foot_label: Label
var warn_label: Label

var stats := {}   # id танка -> {n, err_sum, err_max, last, gap_max, sender}
var shown := {}   # id танка -> {rate, err, err_max, gap}
var _win_start := 0.0
var _redraw_acc := 0.0
var _log_acc := 0.0
var _file: FileAccess
var log_path := ""
var _was_online := false
var _last_state := ""
var _fps_low_logged := 0.0


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.way_changed.connect(func(id: int) -> void:
		var d := Net.way_detail(id)
		log_event("%s: %s" % [_name(id), d])
		if Net.relay_test:
			print("[way] %d %d %s" % [Time.get_unix_time_from_system() * 1000.0, id, d]))
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.86)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	sb.border_color = Color(0.4, 0.8, 1.0, 0.5)
	sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(220, 56)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	layer.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	head_label = _lbl(15, Color("9fe7ff"))
	vb.add_child(head_label)
	grid = GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	vb.add_child(grid)
	foot_label = _lbl(12, Color(0.75, 0.78, 0.85))
	vb.add_child(foot_label)
	warn_label = _lbl(15, Color("ff7a6b"))
	warn_label.position = Vector2(220, 34)
	warn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(warn_label)
	_win_start = _now()


func _lbl(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func toggle() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		toggle()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK:
		toggle()


## Вызывает танк, когда пришло состояние от владельца. err — насколько наш показ разошёлся с присланным, px.
func on_sync(id: int, sender: int, err: float) -> void:
	var now := _now()
	var s: Dictionary = stats.get(id, {"n": 0, "err_sum": 0.0, "err_max": 0.0, "last": 0.0, "gap_max": 0.0, "sender": sender})
	if float(s["last"]) > 0.0:
		var gap: float = now - float(s["last"])
		s["gap_max"] = maxf(float(s["gap_max"]), gap)
		if gap > 0.6 and _file != null:
			log_event(tr("ПАУЗА в данных танка %s: %.2f с") % [_name(id), gap])
	s["last"] = now
	s["n"] = int(s["n"]) + 1
	s["err_sum"] = float(s["err_sum"]) + err
	s["err_max"] = maxf(float(s["err_max"]), err)
	s["sender"] = sender
	stats[id] = s


func _process(_delta: float) -> void:
	var now := _now()
	# окно статистики — 1 с реального времени
	if now - _win_start >= 1.0:
		var dt := now - _win_start
		_win_start = now
		for id in stats.keys():
			var s: Dictionary = stats[id]
			var n := int(s["n"])
			var silent: float = now - float(s["last"])
			shown[id] = {
				"rate": float(n) / dt,
				"err": float(s["err_sum"]) / float(n) if n > 0 else 0.0,
				"err_max": float(s["err_max"]),
				"gap": maxf(float(s["gap_max"]), silent),
				"sender": int(s["sender"]),
			}
			s["n"] = 0
			s["err_sum"] = 0.0
			s["err_max"] = 0.0
			s["gap_max"] = 0.0
			if silent > 5.0 or not game.tanks.has(id):
				stats.erase(id)
				shown.erase(id)
		_update_warning()
	_redraw_acc += _delta
	if panel.visible and _redraw_acc >= 0.5:
		_redraw_acc = 0.0
		_redraw()
	_tick_log()


func _my_ping() -> float:
	var me := multiplayer.get_unique_id()
	return float(Net.rtt.get(me, 0.0))


func _update_warning() -> void:
	if not Net.is_online() or multiplayer.is_server():
		warn_label.text = ""
		return
	var me := multiplayer.get_unique_id()
	var p := _my_ping() * 1000.0
	var l := float(Net.loss.get(me, 0.0)) * 100.0
	if l >= 5.0 or p >= 200.0:
		warn_label.text = tr("⚠ Плохая связь с хостом: пинг %d мс, потери %d%% (F3 — подробности)") % [int(p), int(l)]
	else:
		warn_label.text = ""


func _name(id: int) -> String:
	var n := str(game.names.get(id, ""))
	if n == "":
		n = "бот" if id < 0 else "id %d" % id
	return n


func _mode_text() -> String:
	match Net.mode:
		"steam": return "Steam"
		"enet": return "по IP"
		"relay": return tr("по коду, %s") % Net.way()
	return "одиночная игра"


func _cell(t: String, col := Color(0.92, 0.94, 1.0), size := 14) -> void:
	var l := _lbl(size, col)
	l.text = t
	grid.add_child(l)


func _redraw() -> void:
	for c in grid.get_children():
		c.queue_free()
	var me := multiplayer.get_unique_id()
	var role := ("хост" if multiplayer.is_server() else "клиент") if Net.is_online() else ""
	head_label.text = tr("Сеть: %s %s · FPS %d · версия %s") % [_mode_text(), (tr("(вы — %s)") % role) if role != "" else "", Engine.get_frames_per_second(), VERSION]
	for h in ["Игрок", "Пинг", "Разброс", "Потери", "Обновл./с", "Ошибка", "Пауза"]:
		_cell(h, Color("9fe7ff"), 13)
	var humans: Array = []
	for id in game.names:
		if int(id) > 0:
			humans.append(int(id))
	humans.sort()
	var bots_rate := 0.0
	var bots_err := 0.0
	var bots_n := 0
	for id in shown:
		if int(id) <= 0:
			bots_rate += float(shown[id]["rate"])
			bots_err += float(shown[id]["err"])
			bots_n += 1
	for id in humans:
		var is_me: bool = id == me
		var ping_ms := 0.0 if id == 1 else float(Net.rtt.get(id, 0.0)) * 1000.0
		var jit_ms := 0.0 if id == 1 else float(Net.jitter.get(id, 0.0)) * 1000.0
		var loss_p := 0.0 if id == 1 else float(Net.loss.get(id, 0.0)) * 100.0
		var nm := _name(id) + (" (хост)" if id == 1 else "") + (" ← вы" if is_me else "")
		_cell(nm, Color("ffd36b") if is_me else Color.WHITE)
		_cell("—" if id == 1 else tr("%d мс") % int(ping_ms), _bad(ping_ms, 120, 200))
		_cell("—" if id == 1 else tr("%d мс") % int(jit_ms), _bad(jit_ms, 25, 60))
		_cell("—" if id == 1 else "%d%%" % int(round(loss_p)), _bad(loss_p, 2, 5))
		if is_me or not shown.has(id):
			_cell("свой" if is_me else "—", Color(0.7, 0.7, 0.75))
			_cell("—", Color(0.7, 0.7, 0.75))
			_cell("—", Color(0.7, 0.7, 0.75))
		else:
			var s: Dictionary = shown[id]
			_cell("%d" % int(round(float(s["rate"]))), _bad(-float(s["rate"]), -20, -10))
			_cell("%d px" % int(float(s["err"])), _bad(float(s["err"]), 15, 40))
			_cell(tr("%.1f с") % float(s["gap"]), _bad(float(s["gap"]), 0.25, 0.6))
	if bots_n > 0 and me != 1:
		_cell(tr("боты ×%d (от хоста)") % bots_n, Color(0.8, 0.85, 0.9))
		_cell("")
		_cell("")
		_cell("")
		_cell("%d" % int(round(bots_rate / bots_n)), _bad(-bots_rate / bots_n, -20, -10))
		_cell("%d px" % int(bots_err / bots_n), _bad(bots_err / bots_n, 15, 40))
		_cell("")
	var lf := log_path.get_file() if log_path != "" else "не пишется (только в сетевой игре)"
	foot_label.text = game.ControlsScript.kt("Пинг/разброс/потери — до хоста. Ошибка — насколько танк «прыгнул» при обновлении.\nЛог матча: %s · папка: Esc → «Папка с логами» · F3 — скрыть") % lf


func _bad(v: float, warn: float, bad: float) -> Color:
	if v >= bad:
		return Color("ff6b5e")
	if v >= warn:
		return Color("ffd36b")
	return Color("8ff0a4")


# ---------- Лог матча ----------

func logs_dir() -> String:
	return ProjectSettings.globalize_path("user://logs")


func open_logs_folder() -> void:
	DirAccess.make_dir_recursive_absolute(logs_dir())
	OS.shell_open(logs_dir())


func _tick_log() -> void:
	var online := Net.is_online()
	if online and not _was_online:
		_open_log()
	elif not online and _was_online:
		log_event("Соединение закрыто")
		_close_log()
	_was_online = online
	if _file == null:
		return
	var fps := Engine.get_frames_per_second()
	var now := _now()
	if fps < 30 and now - _fps_low_logged > 10.0 and not game.menu_panel.visible:
		_fps_low_logged = now
		log_event(tr("Низкий FPS: %d") % fps)
	var st := tr("%s/%s фаза=%s") % [game.mode, game.arena.submode if game.mode == "arena" else "-", PHASES[clampi(game.phase, 0, PHASES.size() - 1)]]
	if st != _last_state:
		_last_state = st
		log_event("Состояние: " + st + " · игроки: " + ", ".join(game.names.keys().map(func(i): return "%s(%d)" % [_name(int(i)), int(i)])))
	if now - _log_acc < 2.0:
		return
	_log_acc = now
	var parts: Array = []
	for id in game.names:
		var i := int(id)
		if i <= 0:
			continue
		var p := "%s(%d) ping=%d jit=%d loss=%d%%" % [_name(i), i, int(float(Net.rtt.get(i, 0.0)) * 1000.0), int(float(Net.jitter.get(i, 0.0)) * 1000.0), int(float(Net.loss.get(i, 0.0)) * 100.0)]
		if shown.has(i):
			var s: Dictionary = shown[i]
			p += " upd=%d err=%d/%d gap=%.2f" % [int(float(s["rate"])), int(float(s["err"])), int(float(s["err_max"])), float(s["gap"])]
		if Net.mode == "relay" and i != multiplayer.get_unique_id() and (i == 1 or multiplayer.is_server()):
			p += " [" + Net.way_detail(i) + "]"
		parts.append(p)
	if Net.mode == "relay":
		parts.append("сообщений серверу: %d" % multiplayer.multiplayer_peer.get("frames_out"))
	_write("fps=%d | %s" % [fps, " ; ".join(parts)])


func _open_log() -> void:
	DirAccess.make_dir_recursive_absolute(logs_dir())
	_prune()
	var d := Time.get_datetime_dict_from_system()
	log_path = "user://logs/match_%04d-%02d-%02d_%02d-%02d-%02d.txt" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
	_file = FileAccess.open(log_path, FileAccess.WRITE)
	if _file == null:
		log_path = ""
		return
	_last_state = ""
	_write(tr("Rcft %s · %s · %s · сеть: %s · мой id %d · %s") % [VERSION, OS.get_name(), Time.get_datetime_string_from_system(), _mode_text(), multiplayer.get_unique_id(), tr("хост") if multiplayer.is_server() else tr("клиент")])
	_write("Поля: ping/jit — пинг и разброс до хоста (мс), loss — потери, upd — обновлений танка в секунду (норма ~30), err — средняя/макс. ошибка позиции (px), gap — самая длинная пауза в данных (с)")


func _close_log() -> void:
	if _file != null:
		_file.close()
	_file = null


func log_event(text: String) -> void:
	_write("** " + text)


func _write(line: String) -> void:
	if _file == null:
		return
	_file.store_line("[%s] %s" % [Time.get_time_string_from_system(), line])
	_file.flush()


func _prune() -> void:
	var files: Array = []
	for f in DirAccess.get_files_at(logs_dir()):
		if f.begins_with("match_") and f.ends_with(".txt"):
			files.append(f)
	files.sort()
	while files.size() >= KEEP_LOGS:
		DirAccess.remove_absolute(logs_dir().path_join(files.pop_front()))


func _exit_tree() -> void:
	_close_log()
