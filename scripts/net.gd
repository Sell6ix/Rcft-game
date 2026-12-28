extends Node
## Сеть: прямое подключение по IP (ENet) и Steam-лобби (GodotSteam).
## Steam подключается динамически: без плагина GodotSteam проект всё равно работает.

signal status(text: String)
signal hosting_started
signal lobby_ready
signal invited                          # игрок принял приглашение: сейчас войдём в чужое лобби
signal quick_result(lobby_id: int)   # быстрый онлайн: найденное лобби (0 — не нашли)

const PORT := 24567
const STEAM_APP_ID := 480  # тестовый Spacewar. Замените на свой App ID после регистрации в Steamworks.
const LOBBY_TYPE_FRIENDS_ONLY := 1
const LOBBY_TYPE_PUBLIC := 2
const QUICK_MAX := 4
var quick_lobby := false
const ENTER_RESPONSE_SUCCESS := 1

var steam: Object = null
var steam_ok := false
var lobby_id := 0
var mode := "offline"  # offline | enet | steam | relay


const SlotMultiplayer := preload("res://scripts/slot_multiplayer.gd")
var api := SlotMultiplayer.new()   # сеть с постоянными «местами» игроков (возврат в матч)
var join_addr := ""                # куда подключались по IP


func _enter_tree() -> void:
	get_tree().set_multiplayer(api)


func _ready() -> void:
	multiplayer.peer_connected.connect(func(id: int) -> void:
		if multiplayer.is_server() and not api.alias.is_empty():
			rpc_aliases.rpc_id(id, api.alias))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="):   # отладка: свой посредник, например ws://127.0.0.1:8787
			relay_url = a.substr(8)
			relay_test = true
		elif a == "--no-direct":   # отладка: только через посредника
			Profile.set_deferred("direct_on", false)
		elif a.begins_with("--stun="):   # отладка: свои STUN-серверы, адрес:порт через запятую
			for s in a.substr(7).split(","):
				RelayPeer.DirectLink.stun_test.append([s.get_slice(":", 0), int(s.get_slice(":", 1))])
	_init_steam()


## Хост: место в матче -> настоящий сетевой id вернувшегося игрока.
func set_aliases(table: Dictionary) -> void:
	api.set_aliases(table)
	rpc_aliases.rpc(table)


@rpc("authority", "call_remote", "reliable")
func rpc_aliases(table: Dictionary) -> void:
	api.set_aliases(table)


var rtt := {}  # peer_id -> время туда-обратно до хоста, с (хост знает всех и рассылает таблицу)
var loss := {}  # peer_id -> доля потерянных пингов (0..1), считает хост
var jitter := {}  # peer_id -> разброс пинга, с
var _ping_acc := 0.0
var _ping_sent := {}
var _ping_got := {}


func _process(delta: float) -> void:
	if steam_ok:
		steam.call("run_callbacks")
	_ping_acc += delta
	if _ping_acc >= 0.5 and multiplayer.has_multiplayer_peer() and is_online() and multiplayer.is_server():
		_ping_acc = 0.0
		var now := Time.get_ticks_usec()
		for p in multiplayer.get_peers():
			_rpc_ping.rpc_id(p, now)
			_ping_sent[p] = int(_ping_sent.get(p, 0)) + 1
			if int(_ping_sent[p]) >= 20:  # окно ~10 с
				loss[p] = clampf(1.0 - float(_ping_got.get(p, 0)) / float(_ping_sent[p]), 0.0, 1.0)
				_ping_sent[p] = 0
				_ping_got[p] = 0
		_rpc_rtt_table.rpc(rtt, loss, jitter)


func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer) \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


