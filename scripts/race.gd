extends Node2D
## «Гонки»: заезд по трассе с предметами из капсул (без обычной стрельбы).
## Режим — вариант раундов (mode "duel", каждый сам за себя): первый на финише выигрывает заезд,
## остальные берут гоночную карточку. Предметы и чекпоинты считает хост.

var game: Node
var on := false:
	set(v):
		on = v
		if not v:
			hide_gp_table()
		queue_redraw()             # заезд кончился — стереть трассу, иначе она остаётся в других режимах
var laps := 2
const WINS := 3
const STUN_SAFE := 1.5   # секунд защиты после оглушения
const REACH := 190.0        # радиус засчёта чекпоинта
const SPEED_K := 1.3         # на трассе всё быстрее
const BOX_R := 38.0
const BOX_BACK := 4.0
const NITRO_T := 2.2
const MINE_R := 40.0         # ближе центр танка — мина срабатывает
## Боты и чужие мины. Заметит ли бот мину — случай, один раз на пару «бот — мина» (по сложности: лёгкие, обычные,
## сложные). Попадаются все, даже сложные: так решил Иван.
const MINE_DODGE := [0.35, 0.6, 0.85]
const MINE_SEE := 340.0      # с какого расстояния бот объезжает
const BOT_R := 16.0          # полуширина танка для проверки пути: чуть уже корпуса, вдоль стены ехать можно
const LANES := [-95.0, -48.0, 0.0, 48.0, 95.0]   # полосы ботов: сдвиг от середины трассы
const BOX_SEE := 460.0        # с какого расстояния бот сворачивает к капсуле
const PASS_SEE := 130.0       # с какого — обгоняет того, кто мешает ехать
const MINE_GAP := 24.0       # запас сверх радиуса срабатывания
## Трамплин: заехали по стрелке быстрее RAMP_MIN — летим AIR_T секунд над ограждениями, грязью и минами.
const RAMP_MIN := 120.0
const AIR_T := 0.7
const RAMP_KICK := 1.25      # трамплин чуть разгоняет — долетаем за ограждение
## Катящийся валун: ездит поперёк трассы туда-обратно, сбивает и оглушает. Хост решает попадание.
const ROLLER_R := 30.0
## Бот решает по случаю: срезать ли через трамплин (один раз на трамплин за круг) и заметит ли валун.
const RAMP_TAKE := [0.3, 0.55, 0.8]

## Гран-при: несколько трасс подряд, очки за места, в конце — кубок. Карточки за проигранные заезды
## копятся до конца Гран-при (как и в заездах до побед). «Турнир» — другое: там разные режимы подряд.
const GP_POINTS := [10, 7, 5, 3, 2, 1]
const GP_WAIT := 15.0        # после первого финиша остальным даётся столько секунд
## Заезд на время: один, без капсул, 3 круга, против своего лучшего заезда (призрак).
const TT_LAPS := 3
const GHOST_DT := 0.1        # призрак: точка раз в 0.1 с
## Меняется вместе с управлением в гонках: старые рекорды и призраки отбрасываются, а не показываются неверно.
const PHYS_VER := 1

## Предметы: имя, цвет. Свои, без отсылок к другим играм.
const ITEMS := {
	"nitro": ["Нитро", Color("ff9a3d")],
	"triple": ["Нитро ×3", Color("ffc15e")],
	"drone": ["Дрон-перехватчик", Color("8ad8ff")],
	"emp": ["ЭМИ-мина", Color("b48aff")],
	"pulse": ["Ударная волна", Color("c9a0ff")],
	"shield": ["Щит", Color("7ad7ff")],
	"storm": ["Гроза", Color("ffe066")],
	"warp": ["Скачок", Color("7affc4")],
}

## Трассы: мир, ограждения, путь (точки для ботов и разметки), чекпоинты (номера точек пути,
## первый — старт/финиш), капсулы, ускорители [прямоугольник, угол], грязь, лёд.
const TRACKS := [
	{"name": "Кольцо", "size": Vector2(2600, 1600),
	 "walls": [Rect2(420, 420, 1760, 760), Rect2(900, 20, 60, 220), Rect2(1600, 200, 60, 220), Rect2(1300, 1180, 60, 200)],
	 "wp": [Vector2(560, 220), Vector2(900, 330), Vector2(1250, 220), Vector2(1630, 110), Vector2(2050, 220),
		Vector2(2390, 330), Vector2(2390, 800), Vector2(2390, 1280), Vector2(1800, 1380), Vector2(1330, 1480),
		Vector2(800, 1380), Vector2(210, 1280), Vector2(210, 800), Vector2(210, 330)],
	 "cp": [0, 2, 4, 6, 8, 10, 12],
	 "boxes": [Vector2(1250, 120), Vector2(1250, 220), Vector2(1250, 320), Vector2(2290, 800), Vector2(2390, 800), Vector2(2490, 800),
		Vector2(800, 1280), Vector2(800, 1380), Vector2(800, 1480)],
	 "pads": [[Rect2(650, 170, 100, 100), 0.0], [Rect2(1900, 1330, 100, 100), PI]],
	 "mud": [Rect2(260, 1180, 160, 160), Rect2(2180, 260, 160, 160)],
	 "ice": [],
	 "ramps": [[Rect2(820, 130, 70, 100), 0.0, 1], [Rect2(1520, 260, 70, 110), 0.0, 3], [Rect2(1370, 1220, 70, 110), PI, 9]],
	 "rollers": [[Vector2(2200, 1000), Vector2(2560, 1000), 3.2, 0.0]]},
	{"name": "Шпилька", "size": Vector2(2600, 1600),
	 "walls": [Rect2(420, 420, 630, 760), Rect2(1550, 420, 630, 760), Rect2(1050, 420, 500, 180), Rect2(1270, 800, 60, 780)],
	 "wp": [Vector2(560, 220), Vector2(1300, 220), Vector2(2050, 220), Vector2(2390, 350), Vector2(2390, 1250),
		Vector2(1900, 1380), Vector2(1440, 1300), Vector2(1440, 700), Vector2(1160, 700), Vector2(1160, 1300),
		Vector2(700, 1380), Vector2(210, 1250), Vector2(210, 350)],
	 "cp": [0, 2, 4, 7, 9, 11],
	 "boxes": [Vector2(1300, 120), Vector2(1300, 220), Vector2(1300, 320), Vector2(2290, 800), Vector2(2390, 800), Vector2(2490, 800),
		Vector2(1440, 1000), Vector2(1160, 1000)],
	 "pads": [[Rect2(1700, 170, 100, 100), 0.0], [Rect2(550, 1330, 100, 100), PI]],
	 "mud": [],
	 "ice": [Rect2(1050, 600, 500, 200)],
	 "ramps": [],
	 "rollers": [[Vector2(40, 800), Vector2(400, 800), 3.0, 0.0], [Vector2(2200, 1050), Vector2(2560, 1050), 3.4, 1.5]]},
	{"name": "Зигзаг", "size": Vector2(2800, 1600),
	 "walls": [Rect2(420, 420, 1960, 760), Rect2(820, 20, 60, 230), Rect2(1380, 190, 60, 230), Rect2(1940, 20, 60, 230),
		Rect2(1100, 1180, 60, 230), Rect2(1700, 1350, 60, 230)],
	 "wp": [Vector2(560, 220), Vector2(850, 335), Vector2(1110, 220), Vector2(1410, 105), Vector2(1680, 220),
		Vector2(1970, 335), Vector2(2380, 300), Vector2(2590, 800), Vector2(2400, 1300), Vector2(1730, 1265),
		Vector2(1400, 1380), Vector2(1130, 1495), Vector2(700, 1380), Vector2(210, 1250), Vector2(210, 350)],
	 "cp": [0, 2, 4, 7, 9, 12, 13],
	 "boxes": [Vector2(2480, 800), Vector2(2580, 800), Vector2(2680, 800), Vector2(700, 1280), Vector2(700, 1380), Vector2(700, 1480)],
	 "pads": [[Rect2(2150, 250, 100, 100), 0.0]],
	 "mud": [],
	 "ice": [Rect2(20, 600, 400, 500)],
	 "ramps": [[Rect2(740, 130, 70, 100), 0.0, 1], [Rect2(1300, 250, 70, 110), 0.0, 3], [Rect2(1860, 130, 70, 100), 0.0, 5],
		[Rect2(1770, 1350, 70, 110), PI, 9], [Rect2(1170, 1250, 70, 110), PI, 11]],
	 "rollers": [[Vector2(2400, 1050), Vector2(2760, 1050), 3.2, 0.0]]},
	{"name": "Восьмёрка", "size": Vector2(3000, 1600),
	 "walls": [Rect2(420, 420, 800, 760), Rect2(1780, 420, 800, 760)],
	 "wp": [Vector2(560, 220), Vector2(1100, 220), Vector2(1400, 600), Vector2(1600, 1000), Vector2(1900, 1380),
		Vector2(2500, 1380), Vector2(2780, 1100), Vector2(2780, 500), Vector2(2500, 220), Vector2(1900, 220),
		Vector2(1600, 600), Vector2(1400, 1000), Vector2(1100, 1380), Vector2(500, 1380), Vector2(220, 1100), Vector2(220, 500)],
	 "cp": [0, 3, 6, 8, 11, 14],
	 "boxes": [Vector2(2680, 800), Vector2(2780, 800), Vector2(2880, 800), Vector2(120, 800), Vector2(220, 800), Vector2(320, 800)],
	 "pads": [[Rect2(2100, 1330, 100, 100), 0.0], [Rect2(700, 1330, 100, 100), PI]],
	 "mud": [],
	 "ice": [Rect2(1300, 700, 400, 200)],
	 "ramps": [[Rect2(1250, 420, 80, 80), 0.902, -1], [Rect2(1670, 420, 80, 80), 2.24, -1]],
	 "rollers": [[Vector2(2600, 1000), Vector2(2960, 1000), 3.0, 0.0], [Vector2(40, 600), Vector2(400, 600), 3.0, 1.5]]},
	{"name": "Карьер", "size": Vector2(3000, 1800),
	 "walls": [Rect2(420, 420, 2160, 960), Rect2(865, 85, 70, 70), Rect2(1115, 265, 70, 70), Rect2(1365, 85, 70, 70),
		Rect2(1615, 265, 70, 70), Rect2(1865, 85, 70, 70), Rect2(900, 1555, 1300, 50)],
	 "wp": [Vector2(560, 220), Vector2(1100, 210), Vector2(1600, 210), Vector2(2100, 220), Vector2(2780, 400),
		Vector2(2780, 1000), Vector2(2780, 1580), Vector2(2400, 1580), Vector2(2150, 1690), Vector2(1550, 1690),
		Vector2(950, 1690), Vector2(700, 1580), Vector2(220, 1580), Vector2(220, 1000), Vector2(220, 400)],
	 "cp": [0, 3, 5, 7, 11, 13],
	 "boxes": [Vector2(2680, 1000), Vector2(2780, 1000), Vector2(2880, 1000), Vector2(120, 1000), Vector2(220, 1000), Vector2(320, 1000)],
	 "pads": [[Rect2(1500, 1640, 100, 100), PI]],
	 "mud": [Rect2(900, 1380, 1300, 175)],
	 "ice": [Rect2(2580, 600, 400, 600)],
	 "ramps": [],
	 "rollers": [[Vector2(40, 700), Vector2(400, 700), 3.0, 0.0], [Vector2(40, 1300), Vector2(400, 1300), 3.0, 1.5]]},
	{"name": "Овал", "size": Vector2(3200, 1400),
	 "walls": [Rect2(420, 420, 2360, 560)],
	 "wp": [Vector2(560, 220), Vector2(1600, 220), Vector2(2650, 220), Vector2(2980, 700), Vector2(2650, 1180),
		Vector2(1600, 1180), Vector2(550, 1180), Vector2(220, 700)],
	 "cp": [0, 2, 4, 6],
	 "boxes": [Vector2(1600, 120), Vector2(1600, 220), Vector2(1600, 320), Vector2(1600, 1080), Vector2(1600, 1180), Vector2(1600, 1280)],
	 "pads": [[Rect2(1050, 170, 100, 100), 0.0], [Rect2(2050, 1130, 100, 100), PI]],
	 "mud": [],
	 "ice": [],
	 "ramps": [],
	 "rollers": [[Vector2(2150, 60), Vector2(2150, 380), 2.8, 0.0], [Vector2(1050, 1020), Vector2(1050, 1340), 2.8, 1.4]]},
	{"name": "Серпантин", "size": Vector2(2800, 1800),
	 "walls": [Rect2(420, 420, 1960, 500), Rect2(2000, 920, 60, 580), Rect2(1600, 1200, 60, 580), Rect2(1200, 920, 60, 580), Rect2(800, 1200, 60, 580)],
	 "wp": [Vector2(560, 220), Vector2(1400, 220), Vector2(2250, 220), Vector2(2580, 500), Vector2(2580, 1050), Vector2(2030, 1640),
		Vector2(1630, 1060), Vector2(1230, 1640), Vector2(830, 1060), Vector2(220, 1100), Vector2(220, 500)],
	 "cp": [0, 2, 4, 6, 8, 10],
	 "boxes": [Vector2(1400, 120), Vector2(1400, 220), Vector2(1400, 320), Vector2(2480, 800), Vector2(2580, 800), Vector2(2680, 800)],
	 "pads": [[Rect2(800, 170, 100, 100), 0.0]],
	 "mud": [],
	 "ice": [Rect2(1260, 1500, 340, 280)],
	 "ramps": [],
	 "rollers": [[Vector2(40, 750), Vector2(400, 750), 3.0, 0.0]]},
	{"name": "Каньон", "size": Vector2(3000, 1600),
	 "walls": [Rect2(420, 420, 2160, 760), Rect2(900, 20, 60, 240), Rect2(1400, 180, 60, 240), Rect2(1900, 20, 60, 240)],
	 "wp": [Vector2(560, 220), Vector2(930, 340), Vector2(1180, 220), Vector2(1430, 100), Vector2(1680, 220), Vector2(1930, 340),
		Vector2(2300, 220), Vector2(2780, 450), Vector2(2780, 1000), Vector2(2400, 1380), Vector2(1500, 1380), Vector2(600, 1380),
		Vector2(220, 1000), Vector2(220, 450)],
	 "cp": [0, 2, 4, 7, 10, 12],
	 "boxes": [Vector2(2680, 800), Vector2(2780, 800), Vector2(2880, 800), Vector2(120, 800), Vector2(220, 800), Vector2(320, 800)],
	 "pads": [[Rect2(2050, 1330, 100, 100), PI]],
	 "mud": [Rect2(1250, 1180, 420, 400)],
	 "ice": [],
	 "ramps": [[Rect2(820, 140, 70, 100), 0.0, 1], [Rect2(1320, 250, 70, 110), 0.0, 3], [Rect2(1820, 140, 70, 100), 0.0, 5],
		[Rect2(1700, 1290, 70, 180), PI, -1, 1.45]],
	 "rollers": [[Vector2(40, 1150), Vector2(400, 1150), 3.4, 1.5]]},
]
const START_X := 430.0
const START_Y := 220.0       # середина первой прямой (у всех трасс одинаково)

