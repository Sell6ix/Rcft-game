extends Node
## Возврат в матч после обрыва связи. Пока игрока нет, его танк ведёт бот хоста (main.takeover).
## Вернувшегося узнаём по тайной метке профиля (Profile.uid): она не меняется после перезапуска игры
## и известна только хосту. Хост отдаёт ему прежнее «место» (см. slot_multiplayer.gd) и снимок матча.
##
## Новому режиму со своим состоянием достаточно добавить поля в STATE (или узел в snapshot/apply_state).

const REGISTER_WAIT := 6.0     # сколько ждём профиль подключившегося посреди матча, с
const STALE_WAIT := 20.0       # сколько ждём, пока хост заметит обрыв старого соединения, с
const KEEP_HOURS := 3.0        # сколько часов в меню предлагаем вернуться
const PROTECT := 3.0           # защита вернувшегося в «Арене» и других режимах на большой карте, с
## Вызовы хоста, с которых начинается матч/раунд: у вернувшегося повторяем последние, по порядку.
## RULES — правила матча: их нужно знать до постройки танков.
const RULES: Array[StringName] = [&"rpc_set_mutator", &"rpc_match_rules"]
const START_DUEL: Array[StringName] = [&"rpc_duel_init", &"rpc_start_round"]
const START_ARENA: Array[StringName] = [&"rpc_arena_start", &"rpc_trek_fight"]   # второй бывает только в «Походе»
const TANK_FIELDS := ["hp", "shield_left", "ammo", "reload_left", "cooldown_left", "turret_angle", "dead", "protect_left",
	"overdrive_left", "ability_cd", "block_left", "slow_left", "slow_amt", "nitro_left", "spin_left", "adren_left",
	"burn_left", "poison_left", "poison_pending", "reflect_left", "phoenix_used", "phoenix_left", "stamina", "wagons_lost"]
## Что копируем из узлов игры как есть.
const STATE := {
	"main": ["round_num", "names", "profiles", "players", "teams", "wins", "fights", "stats", "cards_taken", "takeover"],
	"recap": ["kills", "deaths", "dmg", "obj"],  # таблица на Tab
	"arena": ["xp", "level", "score", "kills", "lives", "perm", "bonus_w", "round_wins", "wave", "bosses", "intermission",
		"time_left", "cur_len", "endless", "played", "zone_active", "zone_center", "zone_r0", "zone_r1", "zone_dur", "zone_t", "meteors", "neutral_count"],
	"boss": ["info", "marks", "beams", "link"],
	"siege": ["team_wins", "round_kills", "coins", "upgrades", "flags", "building", "ready_ids"],
	"poly": ["total", "stat_lv", "classes"],
	"trek": ["crew", "stage", "src", "act", "acts", "row", "col", "rows", "path", "parts", "spares", "hp", "votes", "left", "shop", "spent_phoenix", "fight_no",
		"won_fights", "deaths", "fight", "fight_t", "bosses_seen", "rescue", "event", "events_seen", "omens", "curse", "news", "danger", "point_k"],
	"race": ["next_cp", "lap", "held", "boxes_on", "drones", "mines"],
	"football": ["clock", "respawn_at", "bpos", "bvel", "last_touch"],
	"hill": ["clock", "respawn_at", "score", "holder"],
	"cannon": ["clock", "wind", "turn_no", "active", "ready_ids", "left", "aim", "ammo", "start_x", "script_now", "play_t", "ev_i", "stage", "bombs", "domes", "stuck", "h"],
	"zone": ["clock"],
	"live": ["clock"],  # живая карта: стены и порталы целиком зависят от этих часов
}

var game: Node
var tokens: Dictionary = {}    # хост: место -> метка профиля
var waiting: Array = []        # хост: вернулись на экране итогов и ждут продолжения или нового матча
var _held: Dictionary = {}     # хост: id -> {t: сколько ждём, info: профиль или null}
var _returns := 0              # хост: сколько было возвратов


func _ready() -> void:
	for m in RULES + START_DUEL + START_ARENA:
		Net.api.record[m] = []


# ---------- Клиент: куда возвращаться ----------

## Начался матч по сети — запоминаем, куда вернуться (переживает перезапуск игры).
func remember() -> void:
	if multiplayer.is_server() or not Net.is_online():
		return
	Profile.last_match = {"kind": Net.mode, "addr": Net.join_addr, "far": Net._strangers.has(Net.join_addr), "lobby": Net.lobby_id, "t": Time.get_unix_time_from_system()}
	Profile.save()


