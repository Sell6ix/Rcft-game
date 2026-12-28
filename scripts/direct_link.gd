extends RefCounted
## Прямая связь с одним игроком (UDP) поверх комнаты посредника (relay_peer.gd): меньше задержка.
## Комната остаётся открытой всё время. Через неё игроки обмениваются адресами, и через неё же пакеты
## идут, пока прямой связи нет, если она пропала или медленнее. Переход туда и обратно игра не замечает:
## у важных пакетов сквозные номера, получатель собирает их по порядку, каким бы путём они ни пришли.
##
## Адреса: свои в домашней сети, внешний IPv4 (его говорит STUN-сервер) и IPv6. Обе стороны шлют друг
## другу одновременно, и роутеры пропускают ответ. Если оба оператора меняют порты, не выйдет — играем через посредника.
##
## UDP: [подпись 8][номер u32][эхо: номер u32, сколько держали u16 мс][потери u8, счётчик u16] + связка.
## Счётчик растёт только на выбранном адресе (у пробных пакетов 0): по нему считаем потери.
## Связка: [подтверждение u32][биты u32] + записи [способ u8][номер u32][длина u16][данные].
## Через посредника едет та же связка без шапки UDP.

const STUN := [["stun.cloudflare.com", 3478], ["stun.l.google.com", 19302]]
const HEAD := 21
const REC := 7
const MTU := 1150                    # больше не шлём: крупное уходит через посредника
const PUNCH_FOR := 8.0               # столько пробуем пробиться
const PUNCH_EVERY := 0.1
const KEEP := 0.1                    # тишина дольше — шлём пустой пакет, чтобы быстро заметить обрыв
const DEAD := 10.0                   # прямой связи нет дольше — ищем адреса заново
const RETRY := [8.0, 25.0, 60.0, 120.0, 300.0]
const GIVE_UP := 7                   # ни разу не вышло столько раз подряд: больше не пробуем
const RELAY_AGAIN := 3.0             # подтверждения нет и через посредника (комната переподключалась) — ещё раз
const RELAY_PING := 3.0               # заодно комната видит, что живы: иначе relay_peer.gd решит, что связь пропала (SILENT)
const MAX_CANDS := 12

enum { OFF, SEARCH, UP, WAIT }

static var stun_test: Array = []     # отладка: --stun=адрес:порт
static var drop_test := 0.0          # отладка: доля пакетов, которые теряем при отправке

var relay: Object                    # relay_peer.gd: say(), relay_link()
var id := 0
var caller := false                  # гость начинает, хост отвечает
var state := OFF
var fast := false                    # сейчас пакеты идут напрямую
var both := false                    # связь сомнительная: шлём обоими путями
var rtt := 0.0                       # напрямую, с
var relay_rtt := 0.0                 # через посредника, с
var loss := 0.0                      # сколько наших пакетов не доходит напрямую
var ups := 0                         # сколько раз включалась
var note := ""                       # чем кончилась последняя попытка, для журнала

var _gen := 0
var _key := PackedByteArray()
var _crypto := Crypto.new()
var _socks := {}                     # 4 / 6 -> PacketPeerUDP
var _cands := {}                     # "адрес|порт" -> {ip, port, v6, rtt, at}
var _to := ""                        # выбранный адрес
var _mine: Array = []                # свои адреса, уже отправленные игроку
var _stun_q: Array = []              # [семейство, порт, номер запроса имени, адрес]
var _stun_ids := {}
var _stun_ports := {}
var _stun_t := 0.0
var _t0 := 0.0
var _punch_t := 0.0
var _retry_at := 0.0
var _tries := 0

var _pid := 0
var _pids := {}                      # номер -> [ключ адреса, когда]
var _confirmed := -99.0              # когда отправлен последний пакет, про который знаем, что он дошёл
var _oks := 0                        # подтверждений подряд
var _echo := 0
var _echo_at := 0.0
var _seen_main := false              # игрок уже выбрал адрес: эхо ведём по нему
var _n := 0                          # счётчик отправленных на выбранный адрес
var _rx_last := 0
var _rx_n := 0
var _rx_all := 0
var _rx_loss := 0.0
var _sent_t := 0.0

