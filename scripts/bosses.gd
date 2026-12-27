extends Node
## Боссы «Обороны» и «Похода»: фазы, приёмы с предупреждениями, помощники.
## Решает всё хост. Остальным приходят состояния (rpc_act), предупреждения на земле (rpc_marks) и лучи (rpc_beam),
## дальше каждая копия игры рисует их сама.
##
## Запуск: host_spawn(kind, tier, humans). Конец боя — сигнал defeated(kind) у хоста.
## Новый босс: строка в KINDS, числа в _stats, ветка в _think (что делать) и, если он ездит не как обычный бот, имя в OWN_DRIVE.
## Картинки: hull_boss_<kind>, turret_boss_<kind> в каждом стиле, перевод названия и подсказки в lang/en.json.

signal defeated(kind: String)

const CanvasScript := preload("res://scripts/boss_canvas.gd")

## phases — при какой доле здоровья начинается следующая фаза.
const KINDS := {
	"brute": {"name": "Громила", "hint": "Держитесь дальше: он бьёт по земле вокруг себя", "color": "d9574a", "phases": [0.6, 0.3], "size": 2.0, "wagons": 6},
	"hive": {"name": "Матка", "hint": "Сбивайте трутней и не стойте на яйцах", "color": "e0a92e", "phases": [0.6, 0.3], "size": 2.0, "wagons": 6},
	"fortress": {"name": "Крепость", "hint": "Проходите в разрывы между залпами", "color": "8d93a8", "phases": [0.6, 0.3], "size": 2.4, "wagons": 6},
	"dozer": {"name": "Бульдозер", "hint": "Лоб не пробить: заманите его в стену и бейте сзади", "color": "f0a020", "phases": [0.66, 0.33], "size": 2.1, "wagons": 0},
	"drill": {"name": "Бур", "hint": "Уезжайте из круга, а когда он вылезет — стреляйте", "color": "b07a48", "phases": [0.66, 0.33], "size": 2.0, "wagons": 0},
	"tesla": {"name": "Тесла", "hint": "Сначала сломайте столбы: они держат её щит", "color": "4ab8ff", "phases": [0.66, 0.33], "size": 2.0, "wagons": 0},
	"twins": {"name": "Близнецы", "hint": "Уничтожьте обоих почти сразу, иначе один оживит другого", "color": "d05ad8", "phases": [0.66, 0.33], "size": 1.7, "wagons": 0},
	"mirage": {"name": "Мираж", "hint": "Настоящий оставляет следы и отбрасывает тень", "color": "55c8a8", "phases": [0.66, 0.33], "size": 1.8, "wagons": 0},
}
const FIRST := ["brute", "dozer", "hive"]           # с кого начинается «Оборона»
const PAIR := ["brute", "hive", "fortress"]         # кто может прийти вторым: у остальных бой и так на весь экран
const OWN_DRIVE := ["dozer", "drill", "tesla", "twin_a", "twin_b", "mirage"]
const TWIN_NAMES := {"twin_a": "Красный близнец", "twin_b": "Лиловый близнец"}
const TWIN_COLORS := {"twin_a": Color("e0453f"), "twin_b": Color("8a4dff")}

const ROAR := 1.5                # смена фазы: столько секунд босс неуязвим и ничего не делает
const EXPOSED := 1.35            # множитель урона, пока босс оглушён
# Очень сильная сборка не должна сносить босса за пару секунд. Урон до HEAT_CAP здоровья разом и HEAT_RATE в секунду
# проходит целиком, сверх этого — восьмая часть.
const HEAT_CAP := 0.09
const HEAT_RATE := 0.04
const HEAT_K := 0.12
const SLOW_MAX := 0.25           # лёд и контузия замедляют босса не больше чем на четверть
const PUSH_MAX := 110.0          # и почти не сдвигают
const FRONT := 1.1               # «Бульдозер»: полуугол отвала, рад
const CHARGE_SPEED := 700.0
const MAX_UPS := 2              # …и сколько раз упавший может подняться
const DOWN_TIME := 8.0           # «Близнецы»: сколько есть времени добить второго
const BEAM_LEN := 640.0
const BEAM_HALF := 8.0

var lab_dodge := false   # только --boss-lab: боты уворачиваются от снарядов
var arena: Node
var game: Node

# У всех копий игры (и в снимке для вернувшегося)
var info: Dictionary = {}        # id -> {kind, act, t, T, phase, own (чей помощник), fake, mate, dir, group}
var marks: Array = []            # предупреждения на земле: {k: circle|lane, p, q, r, t, T, own, dmg, fx}
var beams: Dictionary = {}       # id -> {a, w, n, warm, t, T}
var link: Dictionary = {}        # молния между близнецами: {a, b, on, t}

# Только у хоста
var _b: Dictionary = {}          # id -> память босса
var _groups: Dictionary = {}     # номер -> {kind, ids, humans, tier}
var _group_n := 0
var _k := {}                     # id -> {dmg, tier, humans}
var _bag: Array = []
var _salt := 0
var _deny_at := {}
var _ground: Node2D
var _over: Node2D
var damage_log := {}             # проверки: сколько урона дошло до босса


func reset() -> void:
	for d in [info, beams, link, _b, _groups, _k, _deny_at, damage_log]:
		d.clear()
	marks.clear()
	_bag.clear()


func rng() -> RandomNumberGenerator:
	return arena.rng


# ---------- Вопросы от остальной игры ----------

func owns(id: int) -> bool:
	return info.has(id)


func act(id: int) -> String:
	return str(info[id]["act"]) if info.has(id) else ""


## Под землёй: не видно, не попасть, никто в него не целится.
func hidden(id: int) -> bool:
	return info.has(id) and info[id]["act"] in ["under", "emerge", "gone"]


func untouchable(id: int) -> bool:
	if not info.has(id):
		return false
	return info[id]["act"] in ["under", "emerge", "gone", "roar", "down", "dive"] or shielded(id)


## «Тесла» неуязвима, пока цел хоть один её столб.
func shielded(id: int) -> bool:
	return info.has(id) and info[id]["kind"] == "tesla" and not _minions(id, "pylon").is_empty()


func _minions(own: int, kind: String) -> Array:
	var out: Array = []
	for id in info:
		if int(info[id].get("own", 0)) == own and info[id]["kind"] == kind and game.tanks.has(id) and not game.tanks[id].dead:
			out.append(id)
	return out


## Закрывает ли отвал «Бульдозера» от удара из этой точки.
func blocks(id: int, from: Vector2) -> bool:
	if not info.has(id) or info[id]["kind"] != "dozer" or int(info[id]["phase"]) >= 2 or not game.tanks.has(id):
		return false
	var t: Node2D = game.tanks[id]
	return absf(wrapf((from - t.position).angle() - t.rotation, -PI, PI)) < FRONT


## Часть картинки: босс показывает своё состояние самим видом.
func part(id: int, what: String) -> String:
	if not info.has(id):
		return ""
	var k: String = info[id]["kind"]
	if k == "dozer" and int(info[id]["phase"]) >= 2 and what == "hull":
		return "hull_boss_dozer2"   # отвал отвалился
	return "%s_boss_%s" % [what, k]


## Полоска над двойником показывает здоровье настоящего, иначе его видно сразу.
func hp_share(id: int, own: float) -> float:
	if info.has(id) and info[id].get("fake", false):
		var r: int = int(info[id]["own"])
		if game.tanks.has(r):
			return game.tanks[r].hp / float(game.tanks[r].st["max_hp"])
	return own


func is_fake(id: int) -> bool:
	return info.has(id) and info[id].get("fake", false)


func color_of(id: int) -> Variant:
	if not info.has(id) or Profile.colorblind:   # для дальтоников у врагов свой цвет, близнецов отличают полосы I и II
		return null
	if TWIN_COLORS.has(info[id]["kind"]):
		return TWIN_COLORS[info[id]["kind"]]
	if info[id]["kind"] == "pylon":
		return Color("4ab8ff")
	return null


## Опасные места для ботов-союзников: [имя, центр, радиус].
func danger() -> Array:
	var out: Array = []
	for i in marks.size():
		var m: Dictionary = marks[i]
		if m["k"] == "circle":
			out.append(["bm%d_%d" % [int(m["p"].x), int(m["p"].y)], m["p"], float(m["r"])])
		else:
			var n := int(ceil(m["p"].distance_to(m["q"]) / (float(m["r"]) * 1.5 + 20.0)))
			for j in n + 1:
				var p: Vector2 = m["p"].lerp(m["q"], float(j) / maxi(1, n))
				out.append(["bl%d_%d" % [int(p.x), int(p.y)], p, float(m["r"]) + 10.0])
	return out