func forget() -> void:
	if Profile.last_match.is_empty():
		return
	Profile.last_match = {}
	Profile.save()


func available() -> bool:
	var m: Dictionary = Profile.last_match
	return not m.is_empty() and absf(Time.get_unix_time_from_system() - float(m.get("t", 0.0))) < KEEP_HOURS * 3600.0


func return_to_match() -> void:
	if not available():
		return
	var m: Dictionary = Profile.last_match
	if bool(m.get("far", false)):
		Net._strangers[str(m["addr"])] = true   # комната из общего списка: напрямую не соединяемся
	game.ip_edit.text = str(m["lobby"]) if m["kind"] == "steam" else str(m["addr"])
	game._on_join_ip()


# ---------- Хост: приём ----------

## Кто-то подключился посреди матча: пока не знаем, свой ли это.
func hold(id: int) -> void:
	_held[id] = {"t": 0.0, "info": null}
	Net.api.held[id] = true


func _release(id: int) -> void:
	_held.erase(id)
	Net.api.held.erase(id)


func on_peer_gone(id: int) -> void:
	_release(id)


## Пришёл профиль. true — решение о приёме принимаем здесь.
func on_register(id: int, info: Dictionary) -> bool:
	var uid := str(info.get("uid", ""))
	if not _held.has(id):
		if game.quick_queue.has(id) and _slot_for(uid) != 0:
			game.quick_queue.erase(id)  # быстрый онлайн: свой игрок — без очереди на место бота
			hold(id)
		else:
			tokens[id] = uid
			return false
	_held[id]["info"] = info
	_held[id]["t"] = 0.0
	_decide(id)
	return true


## Место с этой меткой: сначала брошенное, иначе ещё «подключённое» (обрыв пока не замечен), 0 — нет.
func _slot_for(uid: String) -> int:
	if uid == "":
		return 0
	var busy := 0
	for s in game.players:
		if int(s) > 1 and str(tokens.get(s, "")) == uid:
			if game.takeover.has(s):
				return s
			busy = s
	return busy


func _process(delta: float) -> void:
	for id in _held.keys():
		_held[id]["t"] += delta / Engine.time_scale
		if _held[id]["info"] != null:
			_decide(id)
		elif _held[id]["t"] > REGISTER_WAIT:
			_refuse(id, "Матч уже идёт — подождите конца матча.")


func _decide(id: int) -> void:
	var info: Dictionary = _held[id]["info"]
	if game.phase == game.Phase.WAITING:
		_release(id)  # пока решали, хост вернулся в лобби — обычный вход
		game._on_peer_connected(id)
		if game.names.has(id):
			tokens[id] = str(info.get("uid", ""))
			game._lobby_accept(id, info)
		return
	var s := _slot_for(str(info.get("uid", "")))
	if s == 0:
		_refuse(id, "Матч уже идёт — подождите конца матча.")
	elif game.takeover.has(s):
		_host_return(id, s)
	elif _held[id]["t"] > STALE_WAIT:
		_refuse(id, "Вы уже играете в этом матче (в другом окне?).", false)
	elif not _held[id].has("told"):
		_held[id]["told"] = true
		rpc_checking.rpc_id(id)


func _refuse(id: int, reason: String, final: bool = true) -> void:
	_release(id)
	if final:
		rpc_forget.rpc_id(id)
	game._kick(id, reason)


@rpc("authority", "reliable")
func rpc_checking() -> void:
	game.lobby_status.text = "Возвращаем вас в матч…"


@rpc("authority", "reliable")
func rpc_forget() -> void:
	forget()


func _host_return(id: int, s: int) -> void:
	_release(id)
	var table: Dictionary = Net.api.alias.duplicate()
	table[s] = id
	Net.set_aliases(table)
	Net.tune_timeout(s)
	_returns += 1
	if game.mode == "arena" and game.tanks.has(s):
		game.tanks[s].protect_left = maxf(game.tanks[s].protect_left, PROTECT)
	var nm := str(game.profiles.get(s, {}).get("name", str(game.names.get(s, "Игрок")).trim_suffix(" (бот)")))
	rpc_returned.rpc(s, nm)
	game.diag.log_event(tr("Вернулся в матч: %s (id %d)") % [nm, s])
	if game.tour.on:
		game.tour.broadcast()  # таблица турнира — вернувшемуся, а остальным его имя без «(бот)»
	send_state(s)