@rpc("authority", "call_remote", "unreliable")
func _rpc_ping(t: int) -> void:
	_rpc_pong.rpc_id(1, t)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_pong(t: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	var r := float(Time.get_ticks_usec() - t) / 1000000.0
	if rtt.has(id):
		jitter[id] = lerpf(float(jitter.get(id, 0.0)), absf(r - float(rtt[id])), 0.3)
	rtt[id] = r if not rtt.has(id) else lerpf(float(rtt[id]), r, 0.3)
	_ping_got[id] = int(_ping_got.get(id, 0)) + 1


@rpc("authority", "call_remote", "unreliable")
func _rpc_rtt_table(table: Dictionary, ltable: Dictionary = {}, jtable: Dictionary = {}) -> void:
	rtt = table
	loss = ltable
	jitter = jtable


## Насколько устарело состояние, пришедшее от sender (через хост), в секундах.
func latency_from(sender: int) -> float:
	var me := multiplayer.get_unique_id()
	var l := 0.0
	if me != 1:
		l += float(rtt.get(me, 0.0)) * 0.5
	if sender != 1 and sender != me:
		l += float(rtt.get(sender, 0.0)) * 0.5
	return clampf(l, 0.0, 0.25)


# ---------- ENet (по IP) ----------

func host_enet() -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 3)
	if err != OK:
		status.emit(tr("Не удалось открыть порт %d (ошибка %d)") % [PORT, err])
		return false
	multiplayer.multiplayer_peer = peer
	mode = "enet"
	status.emit(tr("Сервер запущен на порту %d. Ждём игроков…") % PORT)
	hosting_started.emit()
	return true


func join_enet(address: String) -> bool:
	join_addr = address
	var peer := ENetMultiplayerPeer.new()
	var port := PORT
	if address.count(":") == 1:  # «адрес:порт»
		port = int(address.get_slice(":", 1))
		address = address.get_slice(":", 0)
	var err := peer.create_client(address, port)
	if err != OK:
		status.emit(tr("Не удалось подключиться (ошибка %d)") % err)
		return false
	multiplayer.multiplayer_peer = peer
	mode = "enet"
	status.emit(tr("Подключаемся к %s…") % address)
	return true


# Быстрее замечать пропавшего игрока/хоста (по умолчанию ENet ждёт до 30 с).
func tune_timeout(id: int) -> void:
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer:
		var pp: ENetPacketPeer = (peer as ENetMultiplayerPeer).get_peer(api.real(id))
		if pp:
			pp.set_timeout(0, 3000, 8000)


# ---------- По интернету через посредника (телефон и ПК, без Steam) ----------

const RelayPeer := preload("res://scripts/relay_peer.gd")
## Адрес посредника (папка server/): он не секретный. Пусто — кнопок «по коду» в игре нет.
const RELAY_URL := "wss://rcft-online.rcft-tanks.workers.dev"
signal way_changed(id: int)          # игрок переключился на прямую связь или обратно
signal rooms_loaded(rooms: Array, ok: bool)
signal host_waiting(left: float)   # создатель комнаты пропал, ждём (или сами возвращаемся в свою)
signal host_back
signal host_woke(secs: float)      # мы хост и вернулись, гости ждали
var relay_url := RELAY_URL
var relay_test := false
var room_code := ""
var room_public := true
var room_mine := false   # комнату создали мы: если связь пропадёт, «хост отключился» — неправда
var _room_meta := {}
var _rooms_http: HTTPRequest


func relay_available() -> bool:
	return relay_url != ""


static func is_code(t: String) -> bool:
	return t.length() == 6 and t.is_valid_int() and t[0] != "-" and t[0] != "+"


func host_relay(public: bool) -> bool:
	room_public = public
	return _start_relay("")


## direct — можно ли соединяться с хостом напрямую. При входе в чужую комнату из общего списка нельзя:
## прямая связь показывает игрокам IP-адреса друг друга, поэтому с незнакомыми играем через посредника.
func join_relay(code: String, direct := true) -> bool:
	if not direct:
		_strangers[code] = true
	return _start_relay(code)


var _strangers := {}   # коды комнат, найденных в общем списке: возврат в матч туда же и тоже не напрямую


## Как сейчас идут данные: "" (не по коду), «напрямую», «через сервер». id 0 — самая плохая связь.
func way(id := 0) -> String:
	if mode != "relay":
		return ""
	var links: Dictionary = multiplayer.multiplayer_peer.get("links")
	if id != 0:
		id = api.real(id)
		return links[id].text() if links.has(id) else tr("через сервер")
	for p in multiplayer.multiplayer_peer.get("_peers"):
		if not links.has(p) or not links[p].fast:
			return tr("через сервер")
	return tr("напрямую")