## Куда ехать боту-союзнику, чтобы его выстрелы проходили.
func ai_spot(e: Node2D, from: Vector2) -> Variant:
	if blocks(e.peer_id, from):
		var side := signf(wrapf((from - e.position).angle() - e.rotation, -PI, PI))
		var a: float = e.rotation + (1.9 if side >= 0.0 else -1.9)
		return e.position + Vector2.RIGHT.rotated(a) * 210.0
	return null


# ---------- Запуск ----------

## Какой босс следующий в «Обороне»: по кругу без повторов, начинаем с одного из простых.
func next_kind() -> String:
	if _bag.is_empty():
		var rest: Array = KINDS.keys()
		var first := ""
		if _group_n == 0:
			first = FIRST[rng().randi_range(0, FIRST.size() - 1)]
			rest.erase(first)
		while not rest.is_empty():
			_bag.append(rest.pop_at(rng().randi_range(0, rest.size() - 1)))
		if first != "":
			_bag.push_front(first)
	return _bag.pop_front()


## Хост: поставить босса на поле. tier 1 — пятая волна «Обороны», 2 — десятая и так далее.
## mods: hp и dmg — множители. Возвращает танки босса.
func host_spawn(kind: String, tier: int, humans: int, pos: Vector2 = Vector2.INF, mods: Dictionary = {}) -> Array:
	if not KINDS.has(kind):
		push_error("Нет такого босса: %s" % kind)
		return []
	_group_n += 1
	humans = clampi(humans, 1, 4)
	tier = maxi(1, tier)
	if pos == Vector2.INF:
		pos = arena.find_spawn(0)
	var ids: Array = []
	var list: Array = []
	var bodies: Array = ["twin_a", "twin_b"] if kind == "twins" else [kind]
	for i in bodies.size():
		var id := _new_id()
		ids.append(id)
		var s := _stats(bodies[i], tier, humans)
		s["max_hp"] *= float(mods.get("hp", 1.0))
		s["damage"] *= float(mods.get("dmg", 1.0))
		var p: Vector2 = pos if i == 0 else arena._near_free_point(pos + Vector2(170, 0))
		_make_room(p, 70.0)
		_k[id] = {"dmg": _dmg_k(tier, humans, kind) * float(mods.get("dmg", 1.0)), "tier": tier, "humans": humans}
		list.append([id, p, s, TWIN_NAMES.get(bodies[i], KINDS[kind]["name"]), {"kind": bodies[i], "act": "intro", "t": 1.6, "T": 1.6, "phase": 0, "group": _group_n}])
	if kind == "twins":
		list[0][4]["mate"] = ids[1]
		list[1][4]["mate"] = ids[0]
	_groups[_group_n] = {"kind": kind, "ids": ids, "humans": humans, "tier": tier}
	rpc_boss_spawn.rpc(list)
	return ids


func _new_id() -> int:
	arena._enemy_counter += 1
	return game.BOT_ID + 100 + arena._enemy_counter


## Урон приёмов: растёт с силой босса; одному игроку помочь некому, ему слабее.
## Насколько слабее бьёт босс, если игрок один: отвлечь врага некому, поднять тоже.
const SOLO := {"brute": 0.55, "hive": 0.5, "fortress": 0.55, "twins": 0.6, "mirage": 0.65, "drill": 0.7}


func _solo(kind: String, humans: int) -> float:
	return float(SOLO.get(kind, 0.8)) if humans == 1 else 1.0


func _dmg_k(tier: int, humans: int, kind: String) -> float:
	return (1.0 + 0.1 * mini(tier - 1, 8)) * _solo(kind, humans)


func _stats(kind: String, tier: int, humans: int) -> Dictionary:
	var s := Cards.base_stats()
	var hp := (450.0 + 120.0 * (tier - 1)) * (0.6 + 0.4 * humans)
	var dk := _solo("twins" if kind.begins_with("twin_") else kind, humans)
	s["max_hp"] = hp
	s["spread"] = 0.22
	s["bounces"] = 0
	s["no_self"] = 1
	s["ability"] = "none"
	match kind:
		"brute":
			s.merge({"shots": 3, "bullet_size": 9.0, "damage": 15.0, "cooldown": 1.1, "ammo": 4, "bounces": 1, "speed": 115.0, "turn_speed": 2.0}, true)
		"hive":
			s.merge({"max_hp": hp * 0.68, "shots": 1, "bullet_size": 9.0, "damage": 14.0, "cooldown": 1.2, "ammo": 4, "bounces": 1, "speed": 95.0, "turn_speed": 2.0}, true)
		"fortress":
			s.merge({"max_hp": hp * (0.95 if humans == 1 else 1.1), "shots": 2, "spread": 0.1, "bullet_size": 11.0, "damage": 13.0, "cooldown": 1.7, "ammo": 5, "bounces": 1, "speed": 60.0, "turn_speed": 1.2}, true)
		"dozer":
			s.merge({"max_hp": hp * 0.9, "shots": 1, "bullet_size": 7.0, "damage": 18.0, "ammo": 0, "speed": 95.0, "turn_speed": 0.75, "bullet_speed": 420.0}, true)
		"drill":
			s.merge({"max_hp": hp * 0.85, "shots": 3, "bullet_size": 6.0, "damage": 16.0, "ammo": 0, "speed": 90.0, "turn_speed": 2.2, "bullet_speed": 400.0}, true)
		"tesla":
			s.merge({"max_hp": hp * 0.7, "shots": 1, "bullet_size": 8.0, "damage": 18.0, "ammo": 0, "speed": 45.0, "turn_speed": 1.5, "bullet_speed": 320.0}, true)
		"twin_a":
			s.merge({"max_hp": hp * 0.42, "shots": 4, "spread": 0.2, "bullet_size": 6.0, "damage": 10.0, "ammo": 0, "speed": 125.0, "turn_speed": 2.4, "bullet_speed": 420.0, "bullet_life": 0.9}, true)
		"twin_b":
			s.merge({"max_hp": hp * 0.36, "shots": 1, "bullet_size": 6.0, "damage": 16.0, "ammo": 0, "speed": 105.0, "turn_speed": 2.4, "bullet_speed": 480.0}, true)
		"mirage":
			s.merge({"max_hp": hp * (0.7 if humans == 1 else 0.85), "shots": 2, "spread": 0.16, "bullet_size": 6.0, "damage": 14.0, "ammo": 0, "speed": 135.0, "turn_speed": 2.6, "bullet_speed": 430.0}, true)
	if kind in ["brute", "hive", "fortress"]:
		s["no_self"] = 0
		s["wagon_rate"] = 0.4   # вагончики бьют сами и без предупреждения, поэтому редко
	s["damage"] *= dk * (1.0 + 0.05 * mini(tier - 1, 8))
	return s


@rpc("authority", "call_local", "reliable")
func rpc_boss_spawn(list: Array) -> void:
	for e in list:
		_add(e)
	Sfx.play("level", null, -6.0)
	game.refresh_arena_hud()


## e: [id, место, характеристики, имя, состояние]
func _add(e: Array) -> void:
	var id: int = e[0]
	var d: Dictionary = e[4].duplicate()
	var helper: bool = d.has("own")
	game.players.append(id)
	game.stats[id] = e[2]
	game.cards_taken[id] = []
	game.teams[id] = 1
	game.names[id] = e[3]
	info[id] = d
	if not helper or d.get("fake", false):
		arena.bosses[id] = d["kind"]
	game.spawn_tank(id, e[1], float(d.get("rot", randf() * TAU)))
	var t: Node2D = game.tanks[id]
	t.protect_left = 0.0 if helper else 1.6
	var kk: String = "twins" if d["kind"].begins_with("twin_") else str(d["kind"])
	if KINDS.has(kk):
		t.set_growth(float(KINDS[kk]["size"]), int(KINDS[kk]["wagons"]))
	elif d["kind"] == "pylon":
		t.set_growth(1.15, 0)


# ---------- Состояния ----------

func _set_act(id: int, a: String, dur: float, extra: Dictionary = {}) -> void:
	rpc_act.rpc(id, a, dur, extra)