var _on := false                     # важное уже нумеруем (после первого включения и до конца)
var _rseq := 0
var _useq := 0
var _unacked := {}                   # номер -> [данные, когда, попыток, когда через посредника]
var _got_ack := false
var _opened := false                 # у получателя: всё ненумерованное уже пришло
var _rx_next := 1
var _rx_buf := {}
var _rx_umax := 0
var _rx_ubits := 0
var _rx_ord := 0
var _ack_due := false
var _ack_t := 0.0
var _q: Array = []                   # записи на отправку напрямую
var _ping_t := 0.0
var _polled := 0.0
var _odd := false


static func now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func setup(p_relay: Object, p_id: int, p_caller: bool) -> void:
	relay = p_relay
	id = p_id
	caller = p_caller
	if caller:
		_search()


# ---------- поиск друг друга ----------

func _search() -> void:
	_gen += 1
	_begin()
	_tell_cands()


func _begin() -> void:
	_close_socks()
	state = SEARCH
	fast = false
	both = false
	rtt = 0.0
	loss = 0.0
	_oks = 0
	_confirmed = -99.0
	_echo = 0
	_seen_main = false
	_rx_last = 0
	_rx_n = 0
	_rx_all = 0
	_rx_loss = 0.0
	_t0 = now()
	_stun_t = 0.0
	_mine = []
	_stun_ports = {}
	_stun_ids = {}
	# по гнезду на семейство: у телефонов часто настоящий IPv6, а IPv4 за общим адресом оператора
	var v4: Array = []
	var v6: Array = []
	for a: String in IP.get_local_addresses():
		if a.contains(":"):
			if v6.size() < 2 and (a.begins_with("2") or a.begins_with("3")):   # только внешние
				v6.append(a)
		elif v4.size() < 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			v4.append(a)
	if _open(4, "0.0.0.0"):
		for a in v4:
			_mine.append([a, _socks[4].get_local_port()])
	if not v6.is_empty() and _open(6, "::"):
		for a in v6:
			_mine.append([a, _socks[6].get_local_port()])
	_stun_q = []
	var servers: Array = stun_test if not stun_test.is_empty() else STUN
	for s in servers:
		for f: int in _socks:
			_stun_q.append([f, int(s[1]), IP.resolve_hostname_queue_item(s[0], IP.TYPE_IPV4 if f == 4 else IP.TYPE_IPV6), ""])


func _open(family: int, any: String) -> bool:
	var s := PacketPeerUDP.new()
	if s.bind(0, any, 1 << 18) != OK:
		return false
	_socks[family] = s
	return true


func _tell_cands() -> void:
	var d := {"g": _gen, "c": _mine}
	if not caller:
		d["k"] = Marshalls.raw_to_base64(_key)
	relay.call("say", {"t": "sig", "to": id, "d": d})


## Адреса от игрока (через посредника).
func on_sig(d: Variant) -> void:
	if not d is Dictionary or not d.get("c") is Array:
		return
	var g := int(d.get("g", 0))
	if caller:
		if g != _gen or state != SEARCH and state != UP:
			return
		var k := Marshalls.base64_to_raw(str(d.get("k", "")))
		if k.size() != 16:
			return
		_key = k
	elif g != _gen:
		if g < _gen:
			return
		_gen = g
		_key = _crypto.generate_random_bytes(16)
		_begin()
		_tell_cands()
	for c in d["c"]:
		if c is Array and c.size() == 2 and str(c[0]).is_valid_ip_address():
			_add_cand(str(c[0]), int(c[1]))


func _add_cand(ip: String, port: int) -> String:
	var k := "%s|%d" % [ip, port]
	if not _cands.has(k) and port > 0 and port < 65536 and _cands.size() < MAX_CANDS and _socks.has(6 if ip.contains(":") else 4):
		_cands[k] = {"ip": ip, "port": port, "v6": ip.contains(":"), "rtt": 0.0, "at": -99.0, "echo": 0, "echo_at": 0.0}
	return k