## Пауза между раундами или итоги матча: снимать нечего, ждём следующего старта.
func between() -> bool:
	return game.phase == game.Phase.MATCH_OVER or (game.mode == "arena" and not game.arena.active)


## Хост: показать игроку, что сейчас происходит в матче.
func send_state(s: int) -> void:
	var arena: Node = game.arena
	if between():
		# пауза между раундами или итоги: войдёт со следующим стартом
		rpc_wait.rpc_id(s, game.names, game.profiles, game.mode, _calls(RULES), [arena.rounds_mode, arena.bonus_w])
		if not waiting.has(s):
			waiting.append(s)
		if arena.perm_offers.has(s):
			arena.rpc_perm_offer.rpc_id(s, arena.perm_offers[s])
	else:
		rpc_resume.rpc_id(s, snapshot(s))


## Хост вернулся после паузы (host_wait.gd): у гостей матч успел уйти вперёд, возвращаем всех к одному моменту.
func host_sync_all() -> void:
	if between():
		return
	_returns += 1
	for s in multiplayer.get_peers():
		if game.players.has(s) and not game.takeover.has(s) and not waiting.has(s) and not _held.has(s):
			var d := snapshot(s)
			d["sync"] = true
			rpc_resume.rpc_id(s, d)


## Хост: матч продолжается без нового старта — ждавшим отдаём снимок.
func host_resume_waiting() -> void:
	for s in waiting:
		if multiplayer.get_peers().has(s) and not game.takeover.has(s):
			rpc_resume.rpc_id(s, snapshot(s))
	waiting.clear()


## Все: танком снова управляет игрок.
@rpc("authority", "call_local", "reliable")
func rpc_returned(s: int, nm: String) -> void:
	game.takeover.erase(s)
	game.names[s] = nm
	var t: Node2D = game.tanks.get(s)
	if t != null and is_instance_valid(t):
		t.release_to_owner()
		t.display_name = nm
	if s != multiplayer.get_unique_id():
		game.flash_text(tr("%s снова в матче") % nm, 1.6)
	_refresh()
	if game.autotest:
		print("[rejoin] вернулся %d, takeover=%s" % [s, game.takeover.keys()])


func _refresh() -> void:
	if game.tanks.is_empty():
		return
	if game.mode == "arena":
		game.refresh_arena_hud()
	else:
		game._update_duel_hud()


## Вернулись между раундами: ждём следующего старта на экране лобби.
@rpc("authority", "reliable")
func rpc_wait(p_names: Dictionary, p_profiles: Dictionary, p_mode: String, rules: Array, carry: Array) -> void:
	for st in rules:
		get_node(st[0]).callv(st[1], st[2])
	game.quick_waiting = false
	game.arena.rounds_mode = carry[0]
	game.arena.bonus_w = carry[1]  # вагончики за врагов переходят из раунда в раунд
	game.names = p_names
	game.profiles = p_profiles
	game._show_lobby(false)
	game.mode = p_mode
	game.lobby_status.text = "Вы вернулись. Ждём следующего раунда."
	if game.autotest:
		print("[rejoin] жду следующего раунда")


# ---------- Снимок матча ----------

func _nodes() -> Dictionary:
	return {"main": game, "recap": game.recap, "arena": game.arena, "boss": game.arena.boss, "siege": game.arena.siege, "poly": game.arena.poly, "trek": game.arena.trek, "race": game.race, "live": game.live, "zone": game.zone,
		"football": game.football, "hill": game.hill, "cannon": game.cannon}