@rpc("authority", "call_local", "reliable")
func rpc_act(id: int, a: String, dur: float, extra: Dictionary) -> void:
	if not info.has(id) or not game.tanks.has(id):
		return
	var d: Dictionary = info[id]
	var was: String = d["act"]
	d["act"] = a
	d["t"] = dur
	d["T"] = maxf(0.01, dur)
	d.merge(extra, true)
	var t: Node2D = game.tanks[id]
	# под землёй танк ни с кем не сталкивается, а в разгоне его держат только стены
	t.collision_layer = 0 if hidden(id) else 2
	t.collision_mask = 0 if hidden(id) else (1 if a == "charge" else 1 | 2)
	if extra.has("at"):
		t.snap_to(extra["at"])
	match a:
		"roar":
			game.spawn_fx(t.position, 150.0, Color(1, 1, 1, 0.9), 0.5, false)
			game.spawn_fx(t.position, 100.0, t.color, 0.4, false)
			game.shake(9.0, t.position)
			Sfx.play("level", t.position, 0.0)
			if d["kind"] == "dozer" and int(d["phase"]) == 2:
				game.float_text(t.position, "отвал сломан!", Color(1, 0.85, 0.4))
				game.spawn_fx(t.position + Vector2.RIGHT.rotated(t.rotation) * 50.0, 50.0, Color("f0a020"), 0.4, true)
		"stun":
			game.float_text(t.position + Vector2(0, -30), "оглушён", Color(1, 0.9, 0.5))
			game.shake(6.0, t.position)
			Sfx.play("ram", t.position, 0.0)
		"charge":
			Sfx.play("boost", t.position, 2.0)
		"dive":
			Sfx.play("boom", t.position, -8.0)
		"down":
			game.float_text(t.position, "упал! Добейте второго", Color(1, 0.85, 0.4))
			game.spawn_fx(t.position, 60.0, t.color, 0.4, true)
			Sfx.play("death", t.position, -4.0)
		"gone":
			game.spawn_fx(t.position, 60.0, Color("d8fff0"), 0.35, true)
			Sfx.play("boost", t.position, -4.0)
	if was == "down" and a != "down":
		game.float_text(t.position, "снова в строю", Color(1, 0.6, 0.6))
	if was in ["gone", "emerge"] and a not in ["gone", "emerge", "under"]:
		game.spawn_fx(t.position, 60.0, Color("d8fff0") if d["kind"] == "mirage" else Color("9a6a3c"), 0.4, true)


## Предупреждения. Хост проверяет, кто остался внутри, в конце срока. У гостя круг заполняется раньше на время пинга:
## уехал до конца — значит, и для хоста успел.
@rpc("authority", "call_local", "reliable")
func rpc_marks(list: Array) -> void:
	var lag := 0.0 if multiplayer.is_server() else 2.0 * Net.latency_from(1)
	for m in list:
		var d: Dictionary = m.duplicate()
		d["t"] = maxf(0.2, float(d["T"]) - lag)
		d["T"] = d["t"]
		marks.append(d)


@rpc("authority", "call_local", "reliable")
func rpc_clear_marks(own: int) -> void:
	marks = marks.filter(func(m): return int(m["own"]) != own)
	beams.erase(own)


@rpc("authority", "call_local", "reliable")
func rpc_beam(id: int, a: float, w: float, n: int, warm: float, dur: float) -> void:
	var lat := 0.0 if multiplayer.is_server() else Net.latency_from(1)
	beams[id] = {"a": a, "w": w, "n": n, "warm": warm, "t": lat, "T": warm + dur}
	if game.tanks.has(id):
		Sfx.play("level", game.tanks[id].position, -8.0)


@rpc("authority", "call_local", "reliable")
func rpc_link(a: int, b: int, on: bool, dur: float) -> void:
	link = {"a": a, "b": b, "on": on, "t": dur, "T": dur} if dur > 0.0 else {}


## Кольцо снарядов: n штук, но в секторе шириной gap вокруг угла hole — проход.
@rpc("authority", "call_local", "reliable")
func rpc_ring(id: int, pos: Vector2, n: int, from: float, speed: float, dmg: float, hole: float, gap: float, salt: int) -> void:
	if not game.stats.has(id):
		return
	var col: Color = game.tanks[id].color.lightened(0.4) if game.tanks.has(id) else Color("ff8a7a")
	for i in n:
		var a := from + TAU * i / n
		if gap > 0.0 and absf(wrapf(a - hole, -PI, PI)) < gap * 0.5:
			continue
		var b: Node2D = game.BulletScript.new()
		b.name = "BR_%d_%d_%d" % [id, salt, i]
		b.game = game
		b.owner_id = id
		b.owner_immune = true
		b.dir = Vector2.RIGHT.rotated(a)
		b.position = pos + b.dir * 30.0
		b.speed = speed
		b.damage = dmg
		b.bounces_left = 0
		b.radius = 6.0
		b.max_life = 3.0
		b.color = col
		if not multiplayer.is_server():
			b.catch_up = Net.latency_from(1)
		game.bullet_layer.add_child(b)
	Sfx.play("shot", pos, 0.0)


func _ring(id: int, pos: Vector2, n: int, from: float, speed: float, dmg: float, hole := 0.0, gap := 0.0) -> void:
	_salt += 1
	rpc_ring.rpc(id, pos, n, from, speed, dmg * float(_k.get(id, {}).get("dmg", 1.0)), hole, gap, _salt)


## Предупреждающий круг / полоса. fx: boom — взрыв, rock — вылет бура, bolt — молния, egg — яйцо, shot — выстрел.
func _circle(own: int, p: Vector2, r: float, delay: float, dmg: float, fx: String) -> Dictionary:
	return {"k": "circle", "p": p, "q": p, "r": r, "T": delay, "own": own, "dmg": dmg * float(_k.get(own, {}).get("dmg", 1.0)), "fx": fx}


func _lane(own: int, p: Vector2, q: Vector2, half: float, delay: float, dmg: float, fx: String) -> Dictionary:
	return {"k": "lane", "p": p, "q": q, "r": half, "T": delay, "own": own, "dmg": dmg * float(_k.get(own, {}).get("dmg", 1.0)), "fx": fx}


# ---------- Каждый кадр ----------

## Тема босса играет, пока он жив. Смотрит на состояние, а не на событие: вернувшийся в бой её тоже услышит.
var _song := false


func _music() -> void:
	var on := false
	if game.mode == "arena" and arena.active:
		for id in arena.bosses:
			on = on or (info.has(id) and game.tanks.has(id) and not game.tanks[id].dead)
	if on == _song:
		return
	_song = on
	if on and ResourceLoader.exists(Sfx.MUSIC_DIR + "boss_loop.ogg"):
		Sfx.play_music("boss")
	elif Sfx.wanted_music == "boss":   # уже играет другая тема (вышли в меню) — не трогаем
		if game.has_method("play_mode_music"):
			game.call("play_mode_music")
		else:
			Sfx.play_music("battle")


func _physics_process(delta: float) -> void:
	if arena != null:
		_music()
	if arena == null or (info.is_empty() and marks.is_empty()):
		return
	if game.mode != "arena" or game.tanks.is_empty():
		reset()
		return
	_canvases()
	for id in info.keys():
		info[id]["t"] = float(info[id]["t"]) - delta
	if not link.is_empty():
		link["t"] = float(link["t"]) - delta
	for id in beams.keys():
		beams[id]["t"] += delta
		if beams[id]["t"] >= beams[id]["T"]:
			beams.erase(id)
	_tick_marks(delta)
	if multiplayer.is_server() and game.can_act() and arena.active:
		_host_tick(delta)


func _canvases() -> void:
	if is_instance_valid(_ground) and _ground.is_inside_tree():
		return
	_ground = CanvasScript.new()
	_ground.boss = self
	game.world.add_child(_ground)
	game.world.move_child(_ground, game.tank_layer.get_index())
	_over = CanvasScript.new()
	_over.boss = self
	_over.over = true
	game.world.add_child(_over)


func _tick_marks(delta: float) -> void:
	var done: Array = []
	for m in marks:
		m["t"] = float(m["t"]) - delta
		if m["t"] <= 0.0:
			done.append(m)
	if done.is_empty():
		return
	marks = marks.filter(func(m): return m["t"] > 0.0)
	for m in done:
		_mark_fx(m)
		if multiplayer.is_server() and game.can_act() and arena.active:
			_mark_hit(m)