var track := 0
var next_cp: Dictionary = {}    # id → номер следующего чекпоинта (в списке cp)
var lap: Dictionary = {}        # id → пройдено кругов
var held: Dictionary = {}       # id → [предметы]
var ai_idx: Dictionary = {}     # бот → номер точки пути
var boxes_on: Array = []        # капсула доступна?
var drones: Dictionary = {}     # имя → {pos, owner, target, life}
var mines: Dictionary = {}      # имя → {pos, owner}
var _dodge: Dictionary = {}     # бот → {имя мины → сторона объезда: 1 или -1, 0 — не заметил и едет прямо}
var _lane: Dictionary = {}      # бот → [номер точки пути, его полоса у этой точки]
var _tail: Dictionary = {}      # хост: id → на последний круг ушёл последним
var _t0 := 0.0
var _counter := 0
var _used: Dictionary = {}      # автотест: id → предметы, применённые за заезд
var _grid: Dictionary = {}      # автотест: id → место на старте
var clock := 0.0                # время заезда у каждого (валуны ездят по нему одинаково у всех)
var _ramp_roll: Dictionary = {} # бот → {"номер трамплина:круг": срезает?}
var _my_place := 0
var _place_t := 0.0
var jumps: Dictionary = {}      # автотест: id → прыжков
var drifts: Dictionary = {}     # автотест: id → мини-турбо
var drafts: Dictionary = {}     # автотест: id → рывков из потока
var roller_hits := 0            # автотест
var kind := ""                  # "" — заезды до побед, "gp" — Гран-при, "tt" — заезд на время
var gp_points: Dictionary = {}  # Гран-при: id → очки
var gp_last: Array = []         # Гран-при: порядок последнего заезда
var _gp_list: Array = []        # хост: трассы этого Гран-при
var _finished: Array = []       # хост: кто уже финишировал в этом заезде (Гран-при)
var _first_t := -1.0            # хост: когда финишировал первый
var _gp_panel: PanelContainer
var _gp_label: Label
var _rec := PackedByteArray()   # заезд на время: свой путь (для нового призрака)
var _rec_t := 0.0
var _splits: Array = []         # заезд на время: время на чекпоинтах
var ghost := PackedVector3Array()   # лучший заезд: x, y, угол
var best: Dictionary = {}       # {t, s: сплиты} — рекорд этой трассы или пусто
var tt_result := ""             # подпись после финиша заезда на время
var _tt_runs := 0               # автотест: сколько заездов на время проехали


func wins_needed() -> int:
	return WINS


func _ready() -> void:
	_make_ground()


func cur() -> Dictionary:
	return TRACKS[track]


func wps() -> Array:
	return TRACKS[track]["wp"]


func cps() -> Array:
	return TRACKS[track]["cp"]


func cp_pos(i: int) -> Vector2:
	return wps()[cps()[i]]


