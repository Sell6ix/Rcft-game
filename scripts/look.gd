extends RefCounted
## Внешний вид танка: списки деталей, проверка данных от других игроков и сама отрисовка.
## Одни и те же функции рисуют танк в бою и в гараже.

## Ключ → список [id, название]; первый в списке — значение по умолчанию.
const SLOTS := {
	"body": [["std", "Обычный"], ["wedge", "Клин"], ["heavy", "Тяжёлый"], ["buggy", "Багги"], ["hover", "На подушке"], ["crawler", "Краулер"], ["retro", "Ретро"]],
	"tower": [["std", "Обычная"], ["dome", "Купол"], ["block", "Блок"], ["stealth", "Гранёная"], ["ring", "Кольцо"], ["claw", "Клешня"]],
	"tower_col": [["main", "Основной цвет"], ["second", "Второй цвет"], ["third", "Третий цвет"], ["skin", "С раскраской"]],
	"muz": [["none", "Обычный"], ["rings", "Кольца"], ["candy", "Карамель"], ["gold", "Золотой"], ["hot", "Раскалённый"], ["bow", "Бант"], ["pencil", "Карандаш"], ["fang", "Клыки"]],
	"decal": [["none", "Нет"], ["shark", "Акула"], ["eyes", "Глаза"], ["angry", "Злые глаза"], ["nose", "Острый нос"], ["marks", "Засечки"], ["cross", "Кресты"], ["patch", "Заплатки"], ["splat", "Кляксы"], ["arrows", "Стрелки"], ["paws", "Следы лап"]],
	"deco": [["none", "Нет"], ["ears", "Ушки"], ["horns", "Рога"], ["bow", "Бантик"], ["tophat", "Цилиндр"], ["mohawk", "Ирокез"], ["santa", "Шапка Мороза"], ["halo", "Нимб"], ["duck", "Уточка"], ["flower", "Цветок"], ["goggles", "Лётные очки"], ["propeller", "Пропеллер"], ["siren", "Мигалка"]],
	"rear": [["none", "Нет"], ["pennant", "Вымпел"], ["balloon", "Шарик"], ["fox", "Лисий хвост"], ["spare", "Запаска"], ["drums", "Бочки"], ["rockets", "Ракеты"], ["chest", "Сундук"], ["cape", "Плащ"]],
	"glow": [["none", "Нет"], ["second", "Второй цвет"], ["third", "Третий цвет"], ["pulse", "Пульс"], ["duo", "Два цвета"], ["rainbow", "Радуга"]],
	"pal": [["none", "Нет"], ["duck", "Утёнок"], ["cat", "Котёнок"], ["turtle", "Черепашка"], ["bee", "Пчела"], ["ufo", "Тарелка"], ["drone", "Дрон"], ["mini", "Танчик"]],
	"win": [["std", "Обычная"], ["spin", "Волчок"], ["dance", "Танец"], ["king", "Корона"], ["firework", "Салют"], ["confetti", "Конфетти"], ["hearts", "Сердечки"], ["coins", "Монеты"]],
	"trail": [["std", "Обычные"], ["paint", "Краска"], ["dash", "Пунктир"], ["rainbow", "Радуга"], ["fire", "Огонь"], ["paws", "Лапки"], ["hearts", "Сердечки"], ["stars", "Звёзды"], ["flowers", "Цветы"]],
	"flash": [["std", "Обычная"], ["stars", "Звёзды"], ["hearts", "Сердечки"], ["bubbles", "Пузыри"], ["confetti", "Конфетти"], ["bolts", "Молнии"], ["ring", "Кольца дыма"]],
	"boom": [["std", "Обычный"], ["confetti", "Конфетти"], ["hearts", "Сердечки"], ["ghost", "Привидение"], ["pixels", "Пиксели"], ["firework", "Салют"], ["coins", "Монеты"], ["bolts", "Молнии"], ["bubbles", "Пузыри"]],
}
const NUMBER_MAX := 99

## Свой рисунок: OWN_N × OWN_N клеток строкой, клетка — номер цвета в OWN_COLORS (0 — пусто). Верх рисунка — перёд башни.
const OWN_N := 12
const OWN_DIGITS := "0123456789abcdef"
const OWN_COLORS := ["", "ffffff", "b9bfcc", "6b7080", "17131d", "e0453f", "ff8a3d", "ffc83d", "8ee04a", "2f9e58", "3dd6ff", "3a6bff", "8a4dff", "ff5ad1", "ffc9a0", "8a5a34"]
const OWN_START := "000777777000007777777700077777777770774477774477774477774477777777777777777777777777774777777477774477774477077444444770007777777700000777777000"
static var _own_cache := {}
static var _glow: GradientTexture2D