func _mark_fx(m: Dictionary) -> void:
	var p: Vector2 = m["p"]
	match m["fx"]:
		"bolt":
			game.spawn_fx(p, float(m["r"]), Color("bfe8ff"), 0.3, false)
			game.spawn_fx(p, float(m["r"]) * 0.6, Color("7fd0ff"), 0.3, true)
			Sfx.play("boom", p, -8.0)
		"rock":
			game.spawn_fx(p, float(m["r"]), Color("9a6a3c"), 0.5, true)
			game.spawn_fx(p, float(m["r"]) * 1.2, Color.WHITE, 0.3, false)
			game.shake(10.0, p)
			Sfx.play("boom", p, 2.0)
		"dust":
			game.spawn_fx(p, float(m["r"]), Color("9a6a3c"), 0.35, true)
			Sfx.play("boom", p, -10.0)
		"egg":
			game.spawn_fx(p, float(m["r"]), Color("ffe27a"), 0.3, false)
		"shot":
			if is_instance_valid(_over):
				_over.flash(p, m["q"], float(m["r"]))
			Sfx.play("shot_sniper", p, 0.0)
		"none":
			pass
		_:
			game.spawn_fx(p, float(m["r"]), Color("ff7a2a"), 0.45, true)
			game.spawn_fx(p, float(m["r"]) * 1.2, Color.WHITE, 0.3, false)
			game.shake(8.0, p)
			Sfx.play("boom", p, 0.0)


func _mark_hit(m: Dictionary) -> void:
	var own: int = m["own"]
	if float(m["dmg"]) > 0.0:
		for id in _living():
			var t: Node2D = game.tanks[id]
			var c: Vector2 = Geometry2D.get_closest_point_to_segment(t.position, m["p"], m["q"]) if m["k"] == "lane" else m["p"]
			if t.position.distance_to(c) < float(m["r"]) + t.radius * 0.3:   # чуть зацепило край — не считается
				_hurt(id, float(m["dmg"]), own)
				if m["fx"] in ["boom", "rock"] and game.tanks.has(id):
					var away: Vector2 = (t.position - m["p"]).normalized()
					game.rpc_status.rpc(id, 0.0, 0.0, 0.0, away * 380.0)
	if m["fx"] in ["boom", "rock"]:
		_make_room(m["p"], float(m["r"]) * 0.8)
	if m["fx"] == "egg" and game.tanks.has(own) and not game.tanks[own].dead:
		_hatch(own, m["p"])


## Урон от приёма босса.
func _hurt(id: int, dmg: float, own: int) -> void:
	game.host_damage(id, dmg, own)


func _living() -> Array:
	var out: Array = []
	for id in game.tanks:
		if game.teams.get(id, -1) == 0 and not game.tanks[id].dead:
			out.append(id)
	return out


## Ломает стены и ящики вокруг точки, чтобы босс в них не застревал.
func _make_room(p: Vector2, r: float) -> void:
	for pid in game.props.keys():
		if game.props.has(pid) and is_instance_valid(game.props[pid]):
			var pr: Node2D = game.props[pid]
			var half: float = maxf(pr.bsize.x, pr.bsize.y) * 0.5 if pr.bsize != Vector2.ZERO else 16.0
			if pr.position.distance_to(p) < r + half:
				game.host_damage_prop(pid, 9999.0, 0)


# ---------- Урон по боссу (хост) ----------

## Сколько урона дойдёт. Меньше нуля — удар не прошёл совсем.
func filter(id: int, dmg: float) -> float:
	if not info.has(id) or dmg >= game.BURST_FORCED or info[id].has("own"):
		return dmg
	var t: Node2D = game.tanks[id]
	var mx := float(t.st["max_hp"])
	if info[id]["act"] == "stun":
		dmg *= EXPOSED
	var b: Dictionary = _mem(id)
	var now: float = game._fx_clock
	b["heat"] = maxf(0.0, float(b.get("heat", 0.0)) - (now - float(b.get("heat_at", now))) * HEAT_RATE * mx)
	b["heat_at"] = now
	var free := maxf(0.0, mx * HEAT_CAP - float(b["heat"]))
	var out := minf(dmg, free) + maxf(0.0, dmg - free) * HEAT_K
	b["heat"] = float(b["heat"]) + minf(dmg, free)
	# смена фазы: лишний урон сгорает, иначе сильный залп проскочил бы целую фазу
	var kd := _kind_data(id)
	var ph: int = info[id]["phase"]
	if not info[id].has("mate") and ph < kd["phases"].size():
		var edge := mx * float(kd["phases"][ph])
		if t.hp - out <= edge:
			out = maxf(0.0, t.hp - edge)
			_next_phase.call_deferred(id)
	b["hurt"] = float(b.get("hurt", 0.0)) + out
	damage_log[id] = float(damage_log.get(id, 0.0)) + out
	if info[id].has("mate"):
		_twins_phase.call_deferred(id)
	return out


func _kind_data(id: int) -> Dictionary:
	var k: String = info[id]["kind"]
	return KINDS.get("twins" if k.begins_with("twin_") else k, {"phases": []})


## Надпись «щит», но не на каждый снаряд.
func deny(id: int, text := "щит") -> void:
	var now: float = game._fx_clock
	if now - float(_deny_at.get(id, -10.0)) > 0.35 and game.tanks.has(id) and not hidden(id):
		_deny_at[id] = now
		game.rpc_float.rpc(game.tanks[id].position + Vector2(0, -30), text, Color(0.6, 0.85, 1.0))


func _next_phase(id: int) -> void:
	if not info.has(id) or not game.tanks.has(id) or game.tanks[id].dead or info[id]["act"] == "roar":
		return
	rpc_clear_marks.rpc(id)
	var b := _mem(id)
	b["step"] = 0
	b["cd"] = 0.6
	b["heat"] = 0.0
	_set_act(id, "roar", ROAR, {"phase": int(info[id]["phase"]) + 1})
	if info[id]["kind"] == "mirage":
		_drop_fakes(id)
	if game.autotest:
		print("[boss] %s phase %d" % [info[id]["kind"], int(info[id]["phase"])])


## Близнецы переходят в новую фазу вместе — по общему здоровью.
func _twins_phase(id: int) -> void:
	if not info.has(id):
		return
	var m: int = info[id].get("mate", 0)
	if not game.tanks.has(m) or not game.tanks.has(id):
		return
	var a: Node2D = game.tanks[id]
	var c: Node2D = game.tanks[m]
	var k: float = (maxf(0.0, a.hp) + maxf(0.0, c.hp)) / (float(a.st["max_hp"]) + float(c.st["max_hp"]))
	var ph: int = info[id]["phase"]
	if ph < 2 and k <= float(KINDS["twins"]["phases"][ph]):
		for x in [id, m]:
			if info.has(x) and info[x]["act"] != "down":
				rpc_clear_marks.rpc(x)
				_set_act(x, "roar", ROAR, {"phase": ph + 1})
			elif info.has(x):
				_set_act(x, "down", info[x]["t"], {"phase": ph + 1})


## Близнец не гибнет, пока второй на ходу: падает и ждёт. true — смерть отменена.
func save_from_death(id: int, dmg: float) -> bool:
	if dmg >= game.BURST_FORCED or not info.has(id) or not info[id].has("mate"):
		return false
	var m: int = info[id]["mate"]
	if not info.has(m) or not game.tanks.has(m) or game.tanks[m].dead or info[m]["act"] == "down":
		return false
	var b := _mem(id)
	if int(b.get("ups", 0)) >= MAX_UPS:
		return false   # поднимался уже дважды: бой не должен тянуться без конца
	b["ups"] = int(b.get("ups", 0)) + 1
	game.rpc_set_hp.rpc(id, 1.0, 0, true)
	rpc_clear_marks.rpc(id)
	game.clear_effects(id)
	_set_act(id, "down", DOWN_TIME * (1.75 if int(_k[id]["humans"]) == 1 else 1.0))   # одному дольше ехать ко второму
	return true


