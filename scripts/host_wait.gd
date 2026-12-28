extends Node
## Игра по коду комнаты: создатель свернул игру или потерял связь. Матч у всех встаёт на паузу и ждёт его.
## Сколько ждать, решает посредник (server/src/index.js), сообщения разбирает relay_peer.gd.
## Когда хост вернулся, он рассылает снимок матча (как вернувшемуся игроку) и общий отсчёт: дальше играют все сразу.

const GO := 3.0                # отсчёт перед продолжением, с
const NO_GO := 6.0             # гость: хост вернулся, а отсчёта всё нет — играем дальше сами

var game: Node
var panel: ColorRect
var title: Label
var note: Label
var leave_btn: Button
var _left := 0.0               # сколько ещё ждём хоста, с
var _go := 0.0                 # идёт отсчёт
var _silent := 0.0             # гость: хост вернулся, ждём отсчёт
var _on := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# на паузе должны работать только это окно и то, чем его нажимают
	game.pad_nav.process_mode = Node.PROCESS_MODE_ALWAYS
	if game.touch != null:
		game.touch.process_mode = Node.PROCESS_MODE_ALWAYS
	panel = game._overlay(0.7)
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	panel.visible = false
	var box: VBoxContainer = game._card_box(panel, 14, 520)
	title = game._make_label(30)
	box.add_child(title)
	note = game._make_label(18)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(460, 0)
	note.modulate = Color(1, 1, 1, 0.75)
	box.add_child(note)
	leave_btn = game._make_button("Выйти в меню", func() -> void: game._back_to_menu(""))
	box.add_child(leave_btn)
	Net.host_waiting.connect(_on_waiting)
	Net.host_back.connect(_on_back)
	Net.host_woke.connect(_on_woke)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and Net.mode == "relay" and Net.room_mine:
		multiplayer.multiplayer_peer.call("away")


func active() -> bool:
	return _on


## Матч брошен или закончен иначе: снять паузу.
func stop() -> void:
	if not _on:
		return
	_on = false
	_left = 0.0
	_go = 0.0
	_silent = 0.0
	panel.visible = false
	get_tree().paused = false
	if game.autotest:
		print("[wait] играем дальше, фаза %d" % game.phase)


func _in_match() -> bool:
	return game.phase in [game.Phase.COUNTDOWN, game.Phase.FIGHT, game.Phase.ROUND_END, game.Phase.PICK, game.Phase.MATCH_OVER]


func _hold() -> void:
	if not _on:
		_on = true
		if game.touch != null:
			game.touch.release_all()
	get_tree().paused = true
	panel.visible = true
	panel.move_to_front()


func _on_waiting(left: float) -> void:
	if game.autotest and not _on:
		print("[wait] ждём хоста %d с, фаза %d" % [left, game.phase])
	_left = left
	if not _in_match():
		if game.phase == game.Phase.WAITING:
			game.lobby_status.text = "Связь пропала. Возвращаемся в комнату…" if Net.room_mine else "Создатель комнаты свернул игру. Ждём его."
		return
	_go = 0.0
	_silent = 0.0
	_hold()
	leave_btn.visible = true
	title.text = "Связь пропала" if Net.room_mine else "Создатель комнаты отошёл"
	_show_left()


func _show_left() -> void:
	note.visible = true
	var s := maxi(0, ceili(_left))
	note.text = (tr("Возвращаемся в комнату, друзья ждут. Осталось %d:%02d") if Net.room_mine else tr("Матч на паузе и продолжится, когда он вернётся. Ждём ещё %d:%02d")) % [s / 60, s % 60]


func _on_back() -> void:
	if _on:
		_left = 0.0
		_silent = NO_GO
		note.text = "Создатель комнаты вернулся…"
	elif game.phase == game.Phase.WAITING:
		game.lobby_status.text = "Подключено. Ждём, пока хост начнёт игру."


## Хост снова на месте: выравниваем матч у всех и даём отсчёт.
func _on_woke(_secs: float) -> void:
	if not multiplayer.is_server():
		return
	if not _in_match():
		stop()
		if game.phase == game.Phase.WAITING:
			game.lobby_status.text = ""
		return
	game._set_pause(false)
	game.rejoin.host_sync_all()
	rpc_go.rpc(GO, game.rejoin.between())


@rpc("authority", "call_local", "reliable")
func rpc_go(secs: float, between: bool) -> void:
	if not _in_match():
		return
	if game.autotest:
		var out: Array = []
		for id in game.tanks:
			out.append("%d:%s:%d" % [id, game.tanks[id].position.round(), game.tanks[id].hp])
		print("[wait] отсчёт, фаза %d раунд %d танки %s" % [game.phase, game.round_num, out])
	if between and not game.rejoin.between():
		rpc_lost_track.rpc_id(1)   # пока связи не было, раунд или матч закончился без нас
	_left = 0.0
	_silent = 0.0
	_go = secs
	_hold()
	leave_btn.visible = false
	note.visible = false
	_show_go()


@rpc("any_peer", "reliable")
func rpc_lost_track() -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and game.players.has(id) and _in_match():
		game.rejoin.send_state(id)


func _show_go() -> void:
	title.text = tr("Продолжаем через %d") % ceili(_go)


func _process(delta: float) -> void:
	if not _on:
		return
	var d := delta / maxf(0.01, Engine.time_scale)
	if _go > 0.0:
		_go -= d
		if _go <= 0.0:
			stop()
		else:
			_show_go()
	elif _silent > 0.0:
		_silent -= d
		if _silent <= 0.0:
			stop()
	elif _left > 0.0:
		_left = maxf(0.0, _left - d)
		_show_left()
	if _on and not _in_match():
		stop()