func way_detail(id: int) -> String:
	var links = multiplayer.multiplayer_peer.get("links") if mode == "relay" else null
	id = api.real(id)
	return links[id].detail() if links != null and links.has(id) else way(id)


func _start_relay(code: String) -> bool:
	var peer: MultiplayerPeerExtension = RelayPeer.new()
	peer.failed.connect(_on_relay_failed)
	peer.waiting.connect(func(left: float) -> void: host_waiting.emit(left))
	peer.back.connect(func() -> void: host_back.emit())
	peer.woke.connect(func(secs: float) -> void:
		_room_meta = {}
		host_woke.emit(secs))
	peer.direct = Profile.direct_on and not _strangers.has(code)
	peer.way_changed.connect(func(id: int, _on: bool) -> void: way_changed.emit(id))
	if peer.start(relay_url, Profile.GAME_VERSION, code) != OK:
		status.emit("Не удалось подключиться к серверу. Проверьте интернет.")
		return false
	relay_error = ""
	join_addr = code
	room_code = code
	room_mine = code == ""
	_room_meta = {}
	mode = "relay"
	status.emit("Создаём комнату…" if code == "" else tr("Входим в комнату %s…") % code)
	if code == "":
		peer.opened.connect(func(c: String) -> void:
			room_code = c
			status.emit("")
			hosting_started.emit())
	multiplayer.multiplayer_peer = peer
	return true


func _on_relay_failed(why: String, info: Dictionary) -> void:
	match why:
		"no_room": relay_error = tr("Комнаты с таким кодом нет. Проверьте код или попросите новый.")
		"full": relay_error = tr("В комнате нет мест.")
		"version": relay_error = tr("Разные версии игры: у хоста v%s, у вас v%s. Обновите игру.") % [str(info.get("ver", "?")), Profile.GAME_VERSION]
		_: relay_error = tr("Не удалось подключиться к серверу. Проверьте интернет.")


var relay_error := ""   # почему не пустили: показывает меню


## Хост: что написано о комнате в списке открытых игр.
func room_meta(d: Dictionary) -> void:
	if mode != "relay" or not multiplayer.is_server() or room_code == "":
		return
	d["pub"] = room_public
	if d.hash() == _room_meta.hash():
		return
	_room_meta = d.duplicate()
	d["t"] = "meta"
	multiplayer.multiplayer_peer.call("say", d)