## Погиб танк команды врагов (зовёт arena после обычных наград).
func host_on_death(id: int, attacker: int) -> void:
	if not info.has(id):
		return
	var d: Dictionary = info[id]
	rpc_clear_marks.rpc(id)
	if d.get("fake", false) and info.has(int(d["own"])) and not game.tanks[int(d["own"])].dead and not d.get("quiet", false):
		_ring(int(d["own"]), game.tanks[id].position, 8, rng().randf() * TAU, 210.0, 11.0)   # лопнул не тот: ответный залп
		return
	if d.has("own"):
		return
	for x in info.keys():
		if int(info[x].get("own", 0)) == id:
			_remove_quiet(x)
	if d.has("mate"):
		var m: int = d["mate"]
		rpc_link.rpc(0, 0, false, 0.0)
		if info.has(m) and game.tanks.has(m) and not game.tanks[m].dead and info[m]["act"] == "down":
			game.host_damage.call_deferred(m, 99999.0, attacker)
	var g: Dictionary = _groups.get(d.get("group", 0), {})
	if not g.is_empty() and g["ids"].all(func(x): return not game.tanks.has(x) or game.tanks[x].dead):
		_groups.erase(d["group"])
		if game.autotest:
			print("[boss] %s defeated" % g["kind"])
		defeated.emit(g["kind"])


## Танк убран с поля (у всех).
func forget(id: int) -> void:
	info.erase(id)
	beams.erase(id)
	_b.erase(id)
	_k.erase(id)


func _remove_quiet(id: int) -> void:
	rpc_vanish.rpc(id)


@rpc("authority", "call_local", "reliable")
func rpc_vanish(id: int) -> void:
	if game.tanks.has(id):
		game.spawn_fx(game.tanks[id].position, 40.0, Color("d8fff0"), 0.3, false)
		game.clear_effects(id)
	arena.rpc_remove_enemy(id)


# ---------- Мысли босса (хост) ----------

func _mem(id: int) -> Dictionary:
	if not _b.has(id):
		_b[id] = {"cd": 1.0, "step": 0, "fire": 1.5, "tgt": 0, "goal": Vector2.INF, "st": 0.0, "det": 0.0, "stuck": 0.0, "hits": [], "tick": 0.0, "hurt": 0.0}
	return _b[id]


func _host_tick(delta: float) -> void:
	for id in info.keys():
		if not info.has(id) or not game.tanks.has(id) or game.tanks[id].dead:
			continue
		var body: Node2D = game.tanks[id]
		var safe := _inside(body.position, body.radius + 4.0)
		if safe != body.position:
			body.position = safe   # соседний танк может выдавить за край карты, там босса не достать
		if info[id].has("own"):
			if info[id]["kind"] == "pylon":
				_pylon(id, delta)
			elif info[id].get("fake", false):
				_mirage_body(game.tanks[id], _mem(id), delta)
			continue
		var b := _mem(id)
		b["cd"] = float(b["cd"]) - delta
		var t: Node2D = game.tanks[id]
		if info[id]["act"] in ["intro", "roar"]:
			if info[id]["t"] <= 0.0:
				_set_act(id, "", 0.0)
			continue
		match info[id]["kind"]:
			"brute": _brute(id, t, b)
			"hive": _hive(id, t, b)
			"fortress": _fortress(id, t, b)
			"dozer": _dozer(id, t, b, delta)
			"drill": _drill(id, t, b, delta)
			"tesla": _tesla(id, t, b, delta)
			"twin_a", "twin_b": _twin(id, t, b, delta)
			"mirage": _mirage(id, t, b, delta)
	if not link.is_empty() and link["on"]:
		_link_hits(delta)


## Цель: чаще ближайший, но иногда другой игрок, чтобы босс не прилипал к одному.
func _pick_target(b: Dictionary, from: Vector2) -> int:
	var live := _living()
	if live.is_empty():
		b["tgt"] = 0
		return 0
	live.sort_custom(func(x, y): return game.tanks[x].position.distance_squared_to(from) < game.tanks[y].position.distance_squared_to(from))
	b["tgt"] = live[0] if live.size() == 1 or rng().randf() < 0.6 else live[rng().randi_range(1, live.size() - 1)]
	return b["tgt"]


func _target(b: Dictionary, from: Vector2) -> Node2D:
	var id: int = b["tgt"]
	if id == 0 or not game.tanks.has(id) or game.tanks[id].dead:
		id = _pick_target(b, from)
	return game.tanks.get(id)


func _sees(a: Vector2, c: Vector2) -> bool:
	return game.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(a, c, 1)).is_empty()


## До первой стены по лучу.
func ray_end(from: Vector2, dir: Vector2, length: float) -> Vector2:
	var hit: Dictionary = game.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + dir * length, 1))
	return hit["position"] if not hit.is_empty() else from + dir * length


## Где разгон упрётся в стену (ящики и бочки он сносит): полоса кончается там же, поэтому видно, куда его заманить.
func _crash_end(from: Vector2, dir: Vector2, length: float, half: float) -> Vector2:
	var best := length
	var space: PhysicsDirectSpaceState2D = game.get_world_2d().direct_space_state
	for k in [-1.0, 0.0, 1.0]:
		var a: Vector2 = from + dir.orthogonal() * half * k
		var q := PhysicsRayQueryParameters2D.create(a, a + dir * length, 1)
		for i in 8:
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				break
			if hit["collider"].get("prop_id") != null and hit["collider"].get("kind") != "brick":
				q.exclude = q.exclude + [hit["rid"]]
				continue
			best = minf(best, a.distance_to(hit["position"]))
			break
	return from + dir * best


func _inside(p: Vector2, m := 70.0) -> Vector2:
	var r: Rect2 = game.world_rect.grow(-m)
	return p.clamp(r.position, r.end)


## Наводит башню и стреляет обычным выстрелом из характеристик.
func _shoot(t: Node2D, b: Dictionary, tg: Node2D, delta: float, every: float) -> void:
	if tg == null:
		return
	var want: float = (tg.position - t.position).angle()
	t.turret_angle = rotate_toward(t.turret_angle, want, 2.6 * delta)
	b["fire"] = float(b["fire"]) - delta
	if b["fire"] <= 0.0 and absf(wrapf(want - t.turret_angle, -PI, PI)) < 0.12 and t.position.distance_to(tg.position) < 720.0 and _sees(t.position, tg.position):
		b["fire"] = every * rng().randf_range(0.85, 1.2)
		game.local_fire(t, -1, t.muzzle_position(), t.turret_angle)


## Движение боссов со своими приёмами. true — обычный бот этим танком сейчас не управляет.
func drive(t: Node2D, delta: float) -> bool:
	if not info.has(t.peer_id):
		return false
	var d: Dictionary = info[t.peer_id]
	var own: bool = d["kind"] in OWN_DRIVE or d["kind"] == "pylon"
	var a: String = d["act"]
	if not own and a == "":
		return false
	t.velocity = Vector2.ZERO
	if game.can_act():
		if a == "charge":
			_charge(t, d, delta)
			return true
		if a == "under":
			var tg := _target(_mem(t.peer_id), t.position)
			if tg:
				var to: Vector2 = tg.position - t.position
				t.velocity = to.limit_length(300.0) if to.length() > 20.0 else Vector2.ZERO
				t.rotation = to.angle()
		elif own and a == "" and d["kind"] != "pylon":
			_cruise(t, delta)
			return true
	t.push = t.push.move_toward(Vector2.ZERO, 1800.0 * delta)
	t.move_and_slide()
	return true


func _cruise(t: Node2D, delta: float) -> void:
	var b := _mem(t.peer_id)
	if b["goal"] == Vector2.INF:
		return
	var goal: Vector2 = _inside(b["goal"], t.radius + 12.0)
	var dist: float = t.position.distance_to(goal)
	b["st"] = float(b["st"]) - delta
	if b["st"] <= 0.0:
		b["st"] = 0.12
		b["det"] = t._ai_pick_detour((goal - t.position).angle(), dist)
	var slow: float = t.slow_amt if t.slow_left > 0.0 else 0.0
	var want: float = (goal - t.position).angle() + float(b["det"])
	t.rotation = rotate_toward(t.rotation, want, float(t.st["turn_speed"]) * delta * (1.0 - slow * 0.5))
	var diff := absf(wrapf(want - t.rotation, -PI, PI))
	var f := 0.0 if dist < 26.0 else (1.0 if diff < 0.8 else 0.25)
	t.velocity = Vector2.RIGHT.rotated(t.rotation) * float(t.st["speed"]) * float(b.get("speed_k", 1.0)) * f * (1.0 - slow) + t.push
	t.push = t.push.move_toward(Vector2.ZERO, 1800.0 * delta)
	t.move_and_slide()
	# упёрся — проламывает себе дорогу
	b["stuck"] = float(b["stuck"]) + delta if f > 0.5 and t.get_real_velocity().length() < 15.0 else 0.0
	if b["stuck"] > 0.9:
		b["stuck"] = 0.0
		_make_room(t.position, t.radius + 14.0)