## Начало заезда (у всех). Строит трассу и ставит танки на старт.
func build_round(rnum: int, p_track: int) -> void:
	track = p_track % TRACKS.size()
	laps = TT_LAPS if kind == "tt" else game.rules.lim("laps", 2)
	if rnum == 1:
		gp_points.clear()
		gp_last.clear()
		for id in game.players:
			gp_points[id] = 0
	if _gp_panel:
		_gp_panel.visible = false
	_finished.clear()
	_first_t = -1.0
	_rec = PackedByteArray()
	_rec_t = 0.0
	_splits.clear()
	tt_result = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--race-track="):
			track = int(a.substr(13)) % TRACKS.size()
	var t: Dictionary = cur()
	var sz: Vector2 = t["size"]
	game.set_world(Rect2(Vector2.ZERO, sz), [])
	for r in t["walls"]:
		_add_barrier(r)
	next_cp.clear()
	lap.clear()
	held.clear()
	ai_idx.clear()
	drones.clear()
	mines.clear()
	_dodge.clear()
	_lane.clear()
	_used.clear()
	_tail.clear()
	_ramp_roll.clear()
	jumps.clear()
	drifts.clear()
	drafts.clear()
	roller_hits = 0
	clock = 0.0
	_my_place = 0
	boxes_on.clear()
	for b in t["boxes"]:
		boxes_on.append(kind != "tt")   # на время — без капсул: только трасса
	_load_best()
	var ids: Array = game.players.duplicate()
	for i in ids.size():
		var id: int = ids[(i + rnum) % ids.size()]
		next_cp[id] = 1
		lap[id] = 0
		held[id] = []
		ai_idx[id] = 1
		_grid[id] = i
		game.spawn_tank(id, _start_pos(i, ids.size()), 0.0)
	game.camera.zoom = Vector2(0.78, 0.78)
	_t0 = 0.0
	queue_redraw()


## Все стартуют с одной линии: раньше танки стояли в два ряда, и задний ряд почти не выигрывал.
func _start_pos(i: int, n: int) -> Vector2:
	var gap := minf(90.0, 280.0 / maxf(1.0, n - 1))
	return Vector2(START_X, START_Y + (i - (n - 1) / 2.0) * gap)


# ---------- Хост: чекпоинты, капсулы, дроны, мины ----------

func _physics_process(delta: float) -> void:
	if not on or game.mode != "duel":
		return
	if game.phase == game.Phase.FIGHT:
		clock += delta
		if kind == "tt":
			_record(delta)
	_check_ramps()
	_place_feedback(delta)
	# дроны летят у всех одинаково (за целью), попадание решает хост
	for k in drones.keys():
		var d: Dictionary = drones[k]
		var tg: Node2D = game.tanks.get(d["target"])
		if tg == null:
			drones.erase(k)
			continue
		var dir: Vector2 = (tg.position - d["pos"]).normalized()
		d["pos"] += dir * 720.0 * delta
		d["life"] -= delta
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if game.phase != game.Phase.FIGHT or game.round_over_sent:
		return
	_t0 += delta
	if game.autotest and int(_t0 / 10.0) != int((_t0 - delta) / 10.0):
		var dbg: Array = []
		for i in standing():
			var tk0: Node2D = game.tanks[i]
			dbg.append(tr("%d:л%d/чп%d/ai%d@(%d,%d)r%.1f v%d sp%.1f n%.1f %s") % [i, lap[i], next_cp[i], ai_idx.get(i, -1), tk0.position.x, tk0.position.y, tk0.rotation, tk0.get_real_velocity().length(), tk0.spin_left, tk0.nitro_left, str(held.get(i, []))])
		print("[racedbg] %s t=%d %s" % [cur()["name"], int(_t0), " ".join(dbg)])
	var c := cps()
	for id in game.tanks:
		var tk: Node2D = game.tanks[id]
		if tk.dead or not next_cp.has(id) or _finished.has(id):
			continue
		var n: int = next_cp[id]
		if tk.position.distance_to(cp_pos(n)) < REACH:
			if n == 0:
				lap[id] = int(lap[id]) + 1
				rpc_race_cp.rpc(id, 1, lap[id])
				if int(lap[id]) >= laps:
					if kind == "gp":
						_gp_finish(id)
						continue
					_host_finish(id)
					return
				if int(lap[id]) == laps - 1:
					var st := standing()
					_tail[id] = st.size() > 1 and st[-1] == id
			else:
				rpc_race_cp.rpc(id, (n + 1) % c.size(), lap[id])
		# капсулы
		var slots: int = 1 + int(tk.st.get("item_slots", 0))
		if held[id].size() < slots:
			var boxes: Array = cur()["boxes"]
			var pr: float = BOX_R * float(tk.st.get("pick_r", 1.0)) + tk.radius
			for bi in boxes.size():
				if boxes_on[bi] and tk.position.distance_to(boxes[bi]) < pr:
					rpc_box.rpc(bi, false)
					var it := _roll_item(id)
					var h: Array = held[id].duplicate()
					h.append(it)
					rpc_held.rpc(id, h)
					get_tree().create_timer(BOX_BACK).timeout.connect(func() -> void:
						if on and bi < boxes_on.size():
							rpc_box.rpc(bi, true))
					break
	for k in drones.keys():
		var d: Dictionary = drones[k]
		var tg: Node2D = game.tanks.get(d["target"])
		if d["life"] <= 0.0 or tg == null:
			rpc_drone_end.rpc(k, d["pos"])
		elif tg.position.distance_to(d["pos"]) < 34.0:
			rpc_drone_end.rpc(k, d["pos"])
			_host_stun(d["target"], 1.3, d["owner"])
	_host_rollers()
	if kind == "gp" and _first_t >= 0.0:
		var racing := next_cp.keys().filter(func(i): return game.tanks.has(i))
		if _finished.size() >= racing.size() or clock - _first_t > GP_WAIT:
			_host_gp_end()
			return
	for k in mines.keys():
		var m: Dictionary = mines[k]
		for id in game.tanks:
			if id == m["owner"] or game.tanks[id].dead or game.tanks[id].air_left > 0.0:
				continue
			if game.tanks[id].position.distance_to(m["pos"]) < MINE_R:
				if game.autotest:
					print("[racemine] подрыв %d" % id)
				rpc_mine_end.rpc(k, m["pos"])
				_host_stun(id, 1.3, m["owner"])
				break


func _roll_item(id: int) -> String:
	var st := standing()
	var n: int = maxi(1, st.size() - 1)
	var f: float = float(maxi(0, st.find(id))) / n   # 0 — лидер, 1 — последний
	f = minf(1.0, f + 0.3 * float(game.stats[id].get("item_luck", 0.0)))
	var w := {
		"nitro": 30.0 * (1.0 - f) + 10.0,
		"triple": 25.0 * f,
		"drone": 20.0 if f > 0.0 else 4.0,
		"emp": 25.0 * (1.0 - f) + 5.0,
		"pulse": 15.0,
		"shield": 20.0 * (1.0 - f) + 5.0,
		"storm": 22.0 * f * f,
		"warp": 18.0 * f if f > 0.6 else 0.0,
	}
	var total := 0.0
	for k in w:
		total += w[k]
	var r: float = game.rng.randf() * total
	for k in w:
		r -= w[k]
		if r <= 0.0:
			return k
	return "nitro"


@rpc("authority", "call_local", "reliable")
func rpc_box(bi: int, avail: bool) -> void:
	if bi < boxes_on.size():
		boxes_on[bi] = avail
		if not avail:
			game.spawn_fx(cur()["boxes"][bi], 30.0, Color(1, 0.9, 0.5), 0.3, false)
			Sfx.play("card_pick", cur()["boxes"][bi], -8.0)


@rpc("authority", "call_local", "reliable")
func rpc_held(id: int, items: Array) -> void:
	held[id] = items


## Нажатие «использовать предмет» у владельца танка.
func local_use(t: Node2D) -> void:
	if held.get(t.peer_id, []).is_empty():
		return
	rpc_use_item.rpc_id(1, t.peer_id)


@rpc("any_peer", "call_local", "reliable")
func rpc_use_item(id: int) -> void:
	if not multiplayer.is_server() or not on or game.phase != game.Phase.FIGHT:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	if sender != (1 if game.ai_driven(id) else id):
		return
	var h: Array = held.get(id, []).duplicate()
	if h.is_empty() or not game.tanks.has(id):
		return
	var it: String = h.pop_front()
	var t: Node2D = game.tanks[id]
	if it == "triple":
		h.push_front("nitro")
		h.push_front("nitro")
		it = "nitro"
	if game.autotest:
		_used[id] = _used.get(id, []) + [it]
	rpc_held.rpc(id, h)
	game.rpc_float.rpc(t.position + Vector2(0, -44), ITEMS[it][0], ITEMS[it][1])
	match it:
		"nitro":
			rpc_nitro.rpc(id, NITRO_T * float(t.st.get("nitro_k", 1.0)))
		"drone":
			var st := standing()
			var me: int = st.find(id)
			var target: int = st[me - 1] if me > 0 else (st[1] if st.size() > 1 else -1)
			if target != -1 and target != id:
				_counter += 1
				rpc_drone.rpc("D%d" % _counter, id, target, t.position)
		"emp":
			_counter += 1
			rpc_mine.rpc("E%d" % _counter, id, t.position - Vector2.RIGHT.rotated(t.rotation) * (t.radius + 26.0))
		"pulse":
			rpc_pulse_fx.rpc(t.position, 260.0, ITEMS[it][1])
			for oid in game.tanks:
				var o: Node2D = game.tanks[oid]
				if oid == id or o.dead or o.position.distance_to(t.position) > 260.0:
					continue
				game.rpc_status.rpc(oid, 0.0, 0.0, 0.0, (o.position - t.position).normalized() * 700.0)
				_host_stun(oid, 0.7, id)
		"shield":
			rpc_shield.rpc(id, 4.0)
		"storm":
			var st2 := standing()
			for k in st2.find(id):
				rpc_pulse_fx.rpc(game.tanks[st2[k]].position, 70.0, ITEMS[it][1])
				_host_stun(st2[k], 1.0, id)
		"warp":
			var n: int = next_cp.get(id, 1)
			var nxt: Vector2 = cp_pos(n)
			var after: Vector2 = cp_pos((n + 1) % cps().size())
			var pos := _free_spot(nxt)
			rpc_warp.rpc(id, pos, (after - pos).angle())
			ai_idx[id] = cps()[n]