## Хост: всё, что нужно вернувшемуся, чтобы продолжить с этого места.
func snapshot(s: int) -> Dictionary:
	var arena: Node = game.arena
	var is_arena: bool = game.mode == "arena"
	var starts := _calls(RULES + (START_ARENA if is_arena else START_DUEL))
	if is_arena and arena.submode == "siege":
		for x in starts[-1][2]:
			if x is Dictionary and x.has("siege"):
				x["siege"] = arena.siege.pack()  # постройки и монеты — какие есть сейчас
	var used := ["main", "recap"]
	if is_arena:
		used.append("arena")
		used.append("boss")
		if arena.submode in ["siege", "poly", "trek"]:
			used.append(arena.submode)
	elif game.race.on:
		used.append("race")
	for k in ["live", "zone", "football", "hill", "cannon"]:
		if _nodes()[k].on:
			used.append(k)
	var nodes := _nodes()
	var state := {}
	for k in used:
		state[k] = {}
		for f in STATE[k]:
			state[k][f] = nodes[k].get(f)
	var tanks: Array = []
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.is_queued_for_deletion():
			continue
		var fields := {}
		for f in TANK_FIELDS:
			fields[f] = t.get(f)
		tanks.append([id, t.position, t.rotation, t.size_k, t.wagons, fields])
	var props := {}
	for pid in game.props:
		var p: Node2D = game.props[pid]
		if is_instance_valid(p):
			props[pid] = [p.hp, p.kind, p.position, p.rotation, p.shape_col]
	return {"arena": is_arena, "starts": starts, "state": state, "tanks": tanks, "props": props,
		"ground": _pack_ground(), "phase": game.phase, "countdown": game.countdown, "n": _returns,
		"center": game.center_label.text if game.phase == game.Phase.ROUND_END else "",
		"picks": game.pending_picks if game.phase == game.Phase.PICK else {},
		"offers": arena.pending.get(s, []) if is_arena else [],
		"orbs": arena.orbs_node.orbs if is_arena else {}, "crates": arena.orbs_node.crates if is_arena else {}}


## Хост: последние разосланные вызовы [путь узла, имя, аргументы].
func _calls(methods: Array) -> Array:
	var out: Array = []
	for m in methods:
		var r: Array = Net.api.record.get(m, [])
		if not r.is_empty():
			out.append([r[0], m, r[1].duplicate(true)])
	return out


func _pack_ground() -> Array:
	var out: Array = []
	for k in game.mines:
		if is_instance_valid(game.mines[k]):
			var m: Node2D = game.mines[k]
			out.append(["mine", k, m.owner_id, m.position, m.age])
	for k in game.bombs:
		if is_instance_valid(game.bombs[k]):
			var b: Node2D = game.bombs[k]
			out.append(["bomb", k, b.owner_id, b.position, b.age, b.stuck_to, b.offset])
	for k in game.clouds:
		if is_instance_valid(game.clouds[k]):
			var c: Node2D = game.clouds[k]
			out.append(["cloud", k, c.owner_id, c.position, c.age, c.fire])
	return out


@rpc("authority", "reliable")
func rpc_resume(d: Dictionary) -> void:
	game.quick_waiting = false
	var arena: Node = game.arena
	# мир строим теми же вызовами, что и в начале раунда, затем приводим к текущему состоянию
	for st in d["starts"]:
		get_node(st[0]).callv(st[1], st[2])
	var nodes := _nodes()
	for k in d["state"]:
		for f in d["state"][k]:
			nodes[k].set(f, d["state"][k][f])
	_apply_props(d["props"])
	_apply_tanks(d["tanks"])
	if d["arena"]:
		arena.orbs_node.orbs = d["orbs"]
		arena.orbs_node.crates = d["crates"]
	game.phase = d["phase"]
	game.countdown = d["countdown"]
	_apply_ground(d["ground"])
	# номера снарядов и мин не должны совпасть с выпущенными до обрыва
	game.shot_counter = 1000000 * int(d["n"])
	game._mine_counter = 1000000 * int(d["n"])
	game.center_label.text = d["center"]
	var me := multiplayer.get_unique_id()
	if game.tanks.has(me):
		game.camera.position = game.tanks[me].position if d["arena"] or game.race.on else game.camera.position
	if d["arena"]:
		arena.rpc_set_offers(d["offers"])
	_refresh()
	if d["arena"] and arena.submode == "trek":
		arena.trek.on_resume()
	elif game.phase == game.Phase.PICK:
		game.rpc_show_pick(d["picks"])
	elif game.phase == game.Phase.FIGHT and not d.has("sync"):
		game.flash_text("Вы вернулись в матч", 1.6)
	if game.autotest:
		print("[rejoin] снимок принят: я %d, карточки %s" % [me, game.cards_taken.get(me, [])])


func _apply_props(src: Dictionary) -> void:
	for pid in game.props.keys():
		if not src.has(pid):
			var old: Node = game.props[pid]
			game.props.erase(pid)
			old.queue_free()
	for pid in src:
		var e: Array = src[pid]
		if not game.props.has(pid):
			if game.arena.poly.SHAPES.has(e[1]):
				game.add_shape(pid, e[1], e[2])
			elif e[1] == "wall":
				var w: StaticBody2D = game.PropScript.new()
				w.setup_wall(game, pid, e[2], e[3], e[4])
				game.prop_layer.add_child(w)
				game.props[pid] = w
		if game.props.has(pid):
			game.props[pid].hp = e[0]
			game.props[pid].queue_redraw()