## Разгон по прямой. Стена останавливает и оглушает, игроков отбрасывает вбок.
func _charge(t: Node2D, d: Dictionary, delta: float) -> void:
	var id: int = t.peer_id
	var b := _mem(id)
	var dir: Vector2 = d["dir"]
	t.rotation = dir.angle()
	t.velocity = dir * CHARGE_SPEED
	t.move_and_slide()
	b["len"] = float(b["len"]) - CHARGE_SPEED * delta
	for pid in _living():
		var p: Node2D = game.tanks[pid]
		if pid not in b["hits"] and p.position.distance_to(t.position) < t.radius + p.radius + 6.0:
			b["hits"].append(pid)
			_hurt(pid, float(b["ram"]) * float(_k[id]["dmg"]), id)
			var side := signf(dir.cross(p.position - t.position))
			game.rpc_status.rpc(pid, 0.0, 0.0, 0.0, (dir * 0.4 + dir.orthogonal() * (-side if side != 0.0 else 1.0)) * 520.0)
	if d["kind"] == "dozer" and int(d["phase"]) >= 2:
		b["tick"] = float(b["tick"]) - delta
		if b["tick"] <= 0.0:
			b["tick"] = 0.06
			_salt += 1
			game.rpc_cloud.rpc("BF_%d" % _salt, id, t.position - dir * t.radius, "", true)
	var crash := false
	for i in t.get_slide_collision_count():
		var c: Object = t.get_slide_collision(i).get_collider()
		if c == null or t.get_slide_collision(i).get_normal().dot(dir) > -0.5:
			continue   # только чиркнул боком
		if c.get("prop_id") != null and c.get("kind") != "brick":
			game.host_damage_prop(c.prop_id, 9999.0, 0)   # ящики и бочки — не преграда
		else:
			crash = true
	if crash:
		_make_room(t.position + dir * t.radius, t.radius * 0.9)
	if crash or b["len"] <= 0.0:
		b["crash"] = crash
		_set_act(id, "stop", 0.05)


## Готовит разгон: полоса на земле, потом бросок.
func _wind(id: int, t: Node2D, b: Dictionary, tg: Node2D, length: float, delay: float, ram: float) -> void:
	var dir: Vector2 = (tg.position - t.position).normalized()
	b["len"] = length
	b["ram"] = ram
	b["hits"] = []
	# полоса только предупреждает: бьёт сам корпус
	rpc_marks.rpc([_lane(id, t.position, _crash_end(t.position, dir, length, t.radius * 0.8), t.radius, delay, 0.0, "none")])
	_set_act(id, "wind", delay, {"dir": dir})


# ----- Громила: удар по земле -----

func _brute(id: int, t: Node2D, b: Dictionary) -> void:
	var ph: int = info[id]["phase"]
	var a: String = info[id]["act"]
	if a == "slam" and info[id]["t"] <= 0.0:
		if ph >= 2:
			_ring(id, t.position, 12, rng().randf() * TAU, 260.0, 14.0)
		b["step"] = int(b["step"]) + 1
		if ph >= 2 and int(b["step"]) % 2 == 1:
			_slam(id, t, 1.1)   # в последней фазе бьёт дважды подряд
		else:
			_set_act(id, "stun", 1.3)
			b["cd"] = 4.5 if ph < 2 else 3.5
	elif a == "stun" and info[id]["t"] <= 0.0:
		_set_act(id, "", 0.0)
	elif a == "" and b["cd"] <= 0.0:
		var near := _living().any(func(x): return game.tanks[x].position.distance_to(t.position) < 300.0)
		if ph >= 1 and near:
			_slam(id, t, 1.4)
		else:
			b["cd"] = 0.4


func _slam(id: int, t: Node2D, delay: float) -> void:
	rpc_marks.rpc([_circle(id, t.position, 165.0, delay, 42.0, "boom")])
	_set_act(id, "slam", delay)


# ----- Матка: трутни и яйца -----

func _hive(id: int, t: Node2D, b: Dictionary) -> void:
	var ph: int = info[id]["phase"]
	if b["cd"] > 0.0:
		return
	b["cd"] = [7.0, 6.0, 5.0][ph]
	b["step"] = int(b["step"]) + 1
	if _drones() >= 2 + int(_k[id]["humans"]):
		return
	if ph >= 1 and int(b["step"]) % 2 == 0:
		# яйца летят под игроков: уехал — вылупится трутень, остался — ещё и больно
		var list: Array = []
		for pid in _living():
			list.append(_circle(id, _inside(game.tanks[pid].position + Vector2(rng().randf_range(-40, 40), rng().randf_range(-40, 40))), 46.0, 1.3, 22.0, "egg"))
		if list.size() < 2:
			list.append(_circle(id, _inside(t.position + Vector2.RIGHT.rotated(rng().randf() * TAU) * 130.0), 46.0, 1.3, 22.0, "egg"))
		rpc_marks.rpc(list)
	else:
		for i in (1 if int(_k[id]["humans"]) == 1 and ph < 2 else 2):   # одному игроку хватает одного
			_hatch(id, t.position + Vector2.RIGHT.rotated(rng().randf() * TAU) * 70.0)


func _drones() -> int:
	var n := 0
	for id in game.tanks:
		if game.teams.get(id, -1) == 1 and not game.tanks[id].dead and not arena.bosses.has(id):
			n += 1
	return n


func _hatch(own: int, p: Vector2) -> void:
	var m := Cards.base_stats()
	m["max_hp"] = 38.0
	m["damage"] = 8.0 * float(_k[own]["dmg"])
	m["speed"] *= 1.15
	m["cooldown"] *= 2.0
	m["bullet_size"] = 4.0
	if int(info[own]["phase"]) >= 2:
		m["death_blast"] = 60.0   # последняя фаза: трутни взрываются, вплотную их не бить
		m["death_dmg"] = 18.0
	arena.rpc_add_enemies.rpc([[_new_id(), arena._near_free_point(p), m, false, "Трутень"]])


# ----- Крепость: кольца с проходом и миномёт -----

func _fortress(id: int, t: Node2D, b: Dictionary) -> void:
	var ph: int = info[id]["phase"]
	var a: String = info[id]["act"]
	if a == "spiral":
		if info[id]["t"] <= 0.0:
			b["n"] = int(b["n"]) - 1
			b["hole"] = float(b["hole"]) + 0.5 * float(b["turn"])   # проход сдвигается: едем вместе с ним
			_ring(id, t.position, 22, 0.0, 210.0, 16.0, b["hole"], 1.15)
			if b["n"] > 0:
				_set_act(id, "spiral", 0.85)
			else:
				_set_act(id, "stun", 1.8)
				b["cd"] = 2.5
		return
	if a == "stun":
		if info[id]["t"] <= 0.0:
			_set_act(id, "", 0.0)
		return
	if b["cd"] > 0.0:
		return
	b["step"] = int(b["step"]) + 1
	b["cd"] = [2.6, 2.4, 2.2][ph]
	if ph >= 2 and int(b["step"]) % 4 == 0:
		b["n"] = 5
		b["turn"] = 1.0 if rng().randf() < 0.5 else -1.0
		var tg := _target(b, t.position)
		b["hole"] = (tg.position - t.position).angle() if tg else 0.0
		_set_act(id, "spiral", 0.9)
	elif ph >= 1 and int(b["step"]) % 2 == 0:
		var list: Array = []
		for pid in _living():
			var p: Node2D = game.tanks[pid]
			for i in 3:
				var at: Vector2 = p.position if i == 0 else p.position + Vector2.RIGHT.rotated(rng().randf() * TAU) * rng().randf_range(110.0, 170.0)
				list.append(_circle(id, _inside(at, 30.0), 58.0, 1.15 + 0.25 * i, 30.0, "boom"))
		rpc_marks.rpc(list)
		Sfx.play("shot_mortar", t.position)
	else:
		_ring(id, t.position, 14, t.rotation, 300.0, 15.0)


# ----- Бульдозер: лоб не пробить, разгон, стены -----

