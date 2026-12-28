extends MultiplayerPeerExtension
## Игра по интернету через посредника (server/ в репозитории): комната с кодом вместо IP и Steam.
## Гость связан только с хостом, пакеты между гостями пересылает хост (как в Steam: server_relay).
## За один проход копим все пакеты в одно сообщение: посредник считает сообщения, а не байты.
## Запись: [int32 кому/от кого][uint8 способ доставки][uint32 длина][данные].

signal opened(code: String)          # комната создана или вошли в неё
signal failed(why: String, info: Dictionary)   # не пустили: no_room, full, version, network
signal lost(why: String)             # были в игре, связь закончилась
signal waiting(left: float)          # хоста нет, ждём его ещё столько секунд (гость; хост — пока сам возвращается)
signal back                          # гость: хост вернулся
signal woke(secs: float)             # хост: нас ждали столько секунд
signal way_changed(id: int, direct: bool)   # прямая связь с игроком появилась или пропала

const DirectLink := preload("res://scripts/direct_link.gd")

const HEAD := 9
const SEND_EVERY := 0.03             # не чаще 33 сообщений в секунду
const BACKLOG := 24576               # столько байт не ушло — связь не успевает, неважное пропускаем
const CONNECT_WAIT := 12.0
const SILENT := 10.0                 # от посредника ничего нет: связь пропала
const HERE_EVERY := 1.5              # нечего отправить: подаём голос, иначе посредник сочтёт нас пропавшими
const RETRY_EVERY := 2.0             # хост: связь оборвалась, пробуем вернуться в свою комнату
const RETRY_FOR := 170.0             # посредник держит комнату чуть дольше (LOST_MS)
const RETRY_WAIT := 6.0              # столько ждём ответа одной попытки
const SLEPT := 2.5                   # нас не опрашивали столько: игра была свёрнута, тишина ничего не значит

var ws := WebSocketPeer.new()
var code := ""
var host := false
var bytes_out := 0
var frames_out := 0

var _id := 0
var _status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _in: Array = []                  # [от кого, способ, данные]
var _out := PackedByteArray()
var _sent_at := 0.0
var _started := 0.0
var _heard := 0.0
var _peers := {}
var _target := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _channel := 0
var _refuse := false
var _ended := false
var _url := ""
var _ver := ""
var _key := ""                       # хост: с ним посредник пустит обратно в комнату
var _polled := 0.0
var _lost_at := 0.0                  # хост: когда оборвалась связь; 0 — связь есть
var _tried := 0.0
var _wait := false                   # гость: ждём хоста
var direct := true                   # можно ли соединяться напрямую (настройка, вход из общего списка)
var links := {}                      # id -> DirectLink
var _flush_soon := false


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## url — адрес посредника (wss://…); p_code пустой — создаём комнату.
func start(url: String, version: String, p_code := "") -> Error:
	host = p_code == ""
	_url = url
	_ver = version.uri_encode()
	_new_ws()
	var path := "/host?wait=1&ver=" + _ver if host else "/join?ver=%s&code=%s" % [version.uri_encode(), p_code.uri_encode()]
	var err := ws.connect_to_url(url + path)
	if err == OK:
		_status = MultiplayerPeer.CONNECTION_CONNECTING
		_started = now()
		_heard = _started
		_polled = _started
	return err


func _new_ws() -> void:
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 20
	ws.outbound_buffer_size = 1 << 20
	ws.max_queued_packets = 4096


## Хост сворачивает игру: сказать гостям сразу, пока система нас не остановила.
func away() -> void:
	if host and _status == MultiplayerPeer.CONNECTION_CONNECTED and _lost_at == 0.0:
		_flush()
		say({"t": "away"})
		ws.poll()


func say(d: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(d))