## Свои цвета у раскрасок, пока игрок не выбрал второй и третий сам.
const SKIN_COLORS := {"flame": ["ff5a2a", "ffd84a"], "arctic": ["f4f8ff", "f4f8ff"], "gold": ["fff0a8", "fff0a8"], "cow": ["24222c", "24222c"]}


static func has(slot: String, id: String) -> bool:
	for e in SLOTS[slot]:
		if e[0] == id:
			return true
	return false


static func title(slot: String, id: String) -> String:
	for e in SLOTS[slot]:
		if e[0] == id:
			return e[1]
	return id


static func _hex(c: Variant) -> String:
	var s := str(c)
	return s if s.length() == 6 and s.is_valid_html_color() else ""


## Только известные значения: вид приходит от других игроков.
static func clean(c: Variant) -> Dictionary:
	if not (c is Dictionary):
		c = {}
	var out := {"accent": _hex(c.get("accent", "")), "accent2": _hex(c.get("accent2", "")), "num": -1}
	var em := str(c.get("emblem", "none"))
	out["emblem"] = em if Profile.EMBLEMS.any(func(e): return e[0] == em) else "none"
	var ex := str(c.get("exhaust", "fire"))
	out["exhaust"] = ex if Profile.EXHAUSTS.any(func(e): return e[0] == ex) else "fire"
	var n: Variant = c.get("num", -1)
	if n is int or n is float:
		out["num"] = clampi(int(n), -1, NUMBER_MAX)
	var own: Variant = c.get("own", "")
	out["own"] = own if own is String and own_ok(own) else ""
	for slot in SLOTS:
		var v := str(c.get(slot, ""))
		out[slot] = v if has(slot, v) else str(SLOTS[slot][0][0])
	return out


static func own_ok(s: String) -> bool:
	if s.length() != OWN_N * OWN_N:
		return false
	for ch in s:
		if not OWN_DIGITS.contains(ch):
			return false
	return true


## Рисунок картинкой; клетки увеличены, чтобы края не размывались.
static func own_tex(s: String) -> Texture2D:
	if not own_ok(s):
		return null
	if not _own_cache.has(s):
		if _own_cache.size() > 64:
			_own_cache.clear()
		var im := Image.create(OWN_N, OWN_N, false, Image.FORMAT_RGBA8)
		for i in s.length():
			var c := OWN_DIGITS.find(s[i])
			im.set_pixel(i % OWN_N, i / OWN_N, Color(OWN_COLORS[c]) if c > 0 else Color(0, 0, 0, 0))
		im.resize(OWN_N * 6, OWN_N * 6, Image.INTERPOLATE_NEAREST)
		_own_cache[s] = ImageTexture.create_from_image(im)
	return _own_cache[s]


## Случайный вид из того, что открыто: {color, skin, cos}.
static func random_look() -> Dictionary:
	var pick := func(list: Array, key: String) -> String:
		var open: Array = list.filter(func(e): return Profile.can_use(key, e[0]))
		return open[randi() % open.size()][0]
	var cos := {"num": randi() % (NUMBER_MAX + 1) if randf() < 0.3 else -1}
	for slot in SLOTS:
		cos[slot] = pick.call(SLOTS[slot], slot)
	cos["own"] = Profile.cos.get("own", "")   # свой рисунок случайный вид не стирает
	cos["accent"] = Profile.ACCENTS[randi() % Profile.ACCENTS.size()]
	cos["accent2"] = Profile.ACCENTS[randi() % Profile.ACCENTS.size()]
	cos["emblem"] = pick.call(Profile.EMBLEMS.filter(func(e): return e[0] != "own" or cos["own"] != ""), "emblem")
	cos["exhaust"] = pick.call(Profile.EXHAUSTS, "exhaust")
	return {"color": Profile.COLORS[randi() % Profile.COLORS.size()], "skin": pick.call(Profile.SKINS.map(func(s): return [s["id"]]), "skin"), "cos": cos}


static func accent(paint: Color, cos: Dictionary) -> Color:
	var a := str(cos.get("accent", ""))
	return Color(a) if a != "" else paint.darkened(0.45)