func _dozer(id: int, t: Node2D, b: Dictionary, delta: float) -> void:
	var ph: int = info[id]["phase"]
	var tg := _target(b, t.position)
	match info[id]["act"]:
		"wind":
			t.rotation = rotate_toward(t.rotation, info[id]["dir"].angle(), 9.0 * delta)
			if info[id]["t"] <= 0.0:
				_set_act(id, "charge", 3.0)
		"stop":
			b["step"] = int(b["step"]) + 1
			if b["crash"] and ph >= 1:
				# стена разлетается камнями
				var list: Array = []
				var c: Vector2 = t.position + info[id]["dir"] * t.radius
				for i in 4 + ph:
					list.append(_circle(id, _inside(c + Vector2.RIGHT.rotated(rng().randf() * TAU) * rng().randf_range(70.0, 190.0), 30.0), 44.0, 0.95 + 0.08 * i, 20.0, "boom"))
				rpc_marks.rpc(list)
			if not b["crash"] and int(b["step"]) <= ph:
				_pick_target(b, t.position)
				_set_act(id, "", 0.0)
				b["cd"] = 0.25   # промахнулся — сразу ещё раз
			else:
				b["step"] = 0
				b["cd"] = [3.4, 3.0, 2.0][ph]
				_set_act(id, "stun", 2.6 if b["crash"] else 1.3)
				_pick_target(b, t.position)
		"stun":
			if info[id]["t"] <= 0.0:
				_set_act(id, "", 0.0)
		"":
			if tg == null:
				return
			b["goal"] = tg.position
			b["speed_k"] = 1.0 if ph < 2 else 1.45
			_shoot(t, b, tg, delta, 1.5 if ph < 2 else 1.0)
			if b["cd"] <= 0.0 and t.position.distance_to(tg.position) < 620.0:
				_wind(id, t, b, tg, 820.0, [1.05, 0.95, 0.85][ph], 40.0)


# ----- Бур: уходит под землю и вылезает под игроком -----

func _drill(id: int, t: Node2D, b: Dictionary, delta: float) -> void:
	var ph: int = info[id]["phase"]
	var tg := _target(b, t.position)
	match info[id]["act"]:
		"":
			if tg == null:
				return
			var off: Vector2 = (t.position - tg.position).normalized() * 230.0
			b["goal"] = tg.position + off.rotated(0.5)
			_shoot(t, b, tg, delta, 1.3)
			if b["cd"] <= 0.0:
				b["step"] = [1, 2, 3][ph]
				_pick_target(b, t.position)
				_set_act(id, "dive", 0.7)
		"dive":
			if info[id]["t"] <= 0.0:
				_set_act(id, "under", 1.7)
		"under":
			b["tick"] = float(b["tick"]) - delta
			if ph >= 2 and b["tick"] <= 0.0 and t.get_real_velocity().length() > 120.0:
				b["tick"] = 0.3   # последняя фаза: ход за ним проваливается
				rpc_marks.rpc([_circle(id, t.position, 40.0, 1.0, 18.0, "dust")])
			if info[id]["t"] <= 0.0 and tg:
				var v: Vector2 = tg.get_real_velocity() if tg.is_local() else tg._target_vel
				var p := _inside(tg.position + v * 0.3, 50.0)
				rpc_marks.rpc([_circle(id, p, 88.0, 1.1, 34.0, "rock")])
				_set_act(id, "emerge", 1.1, {"at": p})
		"emerge":
			if info[id]["t"] <= 0.0:
				b["step"] = int(b["step"]) - 1
				_ring(id, t.position, 8 + 2 * ph, rng().randf() * TAU, 240.0, 11.0)
				if b["step"] > 0:
					_pick_target(b, t.position)
					_set_act(id, "under", 0.8)
				else:
					b["cd"] = [4.2, 3.6, 3.0][ph]
					_set_act(id, "stun", 2.2)
		"stun":
			if info[id]["t"] <= 0.0:
				_set_act(id, "", 0.0)


# ----- Тесла: столбы держат щит, лучи по кругу -----

func _tesla(id: int, t: Node2D, b: Dictionary, delta: float) -> void:
	var ph: int = info[id]["phase"]
	var tg := _target(b, t.position)
	var shield := shielded(id)
	if beams.has(id):
		_beam_hits(id, t, delta)
	match info[id]["act"]:
		"stun":
			if info[id]["t"] <= 0.0:
				_set_act(id, "", 0.0)
				b["open"] = 5.0
				b["cd"] = 0.5
			return
		"beam":
			if info[id]["t"] > 0.0 and (shield or not b.get("had", false)):
				return
			_set_act(id, "", 0.0)
			b["cd"] = 1.6
		"raise":
			if info[id]["t"] <= 0.0:
				_raise_pylons(id, t)
				b["had"] = true
				b["cd"] = 1.4
				_set_act(id, "", 0.0)
			return
	if b.get("had", false) and not shield:
		b["had"] = false
		rpc_clear_marks.rpc(id)
		_set_act(id, "stun", 4.5)
		return
	if not shield:
		b["open"] = float(b.get("open", 0.0)) - delta
		if b["open"] <= 0.0:
			_set_act(id, "raise", 1.0)
			return
	if tg == null:
		return
	b["goal"] = game.world_rect.get_center() if t.position.distance_to(tg.position) < 520.0 else tg.position
	_shoot(t, b, tg, delta, 1.5)
	if b["cd"] <= 0.0:
		b["step"] = int(b["step"]) + 1
		if int(b["step"]) % 2 == 1:
			# лучи начинают посередине между игроком и собой: есть время решить, куда ехать
			var n := ph + 1
			var dir := 1.0 if rng().randf() < 0.5 else -1.0
			var a0: float = (tg.position - t.position).angle() - dir * minf(1.3, PI / n)
			var dur := 5.0
			rpc_beam.rpc(id, a0, dir * [0.55, 0.5, 0.42][ph], n, 1.2, dur)
			_set_act(id, "beam", 1.2 + dur)
		else:
			var list: Array = []
			for pid in _living():
				var p: Node2D = game.tanks[pid]
				var v: Vector2 = p.get_real_velocity() if p.is_local() else p._target_vel
				for i in 3 + ph:
					list.append(_circle(id, _inside(p.position + v * 0.45 * i, 30.0), 50.0, 1.0 + 0.4 * i, 24.0, "bolt"))
			rpc_marks.rpc(list)
			b["cd"] = 3.0


func _raise_pylons(id: int, t: Node2D) -> void:
	var hum: int = _k[id]["humans"]
	var n := 2 if hum == 1 else 3
	var from := rng().randf() * TAU
	var list: Array = []
	for i in n:
		var p: Vector2 = _inside(t.position + Vector2.RIGHT.rotated(from + TAU * i / n) * 250.0, 60.0)
		_make_room(p, 34.0)
		var s := Cards.base_stats()
		s["max_hp"] = (55.0 + 14.0 * (int(_k[id]["tier"]) - 1)) * (0.7 + 0.3 * hum)
		s["ammo"] = 0
		s["speed"] = 0.0
		s["ability"] = "none"
		s["damage"] = 10.0
		var pid := _new_id()
		list.append([pid, p, s, "Столб", {"kind": "pylon", "act": "", "t": 0.0, "T": 1.0, "phase": 0, "own": id, "rot": 0.0}])
	rpc_boss_spawn.rpc(list)


func _pylon(id: int, _delta: float) -> void:
	game.tanks[id].turret_angle += _delta * 1.5


## Направления лучей сейчас.
func beam_dirs(id: int) -> Array:
	var bm: Dictionary = beams[id]
	var a: float = float(bm["a"]) + float(bm["w"]) * maxf(0.0, float(bm["t"]) - float(bm["warm"]))
	var out: Array = []
	for i in int(bm["n"]):
		out.append(a + TAU * i / int(bm["n"]))
	return out


func beam_on(id: int) -> bool:
	return beams.has(id) and beams[id]["t"] >= beams[id]["warm"]


func _beam_hits(id: int, t: Node2D, delta: float) -> void:
	if not beam_on(id):
		return
	b_wait(id, delta)
	for a in beam_dirs(id):
		var dir := Vector2.RIGHT.rotated(a)
		var end := ray_end(t.position, dir, BEAM_LEN)
		for pid in _living():
			var p: Node2D = game.tanks[pid]
			if _zap_ready(id, pid) and Geometry2D.get_closest_point_to_segment(p.position, t.position, end).distance_to(p.position) < BEAM_HALF + p.radius * 0.7:
				_zap(id, pid, 16.0)


## Луч и молния бьют одного игрока не чаще раза в 0,45 с.
var _zaps := {}