func _poll() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	var slept := now() - _polled > SLEPT
	_polled = now()
	ws.poll()
	var st := ws.get_ready_state()
	while ws.get_available_packet_count() > 0:
		var p := ws.get_packet()
		_heard = now()
		if ws.was_string_packet():
			_control(p.get_string_from_utf8())
			if _ended:
				return
		else:
			_unpack(p)
	if _lost_at > 0.0:
		_return_to_room(st)
		return
	if slept:
		_heard = now()
	if st == WebSocketPeer.STATE_CLOSED:
		if _key != "" and (ws.get_close_code() < 4000 or ws.get_close_code() == 4003):
			_drop_link()
			return
		var why := ws.get_close_reason().split(":") if ws.get_close_code() >= 4000 else PackedStringArray(["network"])
		_end(why[0], {"ver": why[1]} if why.size() > 1 else {})
		return
	if _status == MultiplayerPeer.CONNECTION_CONNECTING:
		if now() - _started > CONNECT_WAIT:
			_end("network")
		return
	# посредник до 0.27.0 на голос не отвечает (ключа у нас тогда нет): хост один в комнате ничего не слышит, и это нормально
	if (not _peers.is_empty() or _key != "") and now() - _heard > SILENT:
		if _key != "":
			_drop_link()
		else:
			_end("network")
		return
	if now() - _sent_at >= HERE_EVERY:
		_sent_at = now()
		say({"t": "here"})
	for id in links:
		links[id].poll()
	if not _out.is_empty() and now() - _sent_at >= SEND_EVERY:
		_flush()


## Хост: связь оборвалась. Гости и матч остаются, а мы стучимся обратно с ключом комнаты.
func _drop_link() -> void:
	_lost_at = now()
	_tried = 0.0
	_out = PackedByteArray()
	waiting.emit(RETRY_FOR)


func _return_to_room(st: int) -> void:
	if now() - _lost_at > RETRY_FOR:
		_end("network")
	elif st == WebSocketPeer.STATE_CLOSED and ws.get_close_code() >= 4000 and ws.get_close_code() != 4003 and _tried > 0.0:
		_end(ws.get_close_reason().split(":")[0])   # комнаты больше нет
	elif _tried == 0.0 or (now() - _tried > RETRY_EVERY and st == WebSocketPeer.STATE_CLOSED) or now() - _tried > RETRY_WAIT:
		_tried = now()
		ws.close(-1)
		_new_ws()
		ws.connect_to_url("%s/host?ver=%s&code=%s&key=%s" % [_url, _ver, code, _key.uri_encode()])


func _flush() -> void:
	if _out.is_empty() or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	ws.send(_out)
	bytes_out += _out.size()
	frames_out += 1
	_sent_at = now()
	_out = PackedByteArray()


func _unpack(b: PackedByteArray) -> void:
	if _wait:
		_wait = false
		back.emit()
	var p := 0
	while p + HEAD <= b.size():
		var from := b.decode_s32(p)
		var n := b.decode_u32(p + 5)
		if p + HEAD + n > b.size():
			return
		if b[p + 4] >= 16:
			if links.has(from):
				links[from].on_relay(b[p + 4], b.slice(p + HEAD, p + HEAD + n))
		elif _peers.has(from):
			_in.append([from, b[p + 4], b.slice(p + HEAD, p + HEAD + n)])
		p += HEAD + n


func _control(t: String) -> void:
	var d = JSON.parse_string(t)
	if typeof(d) != TYPE_DICTIONARY:
		return
	match str(d.get("t", "")):
		"hello":
			if _lost_at > 0.0:
				_resumed(d.get("peers", []))
				return
			_key = str(d.get("key", ""))
			_id = int(d["id"])
			code = str(d["code"])
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			opened.emit(code)
			if not host:
				_peers[1] = true
				if direct:
					_link(1, true)
				peer_connected.emit(1)
		"err":
			_end(str(d.get("why", "")), d)
		"bye":
			_end(str(d.get("why", "")))
		"wait":
			if d.has("left"):   # старый посредник времени не сообщает и посреди матча хоста не ждёт
				_wait = true
				waiting.emit(float(d["left"]))
		"back":
			for id in links:
				links[id].resumed()
			if _wait:
				_wait = false
				back.emit()
		"woke":
			woke.emit(float(d.get("s", 0)))
		"join":
			var id := int(d["id"])
			if _refuse:
				say({"t": "kick", "id": id})
			else:
				_heard = now()
				_peers[id] = true
				peer_connected.emit(id)
		"leave":
			_gone(int(d["id"]))
		"sig":
			var who := int(d.get("from", 0))
			if direct and _peers.has(who):
				if not links.has(who):
					_link(who, false)
				links[who].on_sig(d.get("d"))


## Хост снова в комнате: кто-то мог уйти или войти, пока нас не было.
func _resumed(ids: Array) -> void:
	_lost_at = 0.0
	_heard = now()
	_sent_at = 0.0
	ids = ids.map(func(i): return int(i))
	for id in _peers.keys():
		if not ids.has(id):
			_gone(id)
	for id in ids:
		if not _peers.has(id):
			_peers[id] = true
			peer_connected.emit(id)
	for id in links:
		links[id].resumed()   # пакеты, что были в пути через посредника, пропали