## После оглушения танк недолго неуязвим (мигает кольцо): иначе две капсулы подряд держат на месте.
func _host_stun(id: int, dur: float, by: int) -> void:
	if not game.tanks.has(id):
		return
	var t: Node2D = game.tanks[id]
	if t.protect_left > 0.0:
		return
	if t.block_left > 0.0:
		game.rpc_float.rpc(t.position + Vector2(0, -40), "щит!", Color(0.6, 0.9, 1.0))
		return
	game.progress.give(by, "race_hit")
	rpc_stun.rpc(id, dur * (1.0 - float(t.st.get("stun_res", 0.0))))


@rpc("authority", "call_local", "reliable")
func rpc_stun(id: int, dur: float) -> void:
	if game.tanks.has(id):
		game.tanks[id].spin_left = dur
		game.tanks[id].protect_left = dur + STUN_SAFE
		game.tanks[id].nitro_left = 0.0
		game.spawn_fx(game.tanks[id].position, 40.0, Color(1, 0.9, 0.4), 0.3, false)
		Sfx.play("hit", game.tanks[id].position, -4.0)


@rpc("authority", "call_local", "reliable")
func rpc_nitro(id: int, dur: float) -> void:
	if game.tanks.has(id):
		game.tanks[id].nitro_left = dur
		Sfx.play("boost", game.tanks[id].position, -2.0)


@rpc("authority", "call_local", "reliable")
func rpc_shield(id: int, dur: float) -> void:
	if game.tanks.has(id):
		game.tanks[id].block_left = dur


@rpc("authority", "call_local", "reliable")
func rpc_warp(id: int, pos: Vector2, rot: float) -> void:
	if not game.tanks.has(id):
		return
	var t: Node2D = game.tanks[id]
	game.spawn_fx(t.position, 40.0, ITEMS["warp"][1], 0.35, false)
	t.position = pos
	t.rotation = rot
	t._target_pos = pos
	t._target_rot = rot
	t.trail = [pos]
	game.spawn_fx(pos, 50.0, ITEMS["warp"][1], 0.4, true)
	Sfx.play("level", pos, -4.0)


@rpc("authority", "call_local", "reliable")
func rpc_drone(dname: String, owner_id: int, target: int, pos: Vector2) -> void:
	drones[dname] = {"pos": pos, "owner": owner_id, "target": target, "life": 6.0}
	Sfx.play("shot_mortar", pos, -4.0)


@rpc("authority", "call_local", "reliable")
func rpc_drone_end(dname: String, pos: Vector2) -> void:
	drones.erase(dname)
	game.spawn_fx(pos, 36.0, ITEMS["drone"][1], 0.3, true)


@rpc("authority", "call_local", "reliable")
func rpc_mine(mname: String, owner_id: int, pos: Vector2) -> void:
	mines[mname] = {"pos": pos, "owner": owner_id}


@rpc("authority", "call_local", "reliable")
func rpc_mine_end(mname: String, pos: Vector2) -> void:
	mines.erase(mname)
	game.spawn_fx(pos, 70.0, ITEMS["emp"][1], 0.4, true)
	Sfx.play("boom", pos, -6.0)


@rpc("authority", "call_local", "reliable")
func rpc_pulse_fx(pos: Vector2, r: float, col: Color) -> void:
	game.spawn_fx(pos, r, col, 0.35, false)
	game.spawn_fx(pos, r * 0.5, Color(col, 0.4), 0.25, true)
	Sfx.play("boom", pos, -8.0)


@rpc("authority", "call_local", "reliable")
func rpc_race_cp(id: int, n: int, l: int) -> void:
	var new_lap: bool = l > int(lap.get(id, 0))
	next_cp[id] = n
	lap[id] = l
	if id == multiplayer.get_unique_id() and kind == "tt" and game.phase == game.Phase.FIGHT:
		_split()
	if id == multiplayer.get_unique_id():
		if new_lap and l < laps:
			game.flash_text(tr("Круг %d / %d") % [l + 1, laps] + (tr("  — последний!") if l + 1 == laps else ""), 1.0)
			Sfx.play("level", null, -6.0)
		elif not new_lap:
			Sfx.play("card_pick", null, -14.0)


func _host_finish(id: int) -> void:
	if game.autotest:
		var info: Array = []
		for i in standing():
			info.append(tr("%d:круг%d/чп%d") % [i, lap[i], next_cp[i]])
		var st := standing()
		for i in st.size():
			print("[racestat] ", JSON.stringify({"track": track, "place": i, "grid": _grid.get(st[i], -1), "cards": game.cards_taken.get(st[i], []), "used": _used.get(st[i], [])}))
		print(tr("[race] %s финиш %d за %.1f с  %s") % [cur()["name"], id, _t0, " ".join(info)])
		print("[racefun] %s jumps=%s drifts=%s drafts=%s rollers=%d" % [cur()["name"], jumps, drifts, drafts, roller_hits])
	if kind == "tt":
		_tt_finish()
	game.rpc_float.rpc(game.tanks[id].position + Vector2(0, -40), "ФИНИШ!", Color(1, 0.9, 0.3))
	if kind != "tt":   # заезд на время в одиночку не засчитывается как победа в гонке
		game.progress.give(id, "race_win")
	if _tail.get(id, false):
		game.progress.give(id, "race_tail")
	game._host_finish_round(int(game.teams[id]))


# ---------- Гран-при ----------

func gp_tracks() -> int:
	return maxi(1, game.rules.lim("tracks", 4))


