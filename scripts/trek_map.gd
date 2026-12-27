extends RefCounted
## «Поход»: из чего состоит карта с развилками. Здесь только данные и генерация, без сети и экрана.
##
## Акт — ROWS рядов остановок и босс. Остановка: {"k": вид, "v": какой бой или босс, "to": [номера в следующем ряду]}.
## Первый ряд — всегда бои, последний перед боссом — передышка. После передышки в середине акта всегда бой,
## поэтому обойти все бои и прийти к боссу без карточек нельзя.

const ROWS := 5

## Виды остановок: [название, подсказка, картинка, цвет].
const KINDS := {
	"fight": ["Бой", "", "trek_fight", Color("e8a04a")],
	"elite": ["Элита", "Сильный отряд с командиром. Две карточки и вдвое больше запчастей.", "trek_elite", Color("e0525a")],
	"chest": ["Сундук", "Без боя: возьмите одну вещь из трёх.", "trek_chest", Color("ffd84a")],
	"shop": ["Магазин", "Карточки, ремонт и запасной танк за запчасти.", "trek_shop", Color("5ad1ff")],
	"camp": ["Привал", "Починить танк или укрепить его — одно на выбор.", "trek_camp", Color("7ee081")],
	"deal": ["Сделка", "Ценные вещи, но платить придётся здоровьем.", "trek_deal", Color("c58bff")],
	"event": ["Неизвестность", "Никто не знает, что там. Боя не будет, но придётся выбирать.", "trek_event", Color("57d6c4")],
	"boss": ["Босс", "", "trek_boss", Color("ff4d6d")],
}

## Бои: act — с какого акта встречаются; live — механизмы на карте.
const FIGHTS := {
	"patrol": {"name": "Дозор", "hint": "Обычный отряд, три волны.", "icon": "trek_fight", "act": 1},
	"swarm": {"name": "Рой", "hint": "Много мелких и быстрых врагов.", "icon": "item_drone", "act": 1},
	"nests": {"name": "Гнёзда", "hint": "Сломайте все гнёзда: из них лезут трутни.", "icon": "cls_hive", "act": 1},
	"hold": {"name": "Засада", "hint": "Враги идут без конца. Продержитесь, пока не выйдет время.", "icon": "barrier", "act": 1},
	"hunt": {"name": "Охота", "hint": "Цель — командир в красном круге. Пока он жив, к нему едет подкрепление.", "icon": "deadeye", "act": 1},
	"point": {"name": "Высота", "hint": "Встаньте в круг и держите его. Уйдёте — счёт поползёт назад.", "icon": "mode_hill", "act": 1},
	"night": {"name": "Ночь", "hint": "Видно только то, что рядом. Чужие фары светятся издалека.", "icon": "optics", "act": 1},
	"depot": {"name": "Пороховой склад", "hint": "Кругом бочки. Взрывайте их рядом с врагами, а не рядом с собой.", "icon": "frag", "act": 1},
	"portals": {"name": "Порталы", "hint": "Отряд на карте с порталами: сквозь них летают и снаряды.", "icon": "ab_blink", "act": 1, "live": "gates"},
	"factory": {"name": "Завод", "hint": "Ленты тащат танк, стальные стены ездят.", "icon": "ab_wall", "act": 2, "live": "works"},
	"snipers": {"name": "Снайперы", "hint": "Бьют издалека и больно. Держитесь за стенами.", "icon": "cls_sniper", "act": 2},
	"bombers": {"name": "Подрывники", "hint": "Их снаряды взрываются: не стойте кучей.", "icon": "boom", "act": 2},
	"meteors": {"name": "Метеориты", "hint": "Бой под метеоритным дождём.", "icon": "fire", "act": 2},
	"armor": {"name": "Бронегруппа", "hint": "Мало врагов, но крепкие и стреляют залпом.", "icon": "armor", "act": 2},
	"mirror": {"name": "Двойники", "hint": "Враги переняли ваши карточки. Проверьте свою сборку на себе.", "icon": "twin", "act": 2},
}
const ELITE_FIGHTS := ["patrol", "snipers", "bombers", "armor"]
## События: [название, что случилось, варианты]. Вариант, который сейчас не по карману, не предлагают (trek.event_options).
const EVENTS := {
	"convoy": ["Разбитая колонна", "в кузовах ещё что-то лежит", ["tk_e_search", "tk_e_top", "tk_skip"]],
	"smith": ["Бродячий кузнец", "переделает танк, но не даром", ["tk_e_reforge", "tk_e_sharpen", "tk_e_plate"]],
	"signal": ["Сигнал бедствия", "кто-то просит помощи по рации", ["tk_e_help", "tk_e_cargo", "tk_skip"]],
	"robot": ["Игральный автомат", "ещё работает и принимает ставки", ["tk_e_bet", "tk_e_dare", "tk_skip"]],
	"monolith": ["Чёрный монолит", "он тихо гудит и чего-то ждёт", ["tk_e_curse", "tk_e_touch", "tk_skip"]],
	"hospital": ["Полевой госпиталь", "врач готов взяться за танк", ["tk_e_heal", "tk_e_graft", "tk_skip"]],
	"lab": ["Брошенная лаборатория", "опыты никто не закончил", ["tk_e_vial", "tk_e_notes", "tk_skip"]],
	"collector": ["Коллекционер", "меняет реликвии на что угодно", ["tk_e_buy", "tk_e_swap", "tk_skip"]],
}
## Вещи в карманах похода, а не карточки: значок и описание рисует обычная карточка (Cards.TREK_ITEMS).
const PARTS := {"fight": 14, "elite": 30, "boss": 40}


