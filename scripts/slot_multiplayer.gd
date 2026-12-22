extends MultiplayerAPIExtension
## Обёртка над обычной сетью Godot: у вернувшегося в матч игрока новый сетевой id, но вся игра
## (танк, карточки, счёт) записана на старый. Здесь новый id подменяется на старый, «место»,
## поэтому get_unique_id(), get_remote_sender_id(), get_peers() и rpc_id() в коде игры
## работают с местами и ничего не знают о переподключении.

var base := SceneMultiplayer.new()
var alias: Dictionary = {}      # место -> настоящий id (только у вернувшихся)
var _slot_of: Dictionary = {}   # настоящий id -> место
var record: Dictionary = {}     # хост: имя вызова -> [путь узла, последние разосланные аргументы] (для снимка матча)
var held: Dictionary = {}       # хост: подключились посреди матча, но ещё не приняты — рассылки им не шлём


func _init() -> void:
	base.connected_to_server.connect(func() -> void: connected_to_server.emit())
	base.connection_failed.connect(func() -> void: connection_failed.emit())
	base.server_disconnected.connect(func() -> void: server_disconnected.emit())
	base.peer_connected.connect(func(id: int) -> void: peer_connected.emit(slot(id)))
	base.peer_disconnected.connect(_on_base_peer_disconnected)


func _on_base_peer_disconnected(id: int) -> void:
	var s := slot(id)
	held.erase(id)
	peer_disconnected.emit(s)
	if real(s) == id:
		_slot_of.erase(id)
		alias.erase(s)


## Настоящий id → место в матче.
func slot(id: int) -> int:
	return int(_slot_of.get(id, id))


## Место в матче → настоящий id.
func real(s: int) -> int:
	return int(alias.get(s, s))


func set_aliases(table: Dictionary) -> void:
	alias = table.duplicate()
	_slot_of.clear()
	for s in alias:
		_slot_of[int(alias[s])] = int(s)


func reset() -> void:
	alias.clear()
	_slot_of.clear()
	held.clear()


func _poll() -> Error:
	return base.poll()


func _rpc(peer: int, object: Object, method: StringName, args: Array) -> Error:
	if peer == 0 and record.has(method):
		record[method] = [(object as Node).get_path(), args.duplicate(true)]
	if peer > 0:
		return base.rpc(real(peer), object, method, args)
	if peer < 0:
		return base.rpc(-real(-peer), object, method, args)
	if held.is_empty():
		return base.rpc(0, object, method, args)
	if held.size() == 1:
		return base.rpc(-int(held.keys()[0]), object, method, args)  # всем, кроме ещё не принятого
	for id in base.get_peers():
		if not held.has(id):
			base.rpc(id, object, method, args)
	var cfg = object.get_script().get_rpc_config() if object.get_script() else null
	if cfg is Dictionary and bool(cfg.get(method, {}).get("call_local", false)):
		base.rpc(base.get_unique_id(), object, method, args)
	return OK


func _object_configuration_add(object: Object, config: Variant) -> Error:
	return base.object_configuration_add(object, config)


func _object_configuration_remove(object: Object, config: Variant) -> Error:
	return base.object_configuration_remove(object, config)


func _set_multiplayer_peer(p: MultiplayerPeer) -> void:
	reset()
	base.multiplayer_peer = p


func _get_multiplayer_peer() -> MultiplayerPeer:
	return base.multiplayer_peer


func _get_unique_id() -> int:
	return slot(base.get_unique_id())


func _get_remote_sender_id() -> int:
	return slot(base.get_remote_sender_id())


func _get_peer_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	for id in base.get_peers():
		out.append(slot(id))
	return out