func load_rooms() -> void:
	if _rooms_http == null:
		_rooms_http = HTTPRequest.new()
		_rooms_http.timeout = 8.0
		add_child(_rooms_http)
		_rooms_http.request_completed.connect(func(res: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
			var d = JSON.parse_string(body.get_string_from_utf8()) if res == HTTPRequest.RESULT_SUCCESS and code == 200 else null
			rooms_loaded.emit(d if d is Array else [], d is Array))
	if _rooms_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_rooms_http.request(("http" + relay_url.trim_prefix("ws")) + "/rooms?ver=" + Profile.GAME_VERSION.uri_encode())


# ---------- Steam ----------

func steam_available() -> bool:
	return steam_ok and ClassDB.class_exists("SteamMultiplayerPeer")


func steam_problem() -> String:
	if not Engine.has_singleton("Steam"):
		return "Плагин GodotSteam не установлен (см. README)."
	if not steam_ok:
		return "Steam не запущен или не удалось инициализировать Steam API."
	if not ClassDB.class_exists("SteamMultiplayerPeer"):
		return "Нет SteamMultiplayerPeer: нужна сборка GodotSteam с MultiplayerPeer (см. README)."
	return ""


func _init_steam() -> void:
	if not Engine.has_singleton("Steam"):
		return
	steam = Engine.get_singleton("Steam")
	var res = steam.call("steamInitEx", STEAM_APP_ID, false)
	if typeof(res) == TYPE_DICTIONARY and int(res.get("status", 1)) == 0:
		steam_ok = true
	elif bool(steam.call("isSteamRunning")):
		steam_ok = true
	if not steam_ok:
		print(tr("Steam недоступен: %s") % [res])
		return
	steam.connect("lobby_created", _on_lobby_created)
	steam.connect("lobby_joined", _on_lobby_joined)
	steam.connect("join_requested", _on_join_requested)
	if steam.has_signal("lobby_match_list"):
		steam.connect("lobby_match_list", _on_lobby_match_list)
	if steam.has_signal("join_game_requested"):
		steam.connect("join_game_requested", _on_join_game_requested)  # «Присоединиться» в списке друзей
	# запуск игры по приглашению: +connect_lobby <id>
	var args := OS.get_cmdline_args()
	for i in args.size():
		if args[i] == "+connect_lobby" and i + 1 < args.size():
			call_deferred("join_steam_lobby", int(args[i + 1]))


func steam_name() -> String:
	if steam_ok:
		return str(steam.call("getPersonaName"))
	return ""


func host_steam() -> void:
	quick_lobby = false
	if not steam_available():
		status.emit(steam_problem())
		return
	status.emit("Создаём Steam-лобби…")
	steam.call("createLobby", LOBBY_TYPE_FRIENDS_ONLY, 3)


## Быстрый онлайн: ищем открытое лобби Rcft той же версии с местами.
var _searching := false


func quick_search() -> void:
	if not steam_available():
		quick_result.emit(0)
		return
	_searching = true
	# на тестовом App ID 480 лобби общие со всеми тестовыми играми — фильтруем по своим ключам
	steam.call("addRequestLobbyListStringFilter", "game", "rcft", 0)
	steam.call("addRequestLobbyListStringFilter", "ver", Profile.GAME_VERSION, 0)
	steam.call("addRequestLobbyListStringFilter", "quick", "1", 0)
	steam.call("addRequestLobbyListFilterSlotsAvailable", 1)
	steam.call("addRequestLobbyListDistanceFilter", 3)   # по всему миру
	steam.call("requestLobbyList")
	get_tree().create_timer(8.0).timeout.connect(func() -> void:
		if _searching:
			_searching = false
			quick_result.emit(0))


func _on_lobby_match_list(lobbies: Array) -> void:
	if not _searching:
		return
	_searching = false
	for l in lobbies:
		var id := int(l)
		if id == lobby_id:
			continue
		if str(steam.call("getLobbyData", id, "game")) != "rcft" or str(steam.call("getLobbyData", id, "ver")) != Profile.GAME_VERSION:
			continue
		if int(steam.call("getNumLobbyMembers", id)) >= QUICK_MAX:
			continue
		quick_result.emit(id)
		return
	quick_result.emit(0)


func host_steam_quick() -> void:
	if not steam_available():
		status.emit(steam_problem())
		return
	quick_lobby = true
	status.emit("Создаём открытую игру…")
	steam.call("createLobby", LOBBY_TYPE_PUBLIC, QUICK_MAX)


func invite_friend() -> void:
	if steam_ok and lobby_id != 0:
		steam.call("activateGameOverlayInviteDialog", lobby_id)


func join_steam_lobby(id: int) -> void:
	if not steam_available():
		status.emit(steam_problem())
		return
	status.emit("Входим в лобби…")
	steam.call("joinLobby", id)


# Без server_relay хост не пересылает RPC между клиентами: при 3+ игроках
# клиенты не видят друг друга (танк «стоит»). no_nagle — слать сразу, без буфера.
func _make_steam_peer() -> MultiplayerPeer:
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	peer.set("server_relay", true)
	peer.set("no_nagle", true)
	return peer


func _on_lobby_created(result: int, id: int) -> void:
	if result != 1:
		status.emit(tr("Не удалось создать лобби (код %d)") % result)
		return
	lobby_id = id
	steam.call("setLobbyJoinable", id, true)
	steam.call("setLobbyData", id, "game", "rcft")
	steam.call("setLobbyData", id, "ver", Profile.GAME_VERSION)
	steam.call("setLobbyData", id, "quick", "1" if quick_lobby else "0")
	var peer: MultiplayerPeer = _make_steam_peer()
	var err = peer.call("create_host", 0)
	if err != null and int(err) != OK:
		status.emit(tr("Ошибка SteamMultiplayerPeer.create_host: %s") % err)
		return
	multiplayer.multiplayer_peer = peer
	mode = "steam"
	status.emit(tr("Лобби создано. Пригласите друга через Steam.\nЕсли оверлей не открылся — код лобби: %d (друг вводит его в поле IP)") % id)
	hosting_started.emit()
	lobby_ready.emit()


func _on_lobby_joined(id: int, _perms: int, _locked: bool, response: int) -> void:
	if response != ENTER_RESPONSE_SUCCESS:
		status.emit(tr("Не удалось войти в лобби (код %d)") % response)
		return
	lobby_id = id
	var owner_id := int(steam.call("getLobbyOwner", id))
	if owner_id == int(steam.call("getSteamID")):
		return  # это наше же лобби
	var peer: MultiplayerPeer = _make_steam_peer()
	var err = peer.call("create_client", owner_id, 0)
	if err != null and int(err) != OK:
		status.emit(tr("Ошибка SteamMultiplayerPeer.create_client: %s") % err)
		return
	multiplayer.multiplayer_peer = peer
	mode = "steam"
	status.emit("Подключаемся к хосту…")


func _on_join_requested(id: int, _friend_id: int) -> void:
	leave()
	invited.emit()
	join_steam_lobby(id)


func _on_join_game_requested(_friend: int, connect_str: String) -> void:
	var parts := connect_str.split(" ", false)
	if parts.size() >= 2 and parts[0] == "+connect_lobby":
		leave()
		invited.emit()
		join_steam_lobby(int(parts[1]))


# ---------- Статус в Steam и достижения ----------

## Наши достижения → API-имена в Steamworks. На тестовом App ID 480 (Spacewar) есть
## только его собственные достижения, поэтому для проверки «Первая победа» привязана
## к ACH_WIN_ONE_GAME. После регистрации своего App ID заведите достижения с этими
## именами в Steamworks (или поменяйте имена справа).
const STEAM_ACH := {
	"a_win1": "ACH_WIN_ONE_GAME",
	"a_win10": "RCFT_WIN10", "a_kill50": "RCFT_KILL50", "a_kill300": "RCFT_KILL300",
	"a_match25": "RCFT_MATCH25", "a_cards50": "RCFT_CARDS50", "a_syn": "RCFT_SYNERGY",
	"a_wave10": "RCFT_WAVE10", "a_wave20": "RCFT_WAVE20", "a_poly30": "RCFT_POLY30",
	"a_poly45": "RCFT_POLY45", "a_flag1": "RCFT_FLAG1", "a_flag10": "RCFT_FLAG10",
	"a_build50": "RCFT_BUILD50", "a_modes": "RCFT_MODES",
}
var presence_text := ""


## Строка в списке друзей Steam («Rcft — Арена, 2/3»). Если есть лобби, друзья
## видят кнопку «Присоединиться».
func set_presence(text: String, players: int = 0, max_players: int = 0) -> void:
	presence_text = text
	if not steam_ok:
		return
	steam.call("setRichPresence", "status", text)
	if lobby_id != 0:
		steam.call("setRichPresence", "connect", "+connect_lobby %d" % lobby_id)
		steam.call("setRichPresence", "steam_player_group", str(lobby_id))
		steam.call("setRichPresence", "steam_player_group_size", str(maxi(players, 1)))
	else:
		steam.call("setRichPresence", "connect", "")
		steam.call("setRichPresence", "steam_player_group", "")
		steam.call("setRichPresence", "steam_player_group_size", "")


func steam_achievement(our_id: String) -> void:
	if not steam_ok or not STEAM_ACH.has(our_id):
		return
	var api: String = STEAM_ACH[our_id]
	var ok = steam.call("setAchievement", api)
	steam.call("storeStats")
	print(tr("Steam: достижение %s (%s) → %s") % [our_id, api, ok])


## При запуске: отправить в Steam уже полученные раньше достижения.
func sync_achievements() -> void:
	if not steam_ok:
		return
	for a in Profile.achievements:
		if STEAM_ACH.has(a):
			steam.call("setAchievement", STEAM_ACH[a])
	steam.call("storeStats")


# ---------- Общее ----------

func leave() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if steam_ok and lobby_id != 0:
		steam.call("leaveLobby", lobby_id)
	lobby_id = 0
	room_code = ""
	mode = "offline"
	rtt.clear()
	loss.clear()
	jitter.clear()
	_ping_sent.clear()
	_ping_got.clear()