func _gone(id: int) -> void:
	if links.has(id):
		links[id].close()
		links.erase(id)
	if _peers.erase(id):
		_in = _in.filter(func(r): return r[0] != id)
		peer_disconnected.emit(id)


func _end(why: String, info := {}) -> void:
	if _ended:
		return
	_ended = true
	var was := _status
	for id in _peers.keys():
		_gone(id)
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	ws.close()
	if was == MultiplayerPeer.CONNECTION_CONNECTING:
		failed.emit(why, info)
	elif was == MultiplayerPeer.CONNECTION_CONNECTED:
		lost.emit(why)


# ---------- MultiplayerPeer ----------

func _put_packet_script(b: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if _peers.is_empty() or _lost_at > 0.0:
		return OK
	var rest: Array = []   # кому через посредника, если части игроков уже шлём напрямую
	var split := false
	for id: int in _peers:
		if _target == 0 or _target == id or _target < 0 and _target != -id:
			if links.has(id) and links[id].takes():
				split = true
				links[id].send(_mode, b)
			else:
				rest.append(id)
	if not _flush_soon:
		_flush_soon = true
		_flush_end.call_deferred()   # в конце кадра, а не в начале следующего
	if _mode != MultiplayerPeer.TRANSFER_MODE_RELIABLE and relay_busy():
		return OK   # положение танков устареет, пока дойдёт: лучше отправим следующее
	if not split:
		_record(_target, _mode, b)
	else:
		for id in rest:
			_record(id, _mode, b)
	return OK


func _record(to: int, kind: int, b: PackedByteArray) -> void:
	var h := PackedByteArray()
	h.resize(HEAD)
	h.encode_s32(0, to)
	h[4] = kind
	h.encode_u32(5, b.size())
	_out.append_array(h)
	_out.append_array(b)
	if _out.size() > 200000:
		_flush()


# ---------- прямая связь (direct_link.gd) ----------

func _link(id: int, caller: bool) -> void:
	var l := DirectLink.new()
	links[id] = l
	l.setup(self, id, caller)


func _flush_end() -> void:
	_flush_soon = false
	for id in links:
		links[id].flush()
	if now() - _sent_at >= SEND_EVERY:
		_flush()


## Служебная запись прямой связи (способ 16 и больше): посредник передаёт её как обычную.
func relay_link(id: int, kind: int, b: PackedByteArray) -> void:
	if _status == MultiplayerPeer.CONNECTION_CONNECTED:
		_record(id, kind, b)


func relay_busy() -> bool:
	return ws.get_current_outbound_buffered_amount() + _out.size() > BACKLOG


func link_in(id: int, mode: int, b: PackedByteArray) -> void:
	if _peers.has(id):
		_in.append([id, mode, b])


func link_changed(id: int, on: bool) -> void:
	way_changed.emit(id, on)


func _get_packet_script() -> PackedByteArray:
	return _in.pop_front()[2] if not _in.is_empty() else PackedByteArray()


func _get_available_packet_count() -> int:
	return _in.size()


func _get_max_packet_size() -> int:
	return 1 << 18


func _get_packet_peer() -> int:
	return _in[0][0] if not _in.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return _in[0][1] if not _in.is_empty() else MultiplayerPeer.TRANSFER_MODE_RELIABLE


func _get_packet_channel() -> int:
	return 0


func _set_transfer_channel(c: int) -> void:
	_channel = c


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(m: MultiplayerPeer.TransferMode) -> void:
	_mode = m


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _set_target_peer(id: int) -> void:
	_target = id


func _is_server() -> bool:
	return host


func _is_server_relay_supported() -> bool:
	return true


func _get_unique_id() -> int:
	return 1 if host else _id


func _set_refuse_new_connections(on: bool) -> void:
	_refuse = on


func _is_refusing_new_connections() -> bool:
	return _refuse


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status


func _disconnect_peer(id: int, _force: bool) -> void:
	if host:
		if links.has(id):
			links[id].finish()
		_flush()   # сначала причина отказа, потом отключение
		say({"t": "kick", "id": id})
		_gone(id)


func _close() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	for id in links:
		links[id].finish()
	_flush()
	_ended = true
	for id in links:
		links[id].close()
	links.clear()
	_peers.clear()
	_in.clear()
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	ws.close(1000, "bye")
	# дослать закрытие: после close() мультиплеер нас больше не опрашивает
	for i in 3:
		ws.poll()