func _stun_tick(t: float) -> void:
	if t - _t0 > 4.0 or t - _stun_t < 0.25:
		return
	_stun_t = t
	for q in _stun_q:
		if q[3] == "":
			if int(q[2]) == IP.RESOLVER_INVALID_ID or IP.get_resolve_item_status(q[2]) != IP.RESOLVER_STATUS_DONE:
				continue
			q[3] = IP.get_resolve_item_address(q[2])
			IP.erase_resolve_item(q[2])
			q[2] = IP.RESOLVER_INVALID_ID
			if q[3] == "":
				continue
		if _stun_ports.has([q[0], q[3]]):
			continue
		var req := PackedByteArray([0, 1, 0, 0, 0x21, 0x12, 0xA4, 0x42])
		var tid := _crypto.generate_random_bytes(12)
		req.append_array(tid)
		_stun_ids[tid] = [q[0], q[3]]
		_socks[q[0]].set_dest_address(q[3], q[1])
		_socks[q[0]].put_packet(req)


## Ответ STUN: наш внешний адрес.
func _on_stun(b: PackedByteArray) -> void:
	var tid := b.slice(8, 20)
	if not _stun_ids.has(tid) or b[0] != 1 or b[1] != 1:
		return
	var who: Array = _stun_ids[tid]
	var p := 20
	while p + 8 <= b.size():
		var ty := b[p] << 8 | b[p + 1]
		var n := b[p + 2] << 8 | b[p + 3]
		if (ty == 0x20 or ty == 1) and p + 4 + n <= b.size() and n >= (20 if b[p + 5] == 2 else 8):
			var x := ty == 0x20
			var port := (b[p + 6] << 8 | b[p + 7]) ^ (0x2112 if x else 0)
			var a := b.slice(p + 8, p + 4 + n)
			if x:
				for i in a.size():
					a[i] ^= b[4 + i]
			var ip := ""
			if b[p + 5] == 1:
				ip = "%d.%d.%d.%d" % [a[0], a[1], a[2], a[3]]
			else:
				var parts := PackedStringArray()
				for i in 8:
					parts.append("%x" % (a[i * 2] << 8 | a[i * 2 + 1]))
				ip = ":".join(parts)
			_stun_ports[who] = port
			if not [ip, port] in _mine:
				_mine.append([ip, port])
				if caller or not _key.is_empty():
					_tell_cands()
			return
		p += 4 + n + (4 - n % 4) % 4


## Роутер или оператор даёт каждому собеседнику новый порт: напрямую трудно.
func hard_nat() -> bool:
	var ports := {}
	for w in _stun_ports:
		if w[0] == 4:
			ports[_stun_ports[w]] = true
	return ports.size() > 1


# ---------- каждый кадр ----------

func poll() -> void:
	var t := now()
	if state == OFF:
		return
	if t - _polled > 0.5:
		_pids.clear()   # игра стояла (свёрнута или рывок): эти замеры задержки неверны
	_polled = t
	_ping(t)
	if state == SEARCH or state == UP:
		_stun_tick(t)
		_receive()
		_judge(t)
	if state == WAIT and caller and t >= _retry_at and (ups > 0 or _tries < GIVE_UP):
		_search()
	if state == SEARCH and t - _punch_t >= PUNCH_EVERY and not _key.is_empty():
		_punch_t = t
		for k in _cands:
			_datagram(k, [])
	elif state == UP and not fast and t - _punch_t >= 0.5:   # связь пропала: пробуем и другие адреса
		_punch_t = t
		for k in _cands:
			if k != _to:
				_datagram(k, [])
	_resend(t)
	flush()
	if state == UP and t - _sent_t >= KEEP:
		_datagram(_to, [])
	if _ack_due and not (fast and not both) and t - _ack_t >= 0.15:
		_relay([])


func _receive() -> void:
	for f: int in _socks:
		var s: PacketPeerUDP = _socks[f]
		var guard := 0
		while s.get_available_packet_count() > 0 and guard < 400:
			guard += 1
			var b := s.get_packet()
			if b.size() >= 20 and b.decode_u32(4) == 0x42A41221 and b[0] < 2:
				_on_stun(b)
				continue
			if b.size() < HEAD + 8 or _key.is_empty() or _sign(b.slice(8)) != b.slice(0, 8):
				continue
			var k := _add_cand(s.get_packet_ip(), s.get_packet_port())
			_on_datagram(k, b)


func _sign(b: PackedByteArray) -> PackedByteArray:
	# сторона входит в подпись: свой же пакет, вернувшийся обратно, не примем
	return b.slice(0, 0) if _key.is_empty() else _crypto.hmac_digest(HashingContext.HASH_SHA256, _key, b).slice(0, 8)