static func parts_for(kind: String, act: int) -> int:
	return int(PARTS.get(kind, 0)) + (2 * (act - 1) if PARTS.has(kind) else 0)


## Номер остановки по счёту с начала похода: от него зависит сила врагов.
static func depth(act: int, row: int) -> int:
	return (act - 1) * (ROWS + 1) + row


static func title_of(n: Dictionary) -> String:
	if n["k"] == "fight":
		return FIGHTS[n["v"]]["name"]
	return KINDS[n["k"]][0]


static func icon_of(n: Dictionary) -> String:
	if n["k"] == "fight":
		return FIGHTS[n["v"]]["icon"]
	return KINDS[n["k"]][2]


## Карта одного акта: ряды остановок, последний ряд — босс.
static func make_act(act: int, boss: String, rng: RandomNumberGenerator) -> Array:
	var rows: Array = []
	for r in ROWS:
		var n := 3 if r in [0, ROWS - 1] else (4 if rng.randf() < 0.45 else 3)
		var row: Array = []
		for i in n:
			row.append({"k": "fight", "v": "", "to": []})
		rows.append(row)
	rows.append([{"k": "boss", "v": boss, "to": []}])
	for r in ROWS:
		_link(rows[r], rows[r + 1], rng)
	_fill_kinds(rows, act, rng)
	return rows


## Тропы между соседними рядами: не пересекаются, в каждую остановку ведёт хотя бы одна.
static func _link(a: Array, b: Array, rng: RandomNumberGenerator) -> void:
	var lo := 0   # левее этой соседи сверху уже заняли — иначе тропы пересекутся
	for i in a.size():
		var last := i == a.size() - 1
		var hi := b.size() - 1 if last else clampi(int(round(float(i + 1) / a.size() * b.size())) - 1, lo, b.size() - 1)
		if not last and hi < b.size() - 1 and rng.randf() < 0.45:
			hi += 1
		for j in range(lo, hi + 1):
			a[i]["to"].append(j)
		# следующий может начать с той же остановки (развилка сходится) или со следующей
		lo = hi if last or hi == b.size() - 1 or rng.randf() < 0.5 else hi + 1