static func accent2(paint: Color, cos: Dictionary) -> Color:
	var a := str(cos.get("accent2", ""))
	return Color(a) if a != "" else paint.lightened(0.55)


static func skin_color(skin: String, idx: int, paint: Color, cos: Dictionary) -> Color:
	var key := "accent" if idx == 0 else "accent2"
	if str(cos.get(key, "")) == "" and SKIN_COLORS.has(skin):
		return Color(SKIN_COLORS[skin][idx])
	if Art.pop and str(cos.get(key, "")) == "":
		# на ярких красках «Сочной» узор в тон теряется: первый цвет уводим в сливовый, второй — почти в белый
		return paint.lerp(Art.ink, 0.68) if idx == 0 else paint.lerp(Color("fffaf0"), 0.78)
	return accent(paint, cos) if idx == 0 else accent2(paint, cos)


static var ring := true   # кольцо цвета игрока под танком; на главном экране оно лишнее


## Корпус с раскраской и всем, что на нём, затем башня. opt: hull, turret — спрайты класса или босса
## (тогда свои корпус и башня не показываются), tk — масштаб башни, hk — корпуса, plain — без украшений.
static func draw_tank(ci: CanvasItem, pos: Vector2, rot: float, tur: float, frame_rot: float, k: float, paint: Color,
		skin: String, cos: Dictionary, dead := false, opt: Dictionary = {}) -> void:
	var mod := Color(0.35, 0.35, 0.35) if dead else Color.WHITE
	var extra: bool = not dead and not opt.get("plain", false)
	var acc := accent(paint, cos)
	var body := str(cos.get("body", "std"))
	var hull := str(opt.get("hull", ""))
	if hull == "":
		hull = "hull" if body == "std" else Art.part_or("hull_b_" + body, "hull")
	var hk: float = k * float(opt.get("hk", 1.0))
	var rear := str(cos.get("rear", "none"))
	if Art.style == "neon" and not dead:   # танк светит на пол своим цветом
		Art.draw_light(ci, pos, 78.0 * k, Color(paint, 0.42))
	elif Art.pop and ring and extra and not opt.has("no_shadow"):   # кольцо цвета игрока: свой и чужой видны с одного взгляда
		Art.draw_part(ci, "env_ring", pos, 0.0, k, paint, frame_rot, false)
	if extra:
		draw_glow(ci, pos, rot, Vector2(k, k), paint, cos)
	if extra and rear not in ["none", "pennant", "balloon"]:
		Art.draw_part(ci, "rear_" + rear, pos, rot, k, acc, frame_rot)
	var shadow: bool = not opt.get("no_shadow", false)   # двойник «Миража» тени не отбрасывает
	Art.draw_part(ci, hull, pos, rot, hk, paint, frame_rot, shadow, mod)
	if extra:
		_draw_skin_on(ci, hull, pos, rot, hk, paint, skin, cos)
		var decal := str(cos.get("decal", "none"))
		if decal != "none":
			Art.draw_part(ci, "decal_" + decal, pos, rot, k, acc, frame_rot, false)
		if int(cos.get("num", -1)) >= 0:
			_draw_number(ci, pos, rot, k, int(cos["num"]))
		if rear in ["pennant", "balloon"]:
			ci.draw_set_transform(pos, rot, Vector2(k, k))
			_draw_flag(ci, rear, acc, rot + frame_rot)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var turret := str(opt.get("turret", ""))
	var own_turret := turret == ""
	var tower := str(cos.get("tower", "std"))
	if own_turret:
		turret = "turret" if tower == "std" else Art.part_or("turret_b_" + tower, "turret")
	var tk: float = k * float(opt.get("tk", 1.0))
	var tc := paint
	var tower_col := str(cos.get("tower_col", "main"))
	if extra and tower_col == "second":
		tc = acc
	elif extra and tower_col == "third":
		tc = accent2(paint, cos)
	Art.draw_part(ci, turret, pos, tur, tk, tc, frame_rot, shadow, mod)
	if not extra:
		return
	# у «Сочной» корпус почти весь под гусеницами и башней: без башни купленной раскраски не видно
	if tower_col == "skin" or (tower_col == "main" and Art.pop):
		_draw_skin_on(ci, turret, pos, tur, tk, paint, skin, cos)
	var muz := str(cos.get("muz", "none"))
	if own_turret and muz != "none":
		Art.draw_part(ci, "muz_" + muz, pos, tur, k, acc, frame_rot, false)
	if str(cos.get("emblem", "none")) != "none":
		ci.draw_set_transform(pos, tur, Vector2(k, k))
		draw_emblem(ci, str(cos["emblem"]), accent2(paint, cos), 0.0, str(cos.get("own", "")))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_deco(ci, str(cos.get("deco", "none")), pos, tur, k, acc, frame_rot)