func _on_datagram(k: String, b: PackedByteArray) -> void:
	var t := now()
	var side := b.decode_u32(8) >> 31
	if side == (1 if caller else 0):
		return
	var pid := b.decode_u32(8) & 0x7fffffff
	var n := b.decode_u16(19)
	if n > 0:
		_seen_main = true
		var step := (n - _rx_last) & 0xffff
		if _rx_last == 0 or step < 0x8000:
			_rx_all += 1 if _rx_last == 0 else step
			_rx_last = n
		_rx_n += 1
		if _rx_all >= 60:
			_rx_loss = clampf(1.0 - float(_rx_n) / float(_rx_all), 0.0, 1.0)
			_rx_all = 0
			_rx_n = 0
	if n > 0 or not _seen_main:
		_echo = pid
		_echo_at = t
	if _cands.has(k):
		_cands[k]["echo"] = pid
		_cands[k]["echo_at"] = t
	var e := b.decode_u32(12)
	if _pids.has(e):
		var sent: Array = _pids[e]
		_pids.erase(e)
		var r := maxf(0.0005, t - float(sent[1]) - b.decode_u16(16) / 1000.0)
		if _cands.has(sent[0]):
			var c: Dictionary = _cands[sent[0]]
			c["rtt"] = r if float(c["rtt"]) == 0.0 else lerpf(float(c["rtt"]), r, 0.15)
			c["at"] = t
		if sent[0] == _to or _to == "":
			_oks += 1
			_confirmed = maxf(_confirmed, float(sent[1]))
			loss = lerpf(loss, b[18] / 255.0, 0.1)
	_bundle(b, HEAD, false)


## Куда слать и можно ли доверять прямой связи.
func _judge(t: float) -> void:
	var best := ""
	for k in _cands:
		var c: Dictionary = _cands[k]
		if t - float(c["at"]) < 1.0 and (best == "" or float(c["rtt"]) < float(_cands[best]["rtt"])):
			best = k
	if state == SEARCH:
		if best != "" and t - _t0 > 0.4:
			_to = best
			_confirmed = t
			_oks = 0
			state = UP
		elif t - _t0 > PUNCH_FOR:
			note = "нет ответа" + (", порты меняются" if hard_nat() else "") + (", STUN молчит" if _stun_ports.is_empty() else "")
			_fail(t)
		return
	if best != "" and best != _to and (t - float(_cands[_to]["at"]) > 1.0 or float(_cands[best]["rtt"]) < float(_cands[_to]["rtt"]) * 0.7 - 0.003):
		_to = best
		_confirmed = t
	rtt = float(_cands[_to]["rtt"])
	var old := t - _confirmed
	var limit := maxf(0.3, rtt * 2.0 + 0.2)
	if old > limit:
		_oks = 0
	if fast:
		if old > limit:
			_set_fast(false)
		elif relay_rtt > 0.0 and rtt > relay_rtt * 1.15 + 0.03:
			_set_fast(false)   # бывает, что путь через посредника короче
		both = loss > (0.06 if both else 0.12) or old > limit * 0.6
	elif _oks >= 6 and loss < 0.4 and (relay_rtt == 0.0 or rtt <= relay_rtt + 0.01):
		_set_fast(true)
	if old > DEAD:
		note = "связь пропала"
		_tries = 0
		_fail(t)
		_retry_at = t + 1.0


func _set_fast(on: bool) -> void:
	fast = on
	both = false
	if on:
		_tries = 0
		ups += 1
		note = ""
		if not _on:
			# всё, что ушло раньше через посредника, стоит в очереди перед этой отметкой
			_on = true
			relay.call("relay_link", id, 17, PackedByteArray())
	else:
		_oks = 0
		var t := now()
		for q in _q:
			if q[0] != MultiplayerPeer.TRANSFER_MODE_RELIABLE:
				_relay([q])
		_q.clear()
		for s in _unacked:
			_again_relay(s, t)
	relay.call("link_changed", id, on)


func _fail(t: float) -> void:
	if fast:
		_set_fast(false)
	_close_socks()
	state = WAIT
	_retry_at = t + float(RETRY[mini(_tries, RETRY.size() - 1)])
	_tries += 1
	relay.call("link_changed", id, false)


