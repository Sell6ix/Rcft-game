extends SceneTree
## Проверка прямой связи (direct_link.gd) без сети: два конца в одном процессе, UDP по 127.0.0.1,
## вместо посредника — очередь с задержкой 60 мс. Важные пакеты должны прийти все, по одному и по порядку,
## что бы ни случилось с прямой связью и с комнатой.
## godot --headless --path . --script scripts/direct_tests.gd

const DirectLink := preload("res://scripts/direct_link.gd")
const REL := MultiplayerPeer.TRANSFER_MODE_RELIABLE
const UNREL := MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
const ORD := MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED


class End:
	var link := DirectLink.new()
	var other: End
	var wire: Array = []        # [когда, вид, данные]
	var got: Array = []
	var unrel := {}
	var dups := 0
	var last_ord := 0
	var bad_ord := 0
	var sent := 0
	var usent := 0
	var relayed := 0
	var ways: Array = []
	var broken := false         # комната потеряла пакеты в пути

	func say(d: Dictionary) -> void:
		wire.append([Time.get_ticks_msec() + 60, "sig", JSON.parse_string(JSON.stringify(d["d"]))])

	func relay_link(_id: int, kind: int, b: PackedByteArray) -> void:
		relayed += 1
		if not broken:
			wire.append([Time.get_ticks_msec() + 60, kind, b.duplicate()])

	func relay_busy() -> bool:
		return false

	func link_changed(_id: int, on: bool) -> void:
		ways.append(on)

	func link_in(_id: int, mode: int, b: PackedByteArray) -> void:
		var n := b.decode_u32(0)
		if mode == REL:
			got.append(n)
		elif unrel.has(n):
			dups += 1
		else:
			unrel[n] = true
			if mode == ORD:
				if n < last_ord and link._opened:
					bad_ord += 1
				last_ord = maxi(last_ord, n)

	func pump() -> void:
		while not wire.is_empty() and wire[0][0] <= Time.get_ticks_msec():
			var w: Array = wire.pop_front()
			if w[1] is String:
				other.link.on_sig(w[2])
			elif w[1] < 0:
				other.link_in(1, -1 - int(w[1]), w[2])
			else:
				other.link.on_relay(w[1], w[2])
		link.poll()

	func put(mode: int, size: int) -> void:
		var b := PackedByteArray()
		b.resize(maxi(4, size))
		if mode == REL:
			sent += 1
			b.encode_u32(0, sent)
		else:
			usent += 1
			b.encode_u32(0, usent)
		if link.takes():
			link.send(mode, b)
		elif not broken:
			# как в relay_peer.gd: до прямой связи пакеты идут без номеров
			wire.append([Time.get_ticks_msec() + 60, -1 - mode, b])


var a := End.new()
var b := End.new()
var fails := 0


func _initialize() -> void:
	_run()


func ok(name: String, good: bool, info := "") -> void:
	if not good:
		fails += 1
	print("[direct] %s %s %s" % ["OK  " if good else "FAIL", name, info])


func play(sec: float, load_on := true) -> void:
	var end := Time.get_ticks_msec() + int(sec * 1000)
	while Time.get_ticks_msec() < end:
		for s: End in [a, b]:
			s.pump()
			if load_on:
				s.put(UNREL, 40)
				s.put(ORD, 40)
				if randf() < 0.4:
					s.put(REL, randi_range(4, 300))
				if randf() < 0.01:
					s.put(REL, 90000)   # крупный: только через посредника
			s.link.flush()
		await process_frame


func check(name: String) -> void:
	await play(4.5, false)   # дослать хвосты
	for s: End in [a, b]:
		var want := range(1, s.sent + 1)
		ok(name + ": важное пришло всё и по порядку", s.other.got == want, "%d из %d" % [s.other.got.size(), s.sent])
		ok(name + ": повторов и старых нет", s.other.dups == 0 and s.other.bad_ord == 0, "%d %d" % [s.other.dups, s.other.bad_ord])
		ok(name + ": неподтверждённого не осталось", s.link._unacked.is_empty(), str(s.link._unacked.size()))


func _run() -> void:
	Engine.max_fps = 60
	seed(7)
	DirectLink.stun_test = [["127.0.0.1", 9]]
	a.other = b
	b.other = a
	b.link.setup(b, 2, false)
	a.link.setup(a, 1, true)
	await play(2.0)
	ok("связь нашлась сама", a.link.fast and b.link.fast, a.link.detail())
	ok("задержка меньше, чем через посредника", a.link.rtt < 0.06 and a.link.relay_rtt > 0.1, "%.3f / %.3f" % [a.link.rtt, a.link.relay_rtt])
	await check("обычная игра")
	var r := a.relayed
	await play(3.0, false)
	ok("посредник почти не занят", a.relayed - r <= 4, str(a.relayed - r))
	DirectLink.drop_test = 0.1
	await play(4.0)
	await check("потери 10%")
	DirectLink.drop_test = 0.45
	await play(4.0)
	ok("при больших потерях шлём и через посредника", a.link.both or not a.link.fast, a.link.detail())
	await check("потери 45%")
	DirectLink.drop_test = 0.0
	await play(3.0)
	for i in 5:   # связь мигает
		DirectLink.drop_test = 1.0
		await play(randf_range(0.2, 1.2))
		DirectLink.drop_test = 0.0
		await play(randf_range(0.2, 1.2))
	await check("связь мигает")
	DirectLink.drop_test = 1.0
	var n := b.unrel.size()
	await play(1.0)
	ok("обрыв замечен за секунду", not a.link.fast and not b.link.fast)
	ok("пока обрыв, данные идут через посредника", b.unrel.size() - n > 60, str(b.unrel.size() - n))
	# комната переподключается: всё, что было в пути, пропало
	a.broken = true
	b.broken = true
	a.wire.clear()
	b.wire.clear()
	await play(0.7)
	a.broken = false
	b.broken = false
	a.link.resumed()
	b.link.resumed()
	await check("комната переподключилась")
	await play(8.0)
	ok("связь признана потерянной", a.link.state != DirectLink.UP and b.link.state != DirectLink.UP)
	DirectLink.drop_test = 0.0
	await play(12.0)
	ok("связь нашлась заново", a.link.fast and b.link.fast, a.link.detail())
	await check("после нового поиска")
	print("[direct] итог: ошибок %d" % fails)
	quit(1 if fails else 0)