func b_wait(_id: int, _delta: float) -> void:
	for k in _zaps.keys():
		if game._fx_clock - float(_zaps[k]) > 2.0:
			_zaps.erase(k)


func _zap_ready(_id: int, pid: int) -> bool:
	return game._fx_clock - float(_zaps.get(pid, -10.0)) > 0.45


func _zap(id: int, pid: int, dmg: float) -> void:
	_zaps[pid] = game._fx_clock
	_hurt(pid, dmg * float(_k[id]["dmg"]), id)


# ----- Близнецы: добить обоих вместе -----

func _twin(id: int, t: Node2D, b: Dictionary, delta: float) -> void:
	var red: bool = info[id]["kind"] == "twin_a"
	var mate: int = info[id]["mate"]
	var alone: bool = act(mate) == "down"
	var ph: int = info[id]["phase"]
	var tg := _target(b, t.position)
	if red or not game.tanks.has(mate):
		_twins_link(id, mate, ph)
	match info[id]["act"]:
		"down":
			if info[id]["t"] <= 0.0:
				game.rpc_set_hp.rpc(id, float(t.st["max_hp"]) * 0.4, 0, false)
				b["heat"] = 0.0
				_set_act(id, "", 0.0)
			return
		"wind":
			t.rotation = rotate_toward(t.rotation, info[id]["dir"].angle(), 9.0 * delta)
			if info[id]["t"] <= 0.0:
				_set_act(id, "charge", 2.0)
			return
		"stop":
			_set_act(id, "stun", 1.2)
			b["cd"] = 3.0
			return
		"aim":
			if info[id]["t"] <= 0.0:
				b["step"] = int(b["step"]) + 1
				if ph >= 2 and int(b["step"]) % 2 == 1 and tg:
					_snipe(id, t, tg, 0.85, 28.0)
				else:
					_set_act(id, "", 0.0)
					b["cd"] = 2.6 if not alone else 1.6
			return
		"stun":
			if info[id]["t"] <= 0.0:
				_set_act(id, "", 0.0)
			return
	if tg == null or info[id]["act"] != "":
		return
	b["speed_k"] = 1.25 if alone else 1.0
	var d: float = t.position.distance_to(tg.position)
	var away: Vector2 = (t.position - tg.position).normalized()
	if red:
		b["goal"] = tg.position + away.rotated(0.6) * 170.0
		_shoot(t, b, tg, delta, 1.5 if not alone else 1.1)
		if b["cd"] <= 0.0 and d < 420.0:
			_wind(id, t, b, tg, 430.0, 0.9, 28.0)
	else:
		b["goal"] = tg.position + away.rotated(-0.4) * 430.0
		if b["cd"] <= 0.0 and _sees(t.position, tg.position):
			_snipe(id, t, tg, 1.05, 28.0)
		else:
			_shoot(t, b, tg, delta, 1.6)


## Прицельный выстрел по полосе до первой стены.
func _snipe(id: int, t: Node2D, tg: Node2D, delay: float, dmg: float) -> void:
	var dir: Vector2 = (tg.position - t.position).normalized()
	t.turret_angle = dir.angle()
	rpc_marks.rpc([_lane(id, t.position, ray_end(t.position, dir, 900.0), 13.0, delay, dmg, "shot")])
	_set_act(id, "aim", delay, {"dir": dir})


## Молния между близнецами: со второй фазы включается по очереди, в третьей почти всегда.
func _twins_link(id: int, mate: int, ph: int) -> void:
	if ph < 1 or act(id) == "down" or act(mate) == "down" or not game.tanks.has(mate):
		if not link.is_empty():
			rpc_link.rpc(0, 0, false, 0.0)
		return
	if link.is_empty():
		rpc_link.rpc(id, mate, false, 1.5)
	elif link["t"] <= 0.0:
		var on: bool = not link["on"]
		rpc_link.rpc(id, mate, on, ([3.5, 6.0][ph - 1]) if on else ([3.5, 1.6][ph - 1]))


func _link_hits(delta: float) -> void:
	if not game.tanks.has(link["a"]) or not game.tanks.has(link["b"]) or not _k.has(link["a"]):
		return
	b_wait(0, delta)
	var p: Vector2 = game.tanks[link["a"]].position
	var q: Vector2 = game.tanks[link["b"]].position
	for pid in _living():
		var t: Node2D = game.tanks[pid]
		if _zap_ready(0, pid) and Geometry2D.get_closest_point_to_segment(t.position, p, q).distance_to(t.position) < BEAM_HALF + t.radius * 0.6:
			_zap(link["a"], pid, 10.0)


# ----- Мираж: найти настоящего -----

func _mirage(id: int, t: Node2D, b: Dictionary, delta: float) -> void:
	var ph: int = info[id]["phase"]
	match info[id]["act"]:
		"gone":
			if info[id]["t"] <= 0.0:
				_split(id, t, 2 + ph)
			return
		"stun":
			if info[id]["t"] <= 0.0:
				_set_act(id, "gone", 0.8)
			return
	b["show"] = float(b.get("show", 0.0)) - delta
	if b["show"] <= 0.0:
		_drop_fakes(id)
		_set_act(id, "gone", 0.8)
		return
	if b.get("split", false) and float(b["hurt"]) - float(b["hurt0"]) > float(t.st["max_hp"]) * 0.10:
		# нашли: двойники пропадают, настоящий на время теряется
		b["split"] = false
		_drop_fakes(id)
		rpc_clear_marks.rpc(id)
		_set_act(id, "stun", 1.8)
		return
	_mirage_body(t, b, delta)
	# прицельные выстрелы всех разом: настоящий больнее
	if b["cd"] <= 0.0:
		b["cd"] = [4.2, 3.7, 3.2][ph]
		var list: Array = []
		for x in [id] + _minions(id, "mirage"):
			var m: Node2D = game.tanks[x]
			var tg := _target(_mem(x), m.position)
			if tg and _sees(m.position, tg.position):
				var dir: Vector2 = (tg.position - m.position).normalized()
				var ln := _lane(id, m.position, ray_end(m.position, dir, 800.0), 12.0, 1.1, 26.0 if x == id else 10.0, "shot")
				list.append(ln)
		if not list.is_empty():
			rpc_marks.rpc(list)


## Едет по кругу вокруг цели и постреливает: настоящий и двойники ведут себя одинаково.
func _mirage_body(t: Node2D, b: Dictionary, delta: float) -> void:
	var tg := _target(b, t.position)
	if tg == null:
		return
	if not b.has("side"):
		b["side"] = 1.0 if rng().randf() < 0.5 else -1.0
	var away: Vector2 = (t.position - tg.position).normalized()
	b["goal"] = tg.position + away.rotated(0.55 * float(b["side"])) * 290.0
	_shoot(t, b, tg, delta, 1.9)


func _split(id: int, t: Node2D, n: int) -> void:
	var b := _mem(id)
	var tg := _target(b, t.position)
	var c: Vector2 = tg.position if tg else t.position
	var from := rng().randf() * TAU
	var spots: Array = []
	for i in n + 1:
		var p := _inside(c + Vector2.RIGHT.rotated(from + TAU * i / (n + 1)) * 330.0, 60.0)
		if p.distance_to(c) < 230.0:
			p = _inside(c + (game.world_rect.get_center() - c).normalized().rotated(rng().randf_range(-0.9, 0.9)) * 330.0, 60.0)
		_make_room(p, 44.0)
		spots.append(p)
	spots.shuffle()
	var rot: float = (c - spots[0]).angle()
	t.turret_angle = rot
	t.rotation = rot
	_set_act(id, "", 0.0, {"at": spots[0]})
	b["split"] = true
	b["show"] = 13.0
	b["hurt0"] = b["hurt"]
	b["cd"] = 2.0
	b.erase("side")
	var list: Array = []
	for i in range(1, n + 1):
		var fid := _new_id()
		var s: Dictionary = game.stats[id].duplicate()
		s["max_hp"] = 1.0
		s["damage"] = float(s["damage"]) * 0.4
		_k[fid] = _k[id]
		list.append([fid, spots[i], s, game.names[id], {"kind": "mirage", "act": "", "t": 0.0, "T": 1.0, "phase": 0, "own": id, "fake": true, "rot": (c - spots[i]).angle()}])
	rpc_boss_spawn.rpc(list)


func _drop_fakes(id: int) -> void:
	for x in _minions(id, "mirage"):
		_remove_quiet(x)