static func _draw_skin_on(ci: CanvasItem, part: String, pos: Vector2, rot: float, k: float, paint: Color, skin: String, cos: Dictionary) -> void:
	if skin == "plain":
		return
	var s: float = Art.scale_of(part) * k
	var pv: Vector2 = Art.pivot(part)
	for i in 2:
		var t: Texture2D = Art.skin_tex(part, skin, i)
		if t:
			ci.draw_set_transform(pos, rot, Vector2(s, s))
			ci.draw_texture(t, -pv, skin_color(skin, i, paint, cos))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Подсветка под днищем: мягкое пятно света, в пиксельной графике — ступеньками.
static func draw_glow(ci: CanvasItem, pos: Vector2, rot: float, k: Vector2, paint: Color, cos: Dictionary) -> void:
	var id := str(cos.get("glow", "none"))
	if id == "none":
		return
	if _glow == null:
		_glow = GradientTexture2D.new()
		_glow.gradient = Gradient.new()
		_glow.gradient.offsets = PackedFloat32Array([0.0, 0.5, 0.72, 0.88, 1.0])
		_glow.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	_glow.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT if Art.style == "pixel" else Gradient.GRADIENT_INTERPOLATE_LINEAR
	var t := Time.get_ticks_msec() / 1000.0
	var c := accent2(paint, cos) if id == "third" else accent(paint, cos)
	var a := 0.8
	match id:
		"pulse": a = 0.45 + 0.4 * sin(t * 4.0)
		"duo": c = c.lerp(accent2(paint, cos), 0.5 + 0.5 * sin(t * 3.0))
		"rainbow": c = Color.from_hsv(fmod(t * 0.25, 1.0), 0.75, 1.0)
	ci.draw_set_transform(pos, rot, k)
	ci.draw_texture_rect(_glow, Rect2(-42, -36, 84, 72), false, Color(c, a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_deco(ci: CanvasItem, id: String, pos: Vector2, tur: float, k: float, acc: Color, frame_rot: float) -> void:
	if id == "none":
		return
	var t := Time.get_ticks_msec() / 1000.0
	Art.draw_part(ci, "deco_" + id, pos, t * 14.0 if id == "propeller" else tur, k, acc, frame_rot)
	if id == "siren":
		var red := fmod(t, 0.6) < 0.3
		var p := pos + Vector2(-4.5, -2.7 if red else 2.7).rotated(tur) * k
		ci.draw_circle(p, 7.0 * k, Color(1.0, 0.25, 0.2, 0.4) if red else Color(0.3, 0.6, 1.0, 0.4))
		ci.draw_circle(p, 2.2 * k, Color(1, 1, 1, 0.85))


static func _draw_number(ci: CanvasItem, pos: Vector2, rot: float, k: float, n: int) -> void:
	# на левом борту сзади, читается вдоль борта
	var font := ThemeDB.fallback_font
	var s := k * 0.25
	for side in [-1.0, 1.0]:
		ci.draw_set_transform(pos + Vector2(-8.0, 16.0 * side).rotated(rot) * k, rot, Vector2(s, s))
		ci.draw_string_outline(font, Vector2(-40, 14), str(n), HORIZONTAL_ALIGNMENT_CENTER, 80, 40, 14, Color(0.08, 0.07, 0.1))
		ci.draw_string(font, Vector2(-40, 14), str(n), HORIZONTAL_ALIGNMENT_CENTER, 80, 40, Color.WHITE)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Вымпел и шарик колышутся, поэтому рисуются кодом (в координатах корпуса).
static func _draw_flag(ci: CanvasItem, id: String, c: Color, world_rot: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var ink := Color(0.09, 0.075, 0.115)
	var base := Vector2(-14, -9)
	if id == "pennant":
		var tip := base + Vector2(-6, -16)
		var wave := sin(t * 6.0) * 2.0
		var pts := PackedVector2Array([tip, tip + Vector2(-13, 4 + wave), tip + Vector2(-1, 8)])
		ci.draw_line(base, tip, ink, 2.0)
		ci.draw_colored_polygon(pts, c)
		pts.append(pts[0])
		ci.draw_polyline(pts, ink, 1.2)
		return
	# шарик: всегда отклоняется вверх экрана и покачивается
	var b := base + Vector2(sin(t * 1.7) * 4.0, -26.0 + cos(t * 2.3) * 1.5).rotated(-world_rot)
	ci.draw_line(base, b, Color(ink, 0.8), 1.0)
	ci.draw_circle(b, 9.0, ink)
	ci.draw_circle(b, 7.8, c)
	ci.draw_circle(b + Vector2(-2.5, -2.8).rotated(-world_rot), 2.0, Color(1, 1, 1, 0.75))


## «Простая» графика: маска раскраски прямо на прямоугольнике корпуса.
static func draw_skin_flat(ci: CanvasItem, r: Rect2, skin: String, paint: Color, cos: Dictionary) -> void:
	if skin == "plain":
		return
	for i in 2:
		var m: Texture2D = Art.pattern(skin, i)
		if m:
			ci.draw_texture_rect_region(m, r, Rect2((r.position + Vector2(40, 32)) * 3.0, r.size * 3.0), skin_color(skin, i, paint, cos))


## «Простая» графика: украшения — теми же картинками, что в мультяшной. xf — место танка на ci.
static func draw_flat_extras(ci: CanvasItem, cos: Dictionary, acc: Color, xf: Transform2D) -> void:
	var rear := str(cos.get("rear", "none"))
	if rear in ["pennant", "balloon"]:
		_draw_flag(ci, rear, acc, xf.get_rotation())
	elif rear != "none":
		_flat_part(ci, "rear_" + rear, 0.0, acc, xf)
	if str(cos.get("decal", "none")) != "none":
		_flat_part(ci, "decal_" + str(cos["decal"]), 0.0, acc, xf)
	if int(cos.get("num", -1)) >= 0:
		_draw_number(ci, xf.origin, xf.get_rotation(), xf.get_scale().x, int(cos["num"]))
	ci.draw_set_transform_matrix(xf)


static func draw_flat_deco(ci: CanvasItem, cos: Dictionary, acc: Color, local_turret: float, xf: Transform2D) -> void:
	var id := str(cos.get("deco", "none"))
	if id != "none":
		_flat_part(ci, "deco_" + id, Time.get_ticks_msec() / 70.0 if id == "propeller" else local_turret, acc, xf)
		ci.draw_set_transform_matrix(xf)


static func _flat_part(ci: CanvasItem, part: String, rot: float, col: Color, xf: Transform2D) -> void:
	Art.draw_part(ci, part, xf.origin, xf.get_rotation() + rot, xf.get_scale().x, col, 0.0, false)


static func exhaust_color(id: String) -> Color:
	match id:
		"blue": return Color(0.35, 0.75, 1.0, 0.85)
		"green": return Color(0.5, 1.0, 0.3, 0.85)
		"purple": return Color(0.8, 0.45, 1.0, 0.85)
		"pink": return Color(1.0, 0.5, 0.8, 0.85)
		"white": return Color(1.0, 1.0, 1.0, 0.75)
		"smoke": return Color(0.25, 0.25, 0.28, 0.8)
		"rainbow": return Color.from_hsv(fmod(Time.get_ticks_msec() / 600.0, 1.0), 0.8, 1.0, 0.85)
	return Color(1, 0.7, 0.2, 0.8)


## Эмблема поверх башни (в координатах башни, rot — её поворот).
static func draw_emblem(ci: CanvasItem, id: String, c: Color, rot: float = 0.0, own := "") -> void:
	if id == "own":
		var tex := own_tex(own)
		if tex:
			var pts := PackedVector2Array()
			for v in [Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8), Vector2(-8, -8)]:
				pts.append(v.rotated(rot))
			ci.draw_colored_polygon(pts, Color.WHITE, PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), tex)
		return
	var r := func(v: Vector2) -> Vector2: return v.rotated(rot)
	var outline := Color(0, 0, 0, 0.5)
	match id:
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(r.call(Vector2.RIGHT.rotated(i * TAU / 10.0) * (6.5 if i % 2 == 0 else 2.8)))
			ci.draw_colored_polygon(pts, c)
		"bolt":
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(5, -2)), r.call(Vector2(-1, -2)), r.call(Vector2(2, -7)), r.call(Vector2(-5, 2)), r.call(Vector2(1, 2)), r.call(Vector2(-2, 7))]), c)
		"heart":
			ci.draw_circle(r.call(Vector2(1.5, -2.2)), 2.8, c)
			ci.draw_circle(r.call(Vector2(1.5, 2.2)), 2.8, c)
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(2.5, -4.6)), r.call(Vector2(-5.5, 0)), r.call(Vector2(2.5, 4.6))]), c)
		"skull":
			ci.draw_circle(r.call(Vector2(1, 0)), 5.0, c)
			ci.draw_rect(Rect2(r.call(Vector2(-5, -2.5)) - Vector2(1.5, 1.5), Vector2(3, 3)), c)
			ci.draw_circle(r.call(Vector2(2, -2)), 1.4, outline)
			ci.draw_circle(r.call(Vector2(2, 2)), 1.4, outline)
		"crown":
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(-4, -5)), r.call(Vector2(4, -5)), r.call(Vector2(0, -2.5)), r.call(Vector2(5, 0)), r.call(Vector2(0, 2.5)), r.call(Vector2(4, 5)), r.call(Vector2(-4, 5))]), c)
		"paw":
			ci.draw_circle(r.call(Vector2(-1.5, 0)), 3.2, c)
			for p in [Vector2(3.5, -3.5), Vector2(4.5, 0), Vector2(3.5, 3.5)]:
				ci.draw_circle(r.call(p), 1.6, c)
		"target":
			ci.draw_arc(Vector2.ZERO, 6.0, 0, TAU, 20, c, 1.8)
			ci.draw_arc(Vector2.ZERO, 3.0, 0, TAU, 16, c, 1.8)
			ci.draw_circle(Vector2.ZERO, 1.0, c)
		"moon":
			var mp := PackedVector2Array()
			for i in 9:
				mp.append(r.call(Vector2.from_angle(PI / 2 + PI * i / 8.0) * 6.5))
			for i in range(1, 8):
				mp.append(r.call(Vector2(3.2, 0) + Vector2.from_angle(-PI / 2 - PI * i / 8.0) * Vector2(5.4, 5.9) - Vector2(3.2, 0)))
			ci.draw_colored_polygon(mp, c)
		"radiation":
			for i in 3:
				var a0 := i * TAU / 3.0 - 0.5
				ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2.from_angle(a0) * 2.4), r.call(Vector2.from_angle(a0) * 7.0), r.call(Vector2.from_angle(a0 + 0.5) * 7.4), r.call(Vector2.from_angle(a0 + 1.0) * 7.0), r.call(Vector2.from_angle(a0 + 1.0) * 2.4)]), c)
			ci.draw_circle(Vector2.ZERO, 1.6, c)
		"diamond":
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(6.5, 0)), r.call(Vector2(0, 5)), r.call(Vector2(-6.5, 0)), r.call(Vector2(0, -5))]), c)
			ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(3.5, 0)), r.call(Vector2(0, 2.6)), r.call(Vector2(-1, 0)), r.call(Vector2(0, -2.6))]), c.lightened(0.45))
		"smile":
			ci.draw_circle(Vector2.ZERO, 6.5, c)
			ci.draw_circle(r.call(Vector2(2, -2.3)), 1.1, Color(0, 0, 0, 0.8))
			ci.draw_circle(r.call(Vector2(2, 2.3)), 1.1, Color(0, 0, 0, 0.8))
			ci.draw_arc(Vector2.ZERO, 3.6, rot + PI - 1.1, rot + PI + 1.1, 10, Color(0, 0, 0, 0.8), 1.3)
		"clover":
			for i in 4:
				ci.draw_circle(r.call(Vector2.from_angle(PI / 4 + i * PI / 2) * 3.4), 2.9, c)
			ci.draw_line(Vector2.ZERO, r.call(Vector2(-7, 1.5)), c, 1.6)
		"chevron":
			for i in 3:
				var x := -4.5 + i * 3.6
				ci.draw_polyline(PackedVector2Array([r.call(Vector2(x, -4.5)), r.call(Vector2(x + 3, 0)), r.call(Vector2(x, 4.5))]), c, 1.8)
		"wing":
			for sgn in [-1.0, 1.0]:
				ci.draw_colored_polygon(PackedVector2Array([r.call(Vector2(2, 1.0 * sgn)), r.call(Vector2(-4, 8.0 * sgn)), r.call(Vector2(0, 3.0 * sgn)), r.call(Vector2(-3, 5.0 * sgn))]), c)