func _apply_tanks(src: Array) -> void:
	for id in game.tanks:
		game.tank_layer.remove_child(game.tanks[id])
		game.tanks[id].queue_free()
	game.tanks.clear()
	for e in src:
		var id: int = e[0]
		game.spawn_tank(id, e[1], e[2])
		var t: Node2D = game.tanks[id]
		for f in e[5]:
			t.set(f, e[5][f])
		t._target_turret = t.turret_angle
		t.set_growth(e[3], e[4])


func _apply_ground(src: Array) -> void:
	for e in src:
		var key: String = e[1]
		var col: Color = game.tanks[e[2]].color if game.tanks.has(e[2]) else Color.WHITE
		match e[0]:
			"mine":
				var m: Node2D = game.MineScript.new()
				m.game = game
				m.name = key
				m.owner_id = e[2]
				m.color = col
				m.position = e[3]
				m.age = e[4]
				game.cloud_layer.add_child(m)
				game.mines[key] = m
			"bomb":
				game.rpc_bomb(key, e[2], e[3], e[5], e[6])
				if game.bombs.has(key):
					game.bombs[key].age = e[4]
			"cloud":
				game.rpc_cloud(key, e[2], e[3], "", e[5])
				if game.clouds.has(key):
					game.clouds[key].age = e[4]


## Отладка (--rejoin-check): сводка матча для сравнения хоста и вернувшегося игрока.
func summary() -> Dictionary:
	var a: Node = game.arena
	var hp := {}
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		hp[id] = [int(t.hp), t.dead, t.wagons, snappedf(t.size_k, 0.01), t.use_ai, t.display_name, t.color.to_html(false)]
	var out := {"mode": game.mode, "round": game.round_num, "phase": game.phase, "wins": game.wins, "teams": game.teams,
		"cards": game.cards_taken, "players": game.players, "tanks": hp, "props": game.props.size(), "stats": game.stats.hash(),
		"kd": [game.recap.kills, game.recap.deaths, game.recap.obj],
		"panels": [game.poly_panel.visible, game.siege_panel.visible]}
	if game.mode == "duel" and game.zone.on:
		out["zone"] = int(game.zone.clock)
		out["zone_c"] = game.zone.center
	if game.mode == "arena":
		out.merge({"lvl": a.level, "score": a.score, "kills": a.kills, "wave": a.wave, "lives": a.lives, "perm": a.perm,
			"orbs": a.orbs_node.orbs.size() if is_instance_valid(a.orbs_node) else 0, "round_no": a.round_no, "coins": a.siege.coins, "structs": a.siege.structs.size(),
			"poly": [a.poly.stat_lv, a.poly.classes]})
		if a.submode == "trek":
			var tk: Node = a.trek
			out["trek"] = [tk.stage, tk.act, tk.row, tk.col, tk.crew, tk.parts, tk.spares, tk.hp, tk.votes, tk.rows.hash(), tk.path, tk.fight, tk.shop, tk.view.visible, a.my_offers.is_empty()]
		var bi := {}
		for id in a.boss.info:
			bi[id] = [a.boss.info[id]["kind"], a.boss.info[id]["act"], a.boss.info[id]["phase"]]
		out.merge({"boss": bi, "marks": a.boss.marks.size(), "beams": a.boss.beams.size(), "link": not a.boss.link.is_empty(), "song": Sfx.wanted_music})
	elif game.football.on:
		out.merge({"clock": int(game.football.clock), "ball": game.football.bpos.round(), "wait": game.football.respawn_at.keys()})
	elif game.hill.on:
		var pts := {}
		for k in game.hill.score:
			pts[k] = int(game.hill.score[k])
		out.merge({"clock": int(game.hill.clock), "pts": pts, "holder": game.hill.holder, "wait": game.hill.respawn_at.keys()})
	elif game.cannon.on:
		out.merge({"turn": game.cannon.turn_no, "stage": game.cannon.stage, "wind": game.cannon.wind, "ground": hash(game.cannon.h), "ammo": game.cannon.ammo})
	elif game.live.on:
		out["live"] = snappedf(game.live.clock, 0.1)
	elif game.race.on:
		out.merge({"lap": game.race.lap, "cp": game.race.next_cp, "held": game.race.held, "track": game.race.track})
	return out