static func _parents(rows: Array, r: int, i: int) -> Array:
	return rows[r - 1].filter(func(p): return p["to"].has(i)) if r > 0 else []


static func _fill_kinds(rows: Array, act: int, rng: RandomNumberGenerator) -> void:
	for r in range(1, ROWS - 1):
		var calm_left := 2 if r < ROWS - 2 else 0   # перед последней передышкой — снова бой
		var used: Array = []    # без боя — не больше двух остановок в ряду: выбор «драться или нет» есть всегда
		for i in rows[r].size():
			var after_calm: bool = _parents(rows, r, i).any(func(p): return not p["k"] in ["fight", "elite"])
			var pool: Array = ["fight", "fight"]
			if (act > 1 or r > 1) and not used.has("elite"):
				pool.append_array(["elite", "elite"])
			if not after_calm and calm_left > 0:
				for k in ["chest", "shop", "event" if rng.randf() < 0.65 else "deal", "camp"]:
					if not used.has(k) and (k != "camp" or r > 1):
						pool.append(k)
			var k: String = pool[rng.randi_range(0, pool.size() - 1)]
			rows[r][i]["k"] = k
			used.append(k)
			if not k in ["fight", "elite"]:
				calm_left -= 1
	# перед боссом: привал всегда, магазин всегда, третье — как повезёт
	var rest: Array = ["camp", "shop", ["chest", "camp", "deal", "event"][rng.randi_range(0, 3)]]
	for i in range(rest.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = rest[i]
		rest[i] = rest[j]
		rest[j] = t
	for i in rows[ROWS - 1].size():
		rows[ROWS - 1][i]["k"] = rest[i]
	# какие именно бои: в одном ряду разные, и подряд один и тот же не идёт
	var pool_all: Array = FIGHTS.keys().filter(func(f): return int(FIGHTS[f]["act"]) <= act)
	var seen: Array = []
	for r in ROWS:
		var row_used: Array = []
		for i in rows[r].size():
			var n: Dictionary = rows[r][i]
			if n["k"] == "elite":
				var el: Array = ELITE_FIGHTS.filter(func(f): return act > 1 or f != "snipers")
				n["v"] = el[rng.randi_range(0, el.size() - 1)]
			if n["k"] != "fight":
				continue
			var par: Array = _parents(rows, r, i).map(func(p): return p["v"])
			var free: Array = pool_all.filter(func(f): return not row_used.has(f) and not par.has(f))
			var fresh: Array = free.filter(func(f): return seen.count(f) < 1)
			if not fresh.is_empty():
				free = fresh
			if free.is_empty():
				free = pool_all
			n["v"] = free[rng.randi_range(0, free.size() - 1)]
			row_used.append(n["v"])
			seen.append(n["v"])


## Что не так с картой (пусто — всё хорошо). Для проверки.
static func problem(rows: Array) -> String:
	if rows.size() != ROWS + 1 or rows[ROWS].size() != 1:
		return "не те ряды"
	for r in ROWS:
		var prev_hi := 0
		for i in rows[r].size():
			var to: Array = rows[r][i]["to"]
			if to.is_empty():
				return "тупик %d/%d" % [r, i]
			if int(to[0]) < prev_hi:
				return "тропы пересекаются %d/%d" % [r, i]
			prev_hi = int(to[-1])
			if r > 0 and r < ROWS - 1 and not rows[r][i]["k"] in ["fight", "elite"]:
				for p in _parents(rows, r, i):
					if not p["k"] in ["fight", "elite"]:
						return "две передышки подряд %d/%d" % [r, i]
		for j in rows[r + 1].size():
			if _parents(rows, r + 1, j).is_empty():
				return "никуда не ведёт %d/%d" % [r + 1, j]
	if rows[0].any(func(n): return n["k"] != "fight"):
		return "первый ряд не бои"
	return ""