func _close_socks() -> void:
	for q in _stun_q:
		if int(q[2]) != IP.RESOLVER_INVALID_ID:
			IP.erase_resolve_item(q[2])
	_stun_q = []
	for f in _socks:
		_socks[f].close()
	_socks.clear()
	_cands.clear()
	_pids.clear()
	_to = ""


func close() -> void:
	_close_socks()
	state = OFF
	fast = false
	relay = null


# ---------- отправка ----------

## Забрать пакет себе? Пока прямой связи ни разу не было, всё идёт как раньше, через посредника.
func takes() -> bool:
	return _on


func send(mode: int, data: PackedByteArray) -> void:
	var rel := mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var q: Array
	if rel:
		_rseq += 1
		q = [mode, _rseq, data]
		_unacked[_rseq] = [data, now(), 0, -99.0]
	else:
		_useq += 1
		q = [mode, _useq, data]
	var direct := fast and data.size() + REC + 8 <= MTU
	if direct:
		_q.append(q)
	if not direct or both:
		if rel:
			_again_relay(_rseq, now())
		elif not relay.call("relay_busy"):
			_relay([q])


func _again_relay(s: int, t: float) -> void:
	_unacked[s][3] = t
	_relay([[MultiplayerPeer.TRANSFER_MODE_RELIABLE, s, _unacked[s][0]]])


func _resend(t: float) -> void:
	if _unacked.is_empty():
		return
	var rto := clampf(rtt * 1.5 + 0.03, 0.05, 0.4)
	for s: int in _unacked:
		var u: Array = _unacked[s]
		if fast and u[0].size() + REC + 8 <= MTU and t - float(u[1]) > rto * (1 + int(u[2])):
			u[1] = t
			u[2] = int(u[2]) + 1
			_q.append([MultiplayerPeer.TRANSFER_MODE_RELIABLE, s, u[0]])
			if int(u[2]) >= 2 and float(u[3]) < 0.0:   # дважды не дошло: не ждём, шлём и через посредника
				_again_relay(s, t)
		if float(u[3]) > 0.0 and t - float(u[3]) > RELAY_AGAIN:
			if not _got_ack:
				relay.call("relay_link", id, 17, PackedByteArray())
			_again_relay(s, t)


## Комната переподключилась, и пакеты в пути пропали: повторяем всё неподтверждённое.
func resumed() -> void:
	if not _on:
		return
	var t := now()
	relay.call("relay_link", id, 17, PackedByteArray())
	for s in _unacked:
		_again_relay(s, t)


## Перед отключением: всё неподтверждённое ещё и через посредника, чтобы последнее слово дошло.
func finish() -> void:
	if _on:
		flush()
		for s in _unacked:
			_again_relay(s, now())


func flush() -> void:
	if _q.is_empty() or _to == "":
		return
	var part: Array = []
	var n := 8
	for q in _q:
		if n + REC + q[2].size() > MTU and not part.is_empty():
			_datagram(_to, part)
			part = []
			n = 8
		part.append(q)
		n += REC + q[2].size()
	_q.clear()
	_datagram(_to, part)