## Хост: какая трасса в заезде rnum. В Гран-при — без повторов, пока трассы не кончатся.
func host_pick_track(rnum: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--race-track="):
			return int(a.substr(13)) % TRACKS.size()
	if kind == "tt":
		return clampi(game.tt_track, 0, TRACKS.size() - 1)
	if kind == "gp":
		if rnum == 1 or _gp_list.is_empty():
			_gp_list = range(TRACKS.size())
			_gp_list.shuffle()
		return _gp_list[(rnum - 1) % _gp_list.size()]
	var t: int = game.rng.randi_range(0, TRACKS.size() - 1)
	if t == track and rnum > 1:
		t = (t + 1) % TRACKS.size()   # та же трасса два раза подряд скучна
	return t


func _gp_finish(id: int) -> void:
	_finished.append(id)
	if _first_t < 0.0:
		_first_t = clock
	rpc_gp_finished.rpc(id, _finished.size())
	if game.autotest:
		print("[gp] финиш %d место %d за %.1f с" % [id, _finished.size(), clock])


@rpc("authority", "call_local", "reliable")
func rpc_gp_finished(id: int, place: int) -> void:
	var t: Node2D = game.tanks.get(id)
	if t == null:
		return
	game.spawn_fx(t.position, 50.0, Color(1, 0.9, 0.3), 0.4, true)
	# финишировавший больше не мешает остальным: проезжает сквозь них полупрозрачным
	t.modulate.a = 0.45
	t.collision_layer = 0
	t.collision_mask = 1
	var me := multiplayer.get_unique_id()
	if id == me:
		game.flash_text(tr("Финиш: %d-е место!") % place, 1.6)
		Sfx.play("victory" if place == 1 else "level", null, -4.0)
	elif place == 1:
		game.flash_text(tr("%s финишировал первым — у остальных %d с!") % [game._player_name(id), int(GP_WAIT)], 1.6)


func _host_gp_end() -> void:
	var order: Array = _finished.duplicate()
	for id in standing():
		if not order.has(id):
			order.append(id)
	var pts := gp_points.duplicate()
	for i in order.size():
		pts[order[i]] = int(pts.get(order[i], 0)) + (GP_POINTS[i] if i < GP_POINTS.size() else 0)
	if game.autotest:
		print("[gp] заезд %d/%d %s: %s очки %s" % [game.round_num, gp_tracks(), cur()["name"], order, pts])
	game.progress.give(order[0], "race_win")
	if _tail.get(order[0], false):
		game.progress.give(order[0], "race_tail")
	rpc_gp_result.rpc(order, pts)
	game._host_finish_round(int(game.teams[order[0]]))


@rpc("authority", "call_local", "reliable")
func rpc_gp_result(order: Array, pts: Dictionary) -> void:
	gp_last = order
	gp_points = pts
	_show_gp_table()


## Места в Гран-при: больше очков; поровну — кто выше в последнем заезде.
func gp_rank() -> Array:
	var ids: Array = gp_points.keys()
	ids.sort_custom(func(a, b):
		if int(gp_points[a]) != int(gp_points[b]):
			return int(gp_points[a]) > int(gp_points[b])
		return gp_last.find(a) < gp_last.find(b))
	return ids


func _show_gp_table() -> void:
	if _gp_panel == null:
		_gp_panel = PanelContainer.new()
		_gp_panel.add_theme_stylebox_override("panel", game.UiTheme.box(Color(game.UiTheme.BG, 0.92), Color("ffd84a"), 12, 2, 18, 14))
		_gp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_gp_label = Label.new()
		_gp_label.add_theme_font_size_override("font_size", 19)
		_gp_panel.add_child(_gp_label)
		game.hud.add_child(_gp_panel)
	var lines: Array = [tr("Гран-при · трасса %d из %d — %s") % [game.round_num, gp_tracks(), tr(cur()["name"])], ""]
	var rank := gp_rank()
	for i in rank.size():
		var id: int = rank[i]
		var got := gp_last.find(id)
		var add: int = GP_POINTS[got] if got >= 0 and got < GP_POINTS.size() else 0
		lines.append("%d.  %s   %d  (+%d)" % [i + 1, game._player_name(id), int(gp_points[id]), add])
	if game.round_num >= gp_tracks():
		lines.append("")
		lines.append(tr("Это был последний заезд — сейчас кубок!"))
	_gp_label.text = "\n".join(lines)
	_gp_panel.reset_size()
	var vp: Vector2 = game.get_viewport().get_visible_rect().size
	_gp_panel.position = Vector2((vp.x - _gp_panel.size.x) / 2.0, (vp.y - 210.0) / 2.0 + 40.0)   # под надписью, кто выиграл заезд (center_label)
	_gp_panel.visible = true


func hide_gp_table() -> void:
	if _gp_panel:
		_gp_panel.visible = false


## Итог Гран-при для окна конца матча: кубок и таблица.
func cup_text() -> String:
	var rank := gp_rank()
	var lines: Array = [tr("🏆 Кубок Гран-при: %s!") % game._player_name(rank[0]) if not rank.is_empty() else tr("Гран-при окончен")]
	var medals := ["🥇", "🥈", "🥉"]
	for i in rank.size():
		lines.append("%s %s — %d" % [medals[i] if i < 3 else "%d." % (i + 1), game._player_name(rank[i]), int(gp_points[rank[i]])])
	return "\n".join(lines)


func round_text(winner: int) -> String:
	if kind == "tt":
		return tt_result
	var who: Array = game.team_members(winner) if winner != -1 else []
	if who.is_empty():
		return ""
	return tr("Вы выиграли заезд!") if who[0] == multiplayer.get_unique_id() else tr("%s выигрывает заезд") % game._player_name(who[0])


# ---------- Заезд на время ----------

static func fmt_time(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]


## Подпись трассы: меняется трасса или управление — старые рекорд и призрак не подходят.
func track_sig(i: int) -> int:
	var t: Dictionary = TRACKS[i]
	return hash(var_to_str([t["walls"], t["wp"], t["cp"], t.get("ramps", []), t.get("rollers", []), t["pads"], t["mud"], t["ice"], TT_LAPS, PHYS_VER, SPEED_K]))


func best_key(i: int) -> String:
	return str(TRACKS[i]["name"])


func _load_best() -> void:
	best = {}
	ghost = PackedVector3Array()
	if kind != "tt":
		return
	var rec: Dictionary = Profile.race_best.get(best_key(track), {})
	if rec.is_empty() or int(rec.get("sig", 0)) != track_sig(track):
		if not rec.is_empty():
			Profile.race_best.erase(best_key(track))   # от старой версии трассы — выбрасываем
			Profile.save()
		return
	best = rec
	ghost = decode_ghost(str(rec.get("g", "")))


func _record(delta: float) -> void:
	_rec_t -= delta
	if _rec_t > 0.0:
		return
	_rec_t += GHOST_DT
	var t: Node2D = game.tanks.get(multiplayer.get_unique_id())
	if t == null or _rec.size() > 5 * 6000:   # не больше 10 минут
		return
	var b := PackedByteArray()
	b.resize(5)
	b.encode_s16(0, clampi(int(t.position.x), -32768, 32767))
	b.encode_s16(2, clampi(int(t.position.y), -32768, 32767))
	b.encode_u8(4, int(wrapf(t.rotation, 0.0, TAU) / TAU * 255.0) & 255)
	_rec.append_array(b)


static func decode_ghost(s: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	if s == "":
		return out
	var raw := Marshalls.base64_to_raw(s)
	if raw.size() < 8:
		return out
	var n := raw.decode_u32(0)
	if n == 0 or n > 5 * 6001:   # испорченный файл — не выделяем память вслепую
		return out
	var data := raw.slice(4).decompress(n, FileAccess.COMPRESSION_DEFLATE)
	if data.size() != n or n % 5 != 0:
		return out
	for i in range(0, n, 5):
		out.append(Vector3(data.decode_s16(i), data.decode_s16(i + 2), data.decode_u8(i + 4) / 255.0 * TAU))
	return out


static func encode_ghost(rec: PackedByteArray) -> String:
	var head := PackedByteArray()
	head.resize(4)
	head.encode_u32(0, rec.size())
	return Marshalls.raw_to_base64(head + rec.compress(FileAccess.COMPRESSION_DEFLATE))


func ghost_at(t: float) -> Vector3:
	if ghost.is_empty():
		return Vector3.INF
	var f := t / GHOST_DT
	var i := int(f)
	if i >= ghost.size() - 1:
		return ghost[ghost.size() - 1]
	var a := ghost[i]
	var b := ghost[i + 1]
	var k := f - i
	return Vector3(lerpf(a.x, b.x, k), lerpf(a.y, b.y, k), lerp_angle(a.z, b.z, k))


func _split() -> void:
	_splits.append(clock)
	var bs: Array = best.get("s", [])
	var i := _splits.size() - 1
	var t: Node2D = game.tanks.get(multiplayer.get_unique_id())
	if i < bs.size() and t != null:
		var d: float = clock - float(bs[i])
		game.rpc_float(t.position + Vector2(0, -56), ("%+.1f с" % d), Color(0.55, 1.0, 0.55) if d <= 0.0 else Color(1.0, 0.55, 0.5))


func _tt_finish() -> void:
	var t := clock
	var old: float = float(best.get("t", 0.0))
	if old <= 0.0 or t < old:
		var rec := {"t": snappedf(t, 0.01), "s": _splits.map(func(x): return snappedf(x, 0.01)), "sig": track_sig(track), "g": encode_ghost(_rec), "v": PHYS_VER}
		Profile.race_best[best_key(track)] = rec
		Profile.save()
		tt_result = (tr("Новый рекорд: %s!") % fmt_time(t)) + ("" if old <= 0.0 else tr("\nбыстрее на %.1f с") % (old - t))
		Sfx.play("victory", null, -4.0)
	else:
		tt_result = tr("%s — рекорд %s (+%.1f с)\nЕщё попытка через пару секунд") % [fmt_time(t), fmt_time(old), t - old]
	if game.autotest:
		print("[tt] %s %s ghost=%d байт рекорд=%s" % [cur()["name"], fmt_time(t), _rec.size(), str(Profile.race_best.get(best_key(track), {}).get("t", 0))])
		_tt_runs += 1
		if _tt_runs >= 2:
			game.get_tree().create_timer(1.0).timeout.connect(game._autotest_end)


func ramps() -> Array:
	return cur().get("ramps", [])


func rollers() -> Array:
	return cur().get("rollers", [])


func roller_pos(i: int, at: float = -1.0) -> Vector2:
	var r: Array = rollers()[i]
	var tt := clock if at < 0.0 else at
	return (r[0] as Vector2).lerp(r[1], 0.5 - 0.5 * cos(TAU * tt / float(r[2]) + float(r[3])))


## Прыжки считает каждый у себя для всех танков: чужой танк в воздухе тоже должен выглядеть летящим.
func _check_ramps() -> void:
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead or t.air_left > 0.0:
			continue
		var v: Vector2 = t.get_real_velocity() if t.is_local() else t._target_vel
		for ri in ramps().size():
			var rp: Array = ramps()[ri]
			if not (rp[0] as Rect2).has_point(t.position):
				continue
			var dir := Vector2.RIGHT.rotated(float(rp[1]))
			if v.dot(dir) < RAMP_MIN:
				continue
			var air: float = float(rp[3]) if rp.size() > 3 else AIR_T
			t.start_air(air, dir * maxf(v.dot(dir), 150.0) * RAMP_KICK)
			if t.is_local() and game.ai_driven(id) and int(rp[2]) >= 0:
				ai_idx[id] = (int(rp[2]) + 1) % wps().size()   # бот срезал: точку объезда пропускаем
			if game.autotest:
				jumps[id] = int(jumps.get(id, 0)) + 1
			break


func _host_rollers() -> void:
	for ri in rollers().size():
		var p := roller_pos(ri)
		var r: Array = rollers()[ri]
		var along: Vector2 = ((r[1] as Vector2) - (r[0] as Vector2)).normalized()
		for id in game.tanks:
			var t: Node2D = game.tanks[id]
			if t.dead or t.air_left > 0.0 or t.protect_left > 0.0:
				continue
			if t.position.distance_to(p) < ROLLER_R + t.radius:
				var side: Vector2 = along if (t.position - p).dot(along) >= 0.0 else -along
				game.rpc_status.rpc(id, 0.0, 0.0, 0.0, side * 600.0)
				_host_stun(id, 1.0, 0)
				if game.autotest:
					roller_hits += 1
					print("[raceroll] валун сбил %d" % id)


## Обогнали — короткая надпись у своего танка; потеряли место — тоже (тихо).
func _place_feedback(delta: float) -> void:
	_place_t -= delta
	if _place_t > 0.0 or game.phase != game.Phase.FIGHT:
		return
	_place_t = 0.4
	var me := multiplayer.get_unique_id()
	var t: Node2D = game.tanks.get(me)
	if t == null or t.dead:
		return
	var pl := standing().find(me) + 1
	if pl <= 0:
		return
	if _my_place > 0 and pl != _my_place and clock > 3.0:
		var up := pl < _my_place
		game.rpc_float(t.position + Vector2(0, -56), (tr("▲ %d-е место!") if up else tr("▼ %d-е место")) % pl, Color(0.55, 1.0, 0.55) if up else Color(1.0, 0.6, 0.5))
		if up:
			Sfx.play("card_pick", null, -10.0)
	_my_place = pl


## Место в заезде: круги, чекпоинты, расстояние до следующего.
func standing() -> Array:
	var c := cps()
	var ids: Array = next_cp.keys().filter(func(i): return game.tanks.has(i))
	var score := {}
	for id in ids:
		var n: int = next_cp[id]
		var done := int(lap[id]) * c.size() + (n - 1 if n > 0 else c.size() - 1)
		score[id] = done * 10000.0 - game.tanks[id].position.distance_to(cp_pos(n))
	ids.sort_custom(func(a, b): return score[a] > score[b])
	return ids


func host_on_death(_id: int) -> void:
	pass  # в гонке урона нет


func _free_spot(p: Vector2) -> Vector2:
	for k in 8:
		var cand := p + Vector2.RIGHT.rotated(k * TAU / 8.0) * (0.0 if k == 0 else 60.0)
		var ok := true
		for id in game.tanks:
			if not game.tanks[id].dead and game.tanks[id].position.distance_to(cand) < 50.0:
				ok = false
		if ok:
			return cand
	return p


## Покрытие под танком: mud / ice / pad / "".
func surface_at(p: Vector2) -> String:
	var t: Dictionary = cur()
	for pd in t["pads"]:
		if (pd[0] as Rect2).has_point(p):
			return "pad"
	for r in t["mud"]:
		if r.has_point(p):
			return "mud"
	for r in t["ice"]:
		if r.has_point(p):
			return "ice"
	return ""


## Ограждение трассы: только столкновение, рисуем сами (газон с бордюром).
func _add_barrier(r: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = r.get_center()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	cs.shape = shape
	body.add_child(cs)
	game.wall_layer.add_child(body)


# ---------- Боты ----------

## Куда ехать боту.
func ai_target(id: int, from: Vector2) -> Vector2:
	var w := wps()
	var i: int = ai_idx.get(id, 1) % w.size()
	if from.distance_to(w[i]) < REACH * 0.8:
		i = (i + 1) % w.size()
		ai_idx[id] = i
	var ramp := _ramp_ahead(id, from, i)
	if ramp != Vector2.INF:
		return ramp
	var p: Vector2 = _lane_point(id, i)
	var box := _box_ahead(id, from, p)
	if box != Vector2.INF:
		return box
	if not _open_way(from, p, BOT_R):
		p = w[i]
	if not _open_way(from, p, BOT_R):
		# сбился с пути (объезд, толчок, ЭМИ), и впереди ограждение: возвращаемся на трассу к самой дальней видимой точке
		var prev: Vector2 = w[(i - 1 + w.size()) % w.size()]
		for k in range(1, 11):
			var q := p.lerp(prev, k / 10.0)
			if _open_way(from, q, BOT_R):
				return q
	if from.distance_to(p) < REACH * 1.4:
		p += (w[(i + 1) % w.size()] - p).normalized() * 50.0  # заранее доворачиваем к следующей точке
	return p


## Трамплин-срезка перед точкой объезда: бот по случаю (по сложности) едет на него вместо объезда.
func _ramp_ahead(id: int, from: Vector2, i: int) -> Vector2:
	for ri in ramps().size():
		var rp: Array = ramps()[ri]
		if int(rp[2]) != i:
			continue
		var dir := Vector2.RIGHT.rotated(float(rp[1]))
		var r: Rect2 = rp[0]
		var entry: Vector2 = r.get_center() - dir * (r.size.x * 0.5 + 10.0)
		var d := from.distance_to(entry)
		if d > 520.0 or (r.get_center() - from).dot(dir) < 0.0:
			continue
		var key := "%d:%d" % [ri, int(lap.get(id, 0))]
		if not _ramp_roll.has(id):
			_ramp_roll[id] = {}
		if not _ramp_roll[id].has(key):
			_ramp_roll[id][key] = randf() < RAMP_TAKE[clampi(game.bot_skill, 0, 2)]
		if not _ramp_roll[id][key] or not _open_way(from, entry, BOT_R):
			continue
		# подъезжаем к началу трамплина, а уже рядом — целимся вдоль стрелки, чтобы взлететь
		return entry + dir * 200.0 if d < 90.0 or (from - entry).dot(dir) > -20.0 else entry
	return Vector2.INF


## Валун скоро пересечёт путь: заметит ли бот (по случаю, как мины) — тогда притормаживает.
func ai_roller_brake(t: Node2D) -> bool:
	var fwd := Vector2.RIGHT.rotated(t.rotation)
	for ri in rollers().size():
		var r: Array = rollers()[ri]
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		# точка, где путь бота пересекает линию валуна
		var ahead := 0.0
		var hit := false
		for k in range(1, 9):
			ahead = k * 30.0
			var q: Vector2 = t.position + fwd * ahead
			if Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) < 30.0:
				hit = true
				break
		if not hit:
			continue
		var cross: Vector2 = t.position + fwd * ahead
		var eta := ahead / maxf(60.0, t.get_real_velocity().length())
		if roller_pos(ri, clock + eta).distance_to(cross) > ROLLER_R + t.radius + 40.0:
			continue
		var key := "R%d:%d" % [ri, int((clock + float(r[3]) * float(r[2]) / TAU) / float(r[2]) * 2.0)]
		if not _dodge.has(t.peer_id):
			_dodge[t.peer_id] = {}
		if not _dodge[t.peer_id].has(key):
			_dodge[t.peer_id][key] = 1 if randf() < MINE_DODGE[clampi(game.bot_skill, 0, 2)] else 0
		if _dodge[t.peer_id][key] == 1:
			return true
	return false


## У каждого бота своя полоса: по одной линии все ехали паровозиком, и капсулы доставались только первому.
func _lane_point(id: int, i: int) -> Vector2:
	var known: Array = _lane.get(id, [])
	if not known.is_empty() and known[0] == i:
		return known[1]
	var w := wps()
	var c: Vector2 = w[i]
	var prev: Vector2 = w[(i - 1 + w.size()) % w.size()]
	var next: Vector2 = w[(i + 1) % w.size()]
	var side := (next - prev).normalized().orthogonal()
	var taken: Array = []
	for o in _lane:
		if o != id and _lane[o][0] == i:
			taken.append(_lane[o][1])
	var free: Array = []
	for off in LANES:
		var q: Vector2 = c + side * off
		if _room_at(q, 22.0, "") and _open_way(prev, q, BOT_R) and _open_way(q, next, BOT_R) \
				and not taken.any(func(p): return p.distance_to(q) < 40.0):
			free.append(q)
	var got: Vector2 = free[randi() % free.size()] if not free.is_empty() else c
	_lane[id] = [i, got]
	return got


## Капсула по пути, если есть куда положить предмет и никто из ботов не едет к ней ближе.
func _box_ahead(id: int, from: Vector2, goal: Vector2) -> Vector2:
	var t: Node2D = game.tanks.get(id)
	if t == null or held.get(id, []).size() >= 1 + int(t.st.get("item_slots", 0)):
		return Vector2.INF
	var dir := (goal - from).normalized()
	var boxes: Array = cur()["boxes"]
	var best := Vector2.INF
	var bd := BOX_SEE
	for bi in mini(boxes.size(), boxes_on.size()):
		var b: Vector2 = boxes[bi]
		var d := from.distance_to(b)
		if not boxes_on[bi] or d >= bd or (b - from).normalized().dot(dir) < 0.8 or not _open_way(from, b, BOT_R):
			continue
		if game.tanks.values().any(func(o): return o != t and not o.dead and held.get(o.peer_id, []).is_empty() and o.position.distance_to(b) < d):
			continue
		bd = d
		best = b
	return best


## Впереди вплотную едет другой танк: берём в сторону, где есть место.
func ai_pass(t: Node2D, goal: Vector2) -> Vector2:
	var dir := (goal - t.position).normalized()
	for oid in game.tanks:
		var o: Node2D = game.tanks[oid]
		if o == t or o.dead:
			continue
		var rel: Vector2 = o.position - t.position
		var ahead := rel.dot(dir)
		if ahead < 0.0 or ahead > PASS_SEE or absf(rel.cross(dir)) > t.radius + o.radius + 4.0:
			continue
		var n := dir.orthogonal()
		var near := 1.0 if (t.position - o.position).dot(n) > 0.0 else -1.0
		for s in [near, -near]:
			var via: Vector2 = o.position + n * s * (t.radius + o.radius + 26.0)
			if _room_at(via, t.radius, "") and _open_way(t.position, via, t.radius):
				return via + dir * 40.0
	return goal


## Точка, через которую бот объедет ближайшую замеченную мину на пути к goal. Мин на пути нет — сама goal.
func ai_avoid(t: Node2D, goal: Vector2) -> Vector2:
	var to := goal - t.position
	var dir := to.normalized()
	var best := goal
	var near := INF
	for k in mines:
		var m: Dictionary = mines[k]
		var rel: Vector2 = m["pos"] - t.position
		var ahead := rel.dot(dir)
		if m["owner"] == t.peer_id or ahead < 0.0 or ahead > minf(MINE_SEE, to.length() + MINE_R) or ahead > near:
			continue
		if absf(rel.cross(dir)) > MINE_R + MINE_GAP:
			continue
		var side := _dodge_side(t, k, m["pos"], dir, goal)
		if side != 0:
			near = ahead
			best = _mine_side(m["pos"], dir, side)
	return best


func _mine_side(p: Vector2, dir: Vector2, side: int) -> Vector2:
	return p + dir.orthogonal() * side * (MINE_R + MINE_GAP + 6.0)


## Сторона объезда. Бросок и выбор стороны — один раз на мину, иначе бот передумывал бы каждый кадр.
func _dodge_side(t: Node2D, key: String, p: Vector2, dir: Vector2, goal: Vector2) -> int:
	if not _dodge.has(t.peer_id):
		_dodge[t.peer_id] = {}
	var known: Dictionary = _dodge[t.peer_id]
	if not known.has(key):
		var side := 0
		if randf() < MINE_DODGE[clampi(game.bot_skill, 0, 2)]:
			var near := 1 if (t.position - p).dot(dir.orthogonal()) >= 0.0 else -1
			for s in [near, -near]:
				var via := _mine_side(p, dir, s)
				if _room_at(via, t.radius, key) and _open_way(t.position, via, t.radius) and _open_way(via, goal, t.radius):
					side = s
					break
		known[key] = side
	return known[key]


## Помещается ли танк в этой точке: не в ограждении, не за краем и не на другой мине.
func _room_at(p: Vector2, r: float, but: String) -> bool:
	if not Rect2(Vector2.ZERO, cur()["size"]).grow(-game.WALL - r - 4.0).has_point(p):
		return false
	for w in cur()["walls"]:
		if w.grow(r + 4.0).has_point(p):
			return false
	for k in mines:
		if k != but and mines[k]["pos"].distance_to(p) < MINE_R + 6.0:
			return false
	return true


## Нет ли ограждений между точками: иначе объезд уводит за стену, и бот упирается в неё по пути к цели.
func _open_way(a: Vector2, b: Vector2, r: float) -> bool:
	var n := maxi(1, int(a.distance_to(b) / 25.0))
	for i in range(1, n):   # сами точки не проверяем: танк и путь могут идти впритирку к стене
		for w in cur()["walls"]:
			if w.grow(r).has_point(a.lerp(b, float(i) / n)):
				return false
	return true


## Бот упёрся, пока объезжал: эти мины больше не объезжает, иначе застрянет.
func ai_give_up(id: int) -> void:
	for k in _dodge.get(id, {}):
		_dodge[id][k] = 0


## Бот решает, применить ли предмет.
func ai_use(t: Node2D, goal: Vector2) -> bool:
	var h: Array = held.get(t.peer_id, [])
	if h.is_empty() or randf() > 0.05:
		return false
	match str(h[0]):
		"nitro", "triple":
			return absf(wrapf((goal - t.position).angle() - t.rotation, -PI, PI)) < 0.2 and surface_at(t.position) != "ice"
		"pulse":
			for oid in game.tanks:
				if oid != t.peer_id and game.tanks[oid].position.distance_to(t.position) < 220.0:
					return true
			return randf() < 0.08
		"emp":
			for oid in game.tanks:
				var o: Node2D = game.tanks[oid]
				if oid != t.peer_id and o.position.distance_to(t.position) < 400.0 and Vector2.RIGHT.rotated(t.rotation).dot(o.position - t.position) < 0.0:
					return true
			return randf() < 0.1
		"shield":
			for k in drones:
				if drones[k]["target"] == t.peer_id:
					return true
			return randf() < 0.1
	return true


# ---------- Отрисовка и интерфейс ----------

func hud_text() -> String:
	var me := multiplayer.get_unique_id()
	var st: Array = standing()
	var place := st.find(me) + 1
	var parts: Array = []
	for t in game.team_ids():
		parts.append("%s %d" % [game._team_name(t), int(game.wins.get(t, 0))])
	var lp := mini(int(lap.get(me, 0)) + 1, laps)
	if kind == "tt":
		var rec := tr("рекорд %s") % fmt_time(float(best["t"])) if not best.is_empty() else tr("рекорда пока нет")
		return tr("На время · %s · круг %d/%d · %s · %s") % [tr(cur()["name"]), lp, laps, fmt_time(clock), rec]
	if kind == "gp":
		return tr("Гран-при · трасса %d/%d · %s · круг %d/%d · место %d/%d · очки: %d") % [game.round_num, gp_tracks(), tr(cur()["name"]), lp, laps, place, st.size(), int(gp_points.get(me, 0))]
	var head: String = tr("%s · круг %d/%d · место %d/%d") % [cur()["name"], lp, laps, place, st.size()] if place > 0 else cur()["name"]
	return head + "     победы: " + ", ".join(parts) + game.goal_short()


## Подпись к предмету, который сработает следующим.
func item_text() -> String:
	var h: Array = held.get(multiplayer.get_unique_id(), [])
	var t: Node2D = game.tanks.get(multiplayer.get_unique_id())
	if t != null and t.drifting:
		return tr("Занос: %s") % ["…", "●○○", "●●○", "●●●"][t.drift_level()]
	if kind == "tt":
		return game.ControlsScript.kt("Shift в повороте — занос, заносы дают ускорение")
	if h.is_empty():
		return game.ControlsScript.kt("Нет предмета · Shift в повороте — занос")
	return game.ControlsScript.kt("ЛКМ / E — %s") % tr(ITEMS[h[0]][0])


func _process(_delta: float) -> void:
	if on:
		queue_redraw()


func _curb(ci: Node2D, r: Rect2) -> void:
	var k := 0
	var step := 28.0
	var x := r.position.x
	while x < r.end.x:
		var wdt := minf(step, r.end.x - x)
		var c := Art.tone("d8443a") if k % 2 == 0 else Art.tone("f2f2f2")
		ci.draw_rect(Rect2(x, r.position.y, wdt, 9), c)
		ci.draw_rect(Rect2(x, r.end.y - 9, wdt, 9), c)
		x += step
		k += 1
	k = 0
	var y := r.position.y
	while y < r.end.y:
		var hgt := minf(step, r.end.y - y)
		var c2 := Art.tone("d8443a") if k % 2 == 0 else Art.tone("f2f2f2")
		ci.draw_rect(Rect2(r.position.x, y, 9, hgt), c2)
		ci.draw_rect(Rect2(r.end.x - 9, y, 9, hgt), c2)
		y += step
		k += 1


## Газон внутри трассы: полосы покоса, деревья, покрышки по углам, трибуна со зрителями — чтобы не было пустого зелёного поля.
func _infield(ci: Node2D, r: Rect2) -> void:
	var inner := r.grow(-24)
	var stripe := 90.0
	var k := 0
	var x := inner.position.x
	while x < inner.end.x:
		if k % 2 == 0:
			ci.draw_rect(Rect2(x, inner.position.y, minf(stripe, inner.end.x - x), inner.size.y), Art.tone("427a45"))
		x += stripe
		k += 1
	# трибуна у верхнего края
	var stand := Rect2(inner.position.x + inner.size.x * 0.2, inner.position.y + 20, inner.size.x * 0.6, 70)
	ci.draw_rect(stand, Art.tone("5a5f6b"))
	for row in 3:
		ci.draw_rect(Rect2(stand.position.x, stand.position.y + row * 23, stand.size.x, 3), Art.tone("3e424b"))
	var rr := RandomNumberGenerator.new()
	rr.seed = int(r.position.x * 13 + r.position.y * 7)
	# покрышки по углам
	for c in [inner.position + Vector2(30, 30), Vector2(inner.end.x - 30, inner.position.y + 30), inner.end - Vector2(30, 30), Vector2(inner.position.x + 30, inner.end.y - 30)]:
		for j in 3:
			var tp: Vector2 = c + Vector2(j * 18 - 18, 0)
			Art.draw_dot(ci, tp, 10.0, Art.tone("1d1f24"))
			Art.draw_dot(ci, tp, 4.0, Art.tone("3a3d44"))
	# деревья
	for i in int(inner.get_area() / 90000.0):
		var tp2 := Vector2(rr.randf_range(inner.position.x + 60, inner.end.x - 60), rr.randf_range(inner.position.y + 130, inner.end.y - 60))
		Art.draw_dot(ci, tp2 + Vector2(6, 8), 26.0, Color(0, 0, 0, 0.2))
		Art.draw_dot(ci, tp2, 26.0, Art.tone("2d6a34"))
		Art.draw_dot(ci, tp2 + Vector2(-7, -7), 14.0, Art.tone("3f8a45"))


## Зрители на трибуне прыгают, поэтому рисуются каждый кадр — но только когда их видно.
func _crowd(r: Rect2) -> void:
	var inner := r.grow(-24)
	var stand := Rect2(inner.position.x + inner.size.x * 0.2, inner.position.y + 20, inner.size.x * 0.6, 70)
	if not (game.view as Rect2).intersects(stand):
		return
	var rr := RandomNumberGenerator.new()
	rr.seed = int(r.position.x * 13 + r.position.y * 7)
	var now := Time.get_ticks_msec() / 1000.0
	var cx := stand.position.x + 8.0
	while cx < stand.end.x - 8.0:
		for row in 3:
			var jump := maxf(0.0, sin(now * 6.0 + cx * 0.05 + row)) * 3.0
			var p := Vector2(cx + rr.randf_range(-3, 3), stand.position.y + 12 + row * 23 - jump)
			Art.draw_dot(self, p, 5.0, CROWD[rr.randi() % CROWD.size()])
		cx += 14.0


const CROWD := [Color("ff6b6b"), Color("ffd84a"), Color("5ec8ff"), Color("f2f2f2"), Color("a3ff6b"), Color("ff8a3d")]

var _ground: Node2D      # неподвижная часть трассы: рисуется один раз, а не каждый кадр
var _ground_key := []


func _make_ground() -> void:
	_ground = Node2D.new()
	_ground.show_behind_parent = true
	_ground.draw.connect(_draw_track)
	add_child(_ground)


## Перерисовать неподвижное, только если сменились трасса или вид игры.
func _refresh_ground() -> void:
	var key := [on and game.mode == "duel", track, kind, Art.style]
	if key != _ground_key:
		_ground_key = key
		_ground.queue_redraw()


func _draw_track() -> void:
	if not on or game.mode != "duel":
		return
	var ci := _ground
	var t: Dictionary = cur()
	var w := wps()
	var sz: Vector2 = t["size"]
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Art.tone("3a3d44"))
	# покрытия
	for r in t["mud"]:
		ci.draw_rect(r, Art.tone("6b4a2b"))
		var rr := RandomNumberGenerator.new()
		rr.seed = int(r.position.x * 7 + r.position.y)
		for i in int(r.get_area() / 1800.0):
			Art.draw_dot(ci, r.position + Vector2(rr.randf() * r.size.x, rr.randf() * r.size.y), rr.randf_range(4, 10), Art.tone("543820"))
	for r in t["ice"]:
		ci.draw_rect(r, Art.tone("a9d8ee"))
		for i in int(r.size.x / 70.0):
			var x0: float = r.position.x + 20 + i * 70
			ci.draw_line(Vector2(x0, r.position.y + 10), Vector2(x0 + 40, r.position.y + r.size.y * 0.4), Color(1, 1, 1, 0.5), 2.0)
	for pd in t["pads"]:
		ci.draw_rect(pd[0], Art.tone("2a2f3a"))
	# газон внутри ограждений
	for r in t["walls"]:
		ci.draw_rect(r, Art.tone("2f5a33"))
		if r.size.x > 40 and r.size.y > 40:
			ci.draw_rect(r.grow(-9), Art.tone("3c6e3f"))
		if r.get_area() > 100000.0:
			_infield(ci, r)
		_curb(ci, r)
	# пунктир по середине трассы
	for i in w.size():
		var a2: Vector2 = w[i]
		var b2: Vector2 = w[(i + 1) % w.size()]
		var segs := int(a2.distance_to(b2) / 60.0)
		for j in segs:
			if j % 2 == 0:
				ci.draw_line(a2.lerp(b2, float(j) / segs), a2.lerp(b2, float(j + 1) / segs), Color(1, 1, 1, 0.1), 4.0)
	# линия старта/финиша
	var f: Vector2 = cp_pos(0)
	for i in 20:
		for j in 2:
			var c := Color(0.95, 0.95, 0.95, 0.8) if (i + j) % 2 == 0 else Color(0.08, 0.08, 0.1, 0.8)
			ci.draw_rect(Rect2(f.x - 20 + j * 20, 20 + i * 20, 20, 20), c)
	# трамплины: светлая плита со стрелками
	for rp in ramps():
		var rr2: Rect2 = rp[0]
		var rd := Vector2.RIGHT.rotated(float(rp[1]))
		var c0 := rr2.get_center()
		var hw := rr2.size.length() * 0.36
		var o2 := rd.orthogonal() * hw
		var plate := PackedVector2Array([c0 - rd * hw + o2, c0 + rd * hw + o2, c0 + rd * hw - o2, c0 - rd * hw - o2])
		ci.draw_colored_polygon(plate, Art.tone("6f7685"))
		ci.draw_colored_polygon(PackedVector2Array([c0 + rd * hw * 0.55 + o2, c0 + rd * hw + o2, c0 + rd * hw - o2, c0 + rd * hw * 0.55 - o2]), Art.tone("9aa3b5"))
		plate.append(plate[0])
		ci.draw_polyline(plate, Art.tone("ffd84a"), 3.0)
		for j in 2:
			var cc2: Vector2 = c0 + rd * (-14.0 + 22.0 * j)
			ci.draw_polyline(PackedVector2Array([cc2 - rd * 8 + rd.orthogonal() * 14, cc2 + rd * 8, cc2 - rd * 8 - rd.orthogonal() * 14]), Color(1, 1, 1, 0.85), 4.0)
	# колеи валунов
	for r3 in rollers():
		ci.draw_line(r3[0], r3[1], Color(0, 0, 0, 0.25), ROLLER_R * 2.0)


func _draw() -> void:
	_refresh_ground()
	if not on or game.mode != "duel":
		return
	var t: Dictionary = cur()
	var now := Time.get_ticks_msec() / 1000.0
	for pd in t["pads"]:
		var pr: Rect2 = pd[0]
		var dir := Vector2.RIGHT.rotated(float(pd[1]))
		var ph := fmod(now * 2.0, 1.0)
		for j in 3:
			var cc: Vector2 = pr.get_center() + dir * (-30.0 + 30.0 * j)
			var a := (0.35 + 0.65 * absf(sin((ph + j * 0.33) * PI)))
			var o := dir.orthogonal() * 22.0
			draw_polyline(PackedVector2Array([cc - dir * 10 + o, cc + dir * 12, cc - dir * 10 - o]), Color(1.0, 0.8, 0.2, a), 6.0)
	for r in t["walls"]:
		if r.get_area() > 100000.0:
			_crowd(r)
	# катящиеся валуны с шипами
	for ri in rollers().size():
		var r3: Array = rollers()[ri]
		var rpp := roller_pos(ri)
		var ang := (rpp - (r3[0] as Vector2)).length() / ROLLER_R
		draw_circle(rpp + Vector2(5, 7), ROLLER_R, Color(0, 0, 0, 0.35))
		for k in 8:
			var sd := Vector2.RIGHT.rotated(ang + k * TAU / 8.0)
			draw_colored_polygon(PackedVector2Array([rpp + sd * (ROLLER_R + 8.0), rpp + sd.rotated(0.3) * ROLLER_R * 0.8, rpp + sd.rotated(-0.3) * ROLLER_R * 0.8]), Art.tone("4a4038"))
		draw_circle(rpp, ROLLER_R, Art.tone("8a7560"))
		draw_arc(rpp, ROLLER_R, 0, TAU, 24, Art.tone("3a3028"), 3.0)
		draw_line(rpp - Vector2.RIGHT.rotated(ang) * ROLLER_R * 0.8, rpp + Vector2.RIGHT.rotated(ang) * ROLLER_R * 0.8, Art.tone("5e4e3e"), 4.0)
	# капсулы
	var boxes: Array = t["boxes"]
	for bi in boxes.size():
		if bi < boxes_on.size() and boxes_on[bi]:
			var p: Vector2 = boxes[bi]
			var rot := now * 1.5 + bi
			var hexp := PackedVector2Array()
			for k in 6:
				hexp.append(p + Vector2.RIGHT.rotated(rot + k * TAU / 6.0) * 20.0)
			var hue := fmod(now * 0.2 + bi * 0.13, 1.0)
			draw_colored_polygon(hexp, Color.from_hsv(hue, 0.55, 1.0, 0.85))
			hexp.append(hexp[0])
			draw_polyline(hexp, Color.WHITE, 2.5)
			draw_circle(p, 6.0, Color.WHITE)
	# мины и дроны
	for k in mines:
		var mp: Vector2 = mines[k]["pos"]
		draw_circle(mp, 14.0, Color(0.25, 0.15, 0.35))
		draw_arc(mp, 14.0, 0, TAU, 20, ITEMS["emp"][1], 3.0)
		if fmod(now, 0.6) < 0.3:
			draw_circle(mp, 5.0, Color(1, 0.4, 0.9))
	for k in drones:
		var dp: Vector2 = drones[k]["pos"]
		var tg: Node2D = game.tanks.get(drones[k]["target"])
		var dd := Vector2.RIGHT if tg == null else (tg.position - dp).normalized()
		draw_colored_polygon(PackedVector2Array([dp + dd * 16, dp + dd.orthogonal() * 10 - dd * 8, dp - dd.orthogonal() * 10 - dd * 8]), ITEMS["drone"][1])
		draw_circle(dp - dd * 10, 4.0, Color(1, 1, 1, 0.7))
	# призрак лучшего заезда (заезд на время)
	if kind == "tt" and not ghost.is_empty():
		var g := ghost_at(clock)
		if g != Vector3.INF:
			game.TankScript.draw_hull(self, Color(0.75, 0.9, 1.0, 0.35), "plain", "", 0.0, 5.0, {}, Transform2D(g.z, Vector2(g.x, g.y)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_string(ThemeDB.fallback_font, Vector2(g.x - 40, g.y - 34), tr("рекорд"), HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color(0.8, 0.95, 1.0, 0.6))
	# чекпоинты: следующий для меня — ярко
	var me := multiplayer.get_unique_id()
	var mine: int = next_cp.get(me, -1)
	for i in cps().size():
		if i == 0:
			continue
		var col := Color(1, 1, 1, 0.08)
		if i == mine:
			col = Color(1.0, 0.85, 0.3, 0.55)
		draw_arc(cp_pos(i), REACH * 0.55, 0, TAU, 32, col, 4.0 if i == mine else 2.0)
	if mine >= 0 and game.tanks.has(me) and not game.tanks[me].dead:
		var tp: Vector2 = game.tanks[me].position
		var d: Vector2 = (cp_pos(mine) - tp)
		if d.length() > 140.0:
			var dir2 := d.normalized()
			var a3 := tp + dir2 * 62.0
			draw_colored_polygon(PackedVector2Array([a3 + dir2 * 16.0, a3 + dir2.orthogonal() * 9.0, a3 - dir2.orthogonal() * 9.0]), Color(1.0, 0.85, 0.3, 0.85))