func _pack(recs: Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_u32(0, _rx_next - 1)
	var bits := 0
	for s: int in _rx_buf:
		if s - _rx_next < 32:
			bits |= 1 << (s - _rx_next)
	b.encode_u32(4, bits)
	for q in recs:
		var p := b.size()
		b.resize(p + REC)
		b[p] = q[0]
		b.encode_u32(p + 1, q[1])
		b.encode_u16(p + 5, mini(q[2].size(), 65535))
		b.append_array(q[2])
	_ack_due = false
	_ack_t = now()
	return b


func _datagram(k: String, recs: Array) -> void:
	if not _cands.has(k) or _key.is_empty():
		return
	var c: Dictionary = _cands[k]
	var t := now()
	var b := PackedByteArray()
	b.resize(HEAD - 8)
	_pid += 1
	b.encode_u32(0, _pid | (0x80000000 if caller else 0))
	var main := state == UP and k == _to
	b.encode_u32(4, _echo if main else int(c["echo"]))
	b.encode_u16(8, clampi(int((t - (_echo_at if main else float(c["echo_at"]))) * 1000.0), 0, 65535))
	b[10] = int(_rx_loss * 255.0)
	if main:
		_n = _n % 65535 + 1
		b.encode_u16(11, _n)
	b.append_array(_pack(recs))
	_pids[_pid] = [k, t]
	if _pids.size() > 600:
		for old in _pids.keys().slice(0, 300):
			_pids.erase(old)
	if main:
		_sent_t = t
	var out := _sign(b)
	out.append_array(b)
	if drop_test > 0.0 and randf() < drop_test:
		return
	var s: PacketPeerUDP = _socks[6 if c["v6"] else 4]
	s.set_dest_address(c["ip"], c["port"])
	s.put_packet(out)


## Связка через посредника: в ней не больше одной записи, поэтому данные могут быть длиннее 64 КБ.
func _relay(recs: Array) -> void:
	relay.call("relay_link", id, 16, _pack(recs))


func _ping(t: float) -> void:
	if t - _ping_t >= (1.0 if relay_rtt == 0.0 else RELAY_PING):
		_ping_t = t
		var b := PackedByteArray()
		b.resize(9)
		b.encode_u64(1, Time.get_ticks_usec())
		relay.call("relay_link", id, 18, b)


# ---------- приём ----------

## Запись от посредника со способом 16 и больше.
func on_relay(kind: int, b: PackedByteArray) -> void:
	match kind:
		16:
			_bundle(b, 0, true)
		17:
			_opened = true
			_ack_due = true
			_deliver()
		18:
			if b.size() != 9:
				return
			if b[0] == 0:
				b[0] = 1
				relay.call("relay_link", id, 18, b)
			else:
				var r := (Time.get_ticks_usec() - b.decode_u64(1)) / 1000000.0
				# одиночный выброс — кто-то из двоих стоял; второй подряд — связь правда стала медленной
				_odd = relay_rtt > 0.0 and r > relay_rtt * 3.0 and not _odd
				if not _odd:
					relay_rtt = r if relay_rtt == 0.0 else lerpf(relay_rtt, r, 0.3)


func _bundle(b: PackedByteArray, p: int, by_relay: bool) -> void:
	if b.size() < p + 8:
		return
	var ack := b.decode_u32(p)
	var bits := b.decode_u32(p + 4)
	if not _unacked.is_empty():
		for s: int in _unacked.keys():
			if s <= ack or s - ack <= 32 and bits >> (s - ack - 1) & 1:
				_unacked.erase(s)
				_got_ack = true
	p += 8
	while p + REC <= b.size():
		var mode := b[p]
		var s := b.decode_u32(p + 1)
		var n := b.decode_u16(p + 5)
		if by_relay:
			n = b.size() - p - REC   # через посредника в связке одна запись
		p += REC
		if p + n > b.size():
			return
		var data := b.slice(p, p + n)
		p += n
		if mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE:
			_ack_due = true
			if s >= _rx_next and not _rx_buf.has(s):
				_rx_buf[s] = data
		elif _fresh(s) and (mode == MultiplayerPeer.TRANSFER_MODE_UNRELIABLE or s > _rx_ord):
			if mode != MultiplayerPeer.TRANSFER_MODE_UNRELIABLE:
				_rx_ord = s
			relay.call("link_in", id, mode, data)
	_deliver()


func _deliver() -> void:
	while _opened and _rx_buf.has(_rx_next):
		var d: PackedByteArray = _rx_buf[_rx_next]
		_rx_buf.erase(_rx_next)
		_rx_next += 1
		relay.call("link_in", id, MultiplayerPeer.TRANSFER_MODE_RELIABLE, d)


## Один и тот же пакет мог прийти двумя путями.
func _fresh(s: int) -> bool:
	if s > _rx_umax:
		var d := s - _rx_umax
		_rx_ubits = (_rx_ubits << d | 1) & 0x7fffffffffffffff if d < 63 else 1
		_rx_umax = s
		return true
	var d := _rx_umax - s
	if d >= 62 or _rx_ubits >> d & 1:
		return false
	_rx_ubits |= 1 << d
	return true


## Для окна F3 и журнала.
func text() -> String:
	var way := "через сервер" if not fast else ("обоими путями" if both else "напрямую")
	return TranslationServer.translate(way)


func detail() -> String:
	return "%s · напрямую %d мс, потери %d%% · через сервер %d мс%s" % [text(), int(rtt * 1000), int(loss * 100), int(relay_rtt * 1000), " · " + note if note != "" else ""]
