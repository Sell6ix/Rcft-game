extends Node
## Спрайты из art/sprites/<стиль>/. Стиль: pop | comic | table | cartoon | pixel | neon | classic (простые фигуры без спрайтов).
## «Комикс» и «Настольная» построены как «Сочная» (Art.pop == true для всех трёх): общая геометрия и код, свои картинки и цвета.
## Все функции рисования принимают CanvasItem и рисуют в его локальных координатах.

signal style_changed
signal ground_changed   # «Сочная»: земля раунда сменилась, стенам пора сменить камень

const ROOT := "res://art/sprites"
const ATLAS := "res://art/atlas"
const SHADOW := Vector2(4, 5)
const FAMILY := ["pop", "comic", "table"]   # стили на общей геометрии «Сочной»
const FONTS := {"pop": "rubik", "comic": "rubik", "table": "balsamiq"}
const FONT := "res://art/fonts/%s_%s.woff2"
const PopWall := preload("res://scripts/pop_wall.gd")

var style := "cartoon"
var pop := false           # один из трёх новых стилей: крупные формы, земля по раундам, толстый шрифт
var ink := Color("2a1836")   # контуры и подложки: не чистый чёрный, у каждого стиля свой
var shade := Color("2a1836", 0.36)   # тень деталей
var shade_at := SHADOW     # куда и насколько далеко падает тень
var lite := false           # видеокарта не успевает (main._watch_speed): «Сочная» рисует землю и стены проще
var manifest: Dictionary = {}
var _cache: Dictionary = {}
var _sheets: Dictionary = {}  # стиль -> [лист, где на нём какая картинка]
var _parts: Dictionary = {}   # часть -> [основа, тень, краска, масштаб, центр]: рисуем их сотни раз за кадр
var _queue: Array = []        # что ещё подгрузить заранее, чтобы первый босс или новая карточка не дёргали картинку


func _ready() -> void:
	var f := FileAccess.open(ROOT + "/sprites_manifest.json", FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			manifest = d
	set_style(Profile.gfx_style)


func enabled() -> bool:
	return style != "classic" and manifest.has(style)


func set_style(s: String) -> void:
	style = s if (s == "classic" or manifest.has(s)) else "classic"
	pop = style in FAMILY
	ink = {"comic": Color("17120f"), "table": Color("2a1408")}.get(style, Color("2a1836"))
	# «Сочная» — низкое солнце, «Комикс» — сплошная тушь, «Настольная» — лампа над столом
	shade = {"pop": Color("1d2a4a", 0.4), "comic": Color("17120f", 0.92), "table": Color("1c0c04", 0.45)}.get(style, Color(0, 0, 0, 0.33))
	shade_at = SHADOW * {"pop": 1.9, "comic": 1.15, "table": 1.5}.get(style, 1.0)
	_cache.clear()
	_parts.clear()
	_queue = manifest.get(style, {}).keys()
	if pop or style == "neon":
		_queue += manifest["cartoon"].keys().filter(func(k): return not manifest[style].has(k))
	_set_font()
	set_process(not _queue.is_empty())
	var vp := get_tree().root
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST if style == "pixel" else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	style_changed.emit()


## Новые стили пишут своим толстым шрифтом. Букв, которых в нём нет (стрелки, звёздочки), берём из обычного.
var _plain_font: Font
var _own_fonts := {}
var title_font: Font   # для крупных надписей: у «Комикса» — плакатный

func _set_font() -> void:
	if _plain_font == null:
		_plain_font = ThemeDB.fallback_font
	ThemeDB.fallback_font = _font(FONTS[style]) if pop else _plain_font
	title_font = _font("dela") if style == "comic" else ThemeDB.fallback_font


func _font(id: String) -> FontFile:
	if not _own_fonts.has(id):
		var f: FontFile = load(FONT % [id, "latin"])
		f.fallbacks = [load(FONT % [id, "cyrillic"]), _plain_font]
		_own_fonts[id] = f
	return _own_fonts[id]


## Земля текущего раунда (0 — луг, 1 — каньон, 2 — снег): от неё зависят стены.
var ground := 0

func set_ground(n: int) -> void:
	if ground != n:
		ground = n
		ground_changed.emit.call_deferred()


## Имя детали для текущей земли: wall_block, wall_block_2, wall_block_3.
func land(part: String) -> String:
	return part if ground == 0 else "%s_%d" % [part, ground + 1]


## Понемногу, не дольше полутора миллисекунд за кадр.
func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - t0 < 1500:
		_part(_queue.pop_back())
	if _queue.is_empty():
		set_process(false)


func _part(part: String) -> Array:
	var p = _parts.get(part)
	if p == null:
		p = [tex(part), tex(part, "shadow"), tex(part, "paint"), scale_of(part), pivot(part)]
		_parts[part] = p
	return p


func info(part: String) -> Dictionary:
	return manifest.get(_style_of(part), {}).get(part, {})


## Украшения танка в «простой» графике берём из мультяшной: своих картинок у неё нет.
## «Неон» и «Сочная» берут из неё то, чего не рисуют сами: значки и рамки карточек.
func _style_of(part: String) -> String:
	if style == "classic" and part.get_slice("_", 0) in ["rear", "decal", "deco", "pal", "spal", "sdeco", "srear", "sdecal"]:
		return "cartoon"
	if (pop or style == "neon") and not manifest[style].has(part):
		return "pop" if pop and manifest["pop"].has(part) else "cartoon"
	return style


## Маска раскраски (240×192, поле корпуса 80×64 игровых px, центр посередине). idx: 0 — второй цвет, 1 — третий.
func pattern(skin: String, idx: int) -> Texture2D:
	var key := "pattern/%s/%d" % [skin, idx]
	if not _cache.has(key):
		var path := "res://art/patterns/%s_%s.png" % [skin, "ab"[idx]]
		# у «Сочной» мелкие фигуры крупнее и стоят вокруг башни, иначе их не разглядеть
		if pop and ResourceLoader.exists("res://art/patterns/pop_%s_%s.png" % [skin, "ab"[idx]]):
			path = "res://art/patterns/pop_%s_%s.png" % [skin, "ab"[idx]]
		_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _cache[key]


## Раскраска для конкретного корпуса: слой краски, оставленный только там, где рисунок.
## Поэтому узор не вылезает на гусеницы и контуры и сохраняет светотень — в любом стиле.
func skin_tex(part: String, skin: String, idx: int) -> Texture2D:
	var key := "skin/%s/%s/%d" % [part, skin, idx]
	if _cache.has(key):
		return _cache[key]
	_cache[key] = null
	var pat := pattern(skin, idx)
	var pt := tex(part, "paint")
	if pat == null or pt == null:
		return null
	var src := pt.get_image()
	var m := pat.get_image()
	for im in [src, m]:
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
	var game_size := Vector2(src.get_size()) * scale_of(part)
	# у деталей вида сбоку 0,0 — земля под танком, а не середина корпуса
	var from := (Vector2(40, 52 if part.begins_with("side_") else 32) - pivot(part) * scale_of(part)) * 3.0
	var mask := Image.create(int(round(game_size.x * 3.0)), int(round(game_size.y * 3.0)), false, Image.FORMAT_RGBA8)
	mask.blit_rect(m, Rect2i(Vector2i(from.round()), mask.get_size()), Vector2i.ZERO)
	mask.resize(src.get_width(), src.get_height(), Image.INTERPOLATE_NEAREST)
	var out := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
	out.blit_rect_mask(src, mask, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i.ZERO)
	_cache[key] = ImageTexture.create_from_image(out)
	return _cache[key]


## layer: base | paint | shadow
func tex(part: String, layer: String = "base") -> Texture2D:
	var key := "%s/%s/%s" % [style, part, layer]
	if _cache.has(key):
		return _cache[key]
	var t: Texture2D = null
	var file: String = info(part).get("files", {}).get(layer, "")
	if file != "":
		t = _from_sheet(_style_of(part), file)
		if t == null:
			var path := "%s/%s/%s" % [ROOT, _style_of(part), file]
			if ResourceLoader.exists(path):
				t = load(path)
	_cache[key] = t
	return t


## Картинка с общего листа (tools/atlas.py): соседние картинки с одного листа видеокарта рисует одним вызовом.
func _from_sheet(st: String, file: String) -> Texture2D:
	if not _sheets.has(st):
		var where = null
		var f := FileAccess.open("%s/%s.json" % [ATLAS, st], FileAccess.READ)
		if f:
			where = JSON.parse_string(f.get_as_text())
		var png := "%s/%s.png" % [ATLAS, st]
		_sheets[st] = [load(png) if where is Dictionary and ResourceLoader.exists(png) else null, where if where is Dictionary else {}]
	var sheet: Array = _sheets[st]
	if sheet[0] == null or not sheet[1].has(file):
		return null
	var q: Array = sheet[1][file]
	var t := AtlasTexture.new()
	t.atlas = sheet[0]
	t.region = Rect2(q[0], q[1], q[2], q[3])
	return t


func pivot(part: String) -> Vector2:
	var p: Array = info(part).get("pivot_px", [0, 0])
	return Vector2(p[0], p[1])


func scale_of(part: String) -> float:
	return float(info(part).get("scale", 1.0))


## Рисует часть (тень → основа → краска). frame_rot — поворот системы координат ci в мире,
## нужен, чтобы тень всегда падала вправо-вниз на экране.
func draw_part(ci: CanvasItem, part: String, pos: Vector2, rot: float, k: float, paint: Color = Color.WHITE,
		frame_rot: float = 0.0, shadow: bool = true, modulate: Color = Color.WHITE) -> void:
	var pt := _part(part)
	if pt[0] == null:
		return
	var s: float = pt[3] * k
	var pv: Vector2 = pt[4]
	if shadow and pt[1]:
		ci.draw_set_transform(pos + (shade_at * k).rotated(-frame_rot), rot, Vector2(s, s))
		ci.draw_texture(pt[1], -pv, Color(shade, shade.a * modulate.a))
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	ci.draw_texture(pt[0], -pv, modulate)
	if pt[2]:
		ci.draw_texture(pt[2], -pv, paint * modulate)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Рисует часть, вписав её в заданный размер в игровых пикселях (для ящиков, бочек).
func draw_fit(ci: CanvasItem, part: String, pos: Vector2, rot: float, size: float, frame_rot: float = 0.0, modulate: Color = Color.WHITE) -> void:
	var sz: Array = info(part).get("size_px", [1, 1])
	var game_px := float(sz[0]) * scale_of(part)
	draw_part(ci, part, pos, rot, size / maxf(game_px, 1.0), Color.WHITE, frame_rot, true, modulate)


## Кадр анимации-полоски (fx_*). t — 0..1.
func draw_anim(ci: CanvasItem, part: String, pos: Vector2, rot: float, k: float, t: float, modulate: Color = Color.WHITE) -> void:
	var base := tex(part)
	if base == null:
		return
	var frames := int(info(part).get("hframes", 1))
	var fw := float(base.get_width()) / frames
	var fh := float(base.get_height())
	var f := clampi(int(t * frames), 0, frames - 1)
	var s := scale_of(part) * k
	var pv := pivot(part)
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	ci.draw_texture_rect_region(base, Rect2(-pv, Vector2(fw, fh)), Rect2(f * fw, 0, fw, fh), modulate)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Кадр анимации с краской (флаг «Штурма»): frame — номер кадра.
func draw_frame(ci: CanvasItem, part: String, pos: Vector2, rot: float, k: float, frame: int, paint: Color = Color.WHITE) -> void:
	var base := tex(part)
	if base == null:
		return
	var frames := maxi(1, int(info(part).get("hframes", 1)))
	var fw := float(base.get_width()) / frames
	var fh := float(base.get_height())
	var f := posmod(frame, frames)
	var s := scale_of(part) * k
	var pv := pivot(part)
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	ci.draw_texture_rect_region(base, Rect2(-pv, Vector2(fw, fh)), Rect2(f * fw, 0, fw, fh))
	var pt := tex(part, "paint")
	if pt:
		ci.draw_texture_rect_region(pt, Rect2(-pv, Vector2(fw, fh)), Rect2(f * fw, 0, fw, fh), paint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Пол-плитка на прямоугольник мира.
func draw_floor(ci: CanvasItem, rect: Rect2, n := 0) -> void:
	var t := tex("floor_tile" if n == 0 else "floor_tile_%d" % (n + 1))
	if t == null:
		return
	var s := scale_of("floor_tile")
	ci.draw_set_transform(rect.position, 0.0, Vector2(s, s))
	ci.draw_texture_rect(t, Rect2(Vector2.ZERO, rect.size / s), true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Мягкое пятно света радиусом r. Рисует в координатах ci.
func draw_light(ci: CanvasItem, pos: Vector2, r: float, c: Color) -> void:
	var t := tex("glow")
	if t:
		ci.draw_texture_rect(t, Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), false, c)


## Ровный белый кружок. Много мелких кругов этой картинкой видеокарта рисует одним вызовом, а draw_circle — по вызову на круг.
var _dot: Texture2D

func draw_dot(ci: CanvasItem, pos: Vector2, r: float, c: Color) -> void:
	if _dot == null:
		var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				im.set_pixel(x, y, Color(1, 1, 1, clampf(31.5 - Vector2(x - 31.5, y - 31.5).length(), 0.0, 1.0)))
		im.generate_mipmaps()
		_dot = ImageTexture.create_from_image(im)
	ci.draw_texture_rect(_dot, Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), false, c)


## Украшения, которые идут к полу n (0–2).
const DECO := {"cartoon": [[1, 1, 2, 3, 3], [2], [2]], "pixel": [[1, 2, 3, 4], [1, 2, 3], [2, 3, 4]], "neon": [[1, 3, 4], [1, 4], [1, 3, 4]]}
const POOL := {"cartoon": ["fff2b0", 0.16], "pixel": ["ffc890", 0.14], "neon": ["8a5cff", 0.22]}

## Поле целиком: пол, пятна света, мелочи на земле и тень у бортов. От seed зависит только вид.
func draw_ground(ci: CanvasItem, rect: Rect2, n: int, seed: int) -> void:
	if pop:
		_draw_pop_ground(ci, rect, n, seed)
		return
	draw_floor(ci, rect, n)
	if Profile.fx_low:
		return
	var rg := RandomNumberGenerator.new()
	rg.seed = seed
	var area := rect.size.x * rect.size.y
	var pool: Array = POOL[style]
	for i in clampi(int(area / 230000.0), 3, 40):
		var c := Color(pool[0])
		if style == "neon":
			c = [c, Color("2f8cff"), Color("ff4fc0")][i % 3]
		draw_light(ci, rect.position + Vector2(rg.randf(), rg.randf()) * rect.size, rg.randf_range(150, 330), Color(c, pool[1]))
	var list: Array = DECO[style][n]
	var spots := []   # [вид, место, поворот, масштаб]; по видам подряд, чтобы видеокарта рисовала каждый вид одним вызовом
	for i in clampi(int(area / 42000.0), 8, 160):
		var p := rect.position + Vector2(40, 40) + Vector2(rg.randf(), rg.randf()) * (rect.size - Vector2(80, 80))
		var kind: int = list[rg.randi() % list.size()]
		var rot := rg.randf_range(-0.25, 0.25) if style == "cartoon" else rg.randi_range(0, 3) * PI / 2.0
		spots.append([kind, p, rot, rg.randf_range(0.8, 1.1) if style != "pixel" else 1.0])
	spots.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var dim := Color(1, 1, 1, {"cartoon": 0.8, "pixel": 0.5, "neon": 0.55}[style])
	for s in spots:
		draw_part(ci, "floor_deco_%d" % s[0], s[1], s[2], s[3], Color.WHITE, 0.0, false, dim)
	# у бортов темнее (в «Неоне» — отсвет стен)
	var edge := Color(0.45, 0.4, 1.0, 0.28) if style == "neon" else Color(0.05, 0.04, 0.1, 0.3)
	var none := Color(edge, 0.0)
	var a := rect.position
	var b := rect.end
	var d := 90.0
	for q in [[a, Vector2(b.x, a.y), Vector2(b.x, a.y + d), Vector2(a.x, a.y + d)], [Vector2(a.x, b.y), b, Vector2(b.x, b.y - d), Vector2(a.x, b.y - d)],
			[a, Vector2(a.x, b.y), Vector2(a.x + d, b.y), Vector2(a.x + d, a.y)], [Vector2(b.x, a.y), b, Vector2(b.x - d, b.y), Vector2(b.x - d, a.y)]]:
		ci.draw_polygon(PackedVector2Array(q), PackedColorArray([edge, edge, none, none]))


## Мелочи на земле «Сочной» по видам земли: [картинка, доля].
const POP_DECO := [["env_grass", "env_grass", "env_flower", "env_rock1"], ["env_cactus", "env_rock2", "env_dune", "env_dune", "env_dune"], ["env_snow", "env_snow", "env_snow", "env_rock3"]]
const OUTSIDE := 300.0   # сколько мира видно за бортом на вытянутом экране телефона

## Земля «Сочной»: спокойная основа, крупные пятна вразнобой (повторов не видно), мелочи и деревья за бортом.
## Рисуется один раз на раунд и с одного листа, поэтому включена и в упрощённых эффектах.
func _draw_pop_ground(ci: CanvasItem, rect: Rect2, n: int, seed: int) -> void:
	set_ground(n)
	var rg := RandomNumberGenerator.new()
	rg.seed = seed
	var small := rect.size.x <= 1700.0   # большие карты за борт не заглядывают: камера упирается в край
	if small:
		# за бортом темнее: взгляд остаётся на поле. Четыре полосы, а не земля под всем полем: каждый слой во весь экран дорог телефону
		var o := rect.grow(OUTSIDE)
		var side := Vector2(OUTSIDE, rect.size.y)
		for q in [Rect2(o.position, Vector2(o.size.x, OUTSIDE)), Rect2(o.position.x, rect.end.y, o.size.x, OUTSIDE),
				Rect2(Vector2(o.position.x, rect.position.y), side), Rect2(Vector2(rect.end.x, rect.position.y), side)]:
			if style == "table":
				_tile(ci, "floor_desk", q)
			else:
				draw_floor(ci, q, n)
				ci.draw_rect(q, Color(ink, 0.35 if style == "pop" else 0.12))
	draw_floor(ci, rect, n)
	if style == "comic":
		_comic_bands(ci, rect, n, rg)
	if lite:
		return
	var area := rect.size.x * rect.size.y
	if style != "comic":
		_road(ci, rect, n, rg)
	var taken: Array = []
	for i in clampi(int(area / 900000.0), 1, 14):
		var p := rect.position + Vector2(170, 130) + Vector2(rg.randf(), rg.randf()) * (rect.size - Vector2(340, 260))
		if taken.all(func(q: Vector2) -> bool: return q.distance_to(p) > 420.0):
			taken.append(p)
			draw_part(ci, "env_pond%d" % (n + 1), p, rg.randf_range(-0.3, 0.3), rg.randf_range(0.8, 1.1), Color.WHITE, 0.0, false)
	if style == "table":   # строчка по краю сукна
		var e := rect.grow(-13.0)
		for q in [[e.position, Vector2(e.end.x, e.position.y)], [Vector2(e.position.x, e.end.y), e.end], [e.position, Vector2(e.position.x, e.end.y)], [Vector2(e.end.x, e.position.y), e.end]]:
			ci.draw_dashed_line(q[0], q[1], Color("f3e2b8", 0.8), 2.5, 11.0)
	for i in clampi(int(area / (62000.0 if style != "pop" else 110000.0)), 4, 130):
		var p := rect.position + Vector2(90, 80) + Vector2(rg.randf(), rg.randf()) * (rect.size - Vector2(180, 160))
		var kind := rg.randi_range(1, 3)
		var k := rg.randf_range(0.75, 1.25)
		var flip := rg.randf_range(-0.3, 0.3)
		if taken.all(func(q: Vector2) -> bool: return q.distance_to(p) > 215.0):
			taken.append(p)
			draw_part(ci, "env_patch%d_%d" % [n + 1, kind], p, flip, k, Color.WHITE, 0.0, false)
	for i in clampi(int(area / 30000.0), 10, 260):
		var p := rect.position + Vector2(36, 36) + Vector2(rg.randf(), rg.randf()) * (rect.size - Vector2(72, 72))
		var list: Array = POP_DECO[n]
		draw_part(ci, list[rg.randi() % list.size()], p, rg.randf_range(-0.2, 0.2), rg.randf_range(0.75, 1.1), Color.WHITE, 0.0, false)
	for i in 0 if Profile.fx_low or style != "pop" else clampi(int(area / 260000.0), 3, 40):
		draw_light(ci, rect.position + Vector2(rg.randf(), rg.randf()) * rect.size, rg.randf_range(180, 340), Color(1.0, 0.98, 0.78, 0.2))
	if not small:
		return
	var step: float = {"pop": 58.0, "comic": 84.0, "table": 150.0}[style]
	var out := rect.grow(OUTSIDE)
	var y := out.position.y
	while y < out.end.y:
		var x := out.position.x
		while x < out.end.x:
			var p := Vector2(x, y) + Vector2(rg.randf_range(-13, 13), rg.randf_range(-13, 13))
			var k := rg.randf_range(0.85, 1.25)
			if not rect.grow(30.0).has_point(p):
				var alt := rg.randi() % 3 == 0 and _part("env_tree%db" % (n + 1))[0] != null
				draw_part(ci, "env_tree%d%s" % [n + 1, "b" if alt else ""], p, rg.randf_range(-0.4, 0.4) if style != "comic" else 0.0, k, Color.WHITE, 0.0, true, Color(0.86, 0.85, 0.92) if style == "pop" else Color.WHITE)
			x += step
		y += step


func _tile(ci: CanvasItem, part: String, r: Rect2) -> void:
	var t := tex(part)
	if t:
		var s := scale_of(part)
		ci.draw_set_transform(r.position, 0.0, Vector2(s, s))
		ci.draw_texture_rect(t, Rect2(Vector2.ZERO, r.size / s), true)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## «Комикс»: поле разбито косыми заливками, как фон в кадре.
const COMIC_MID := [Color("ffc53d"), Color("ff7a9c"), Color("74cdf7")]
const COMIC_LOW := [Color("ffab2e"), Color("ef5f8e"), Color("4fb3ee")]

func _comic_bands(ci: CanvasItem, rect: Rect2, n: int, rg: RandomNumberGenerator) -> void:
	var step := 820.0
	var y := rect.position.y + rg.randf_range(0.25, 0.4) * minf(step, rect.size.y)
	var k := 0
	while y < rect.end.y:
		var pts := PackedVector2Array()
		var low := PackedVector2Array()
		var parts := maxi(3, int(rect.size.x / 480.0))
		for i in parts + 1:
			var x := rect.position.x + rect.size.x * i / parts
			pts.append(Vector2(x, clampf(y + rg.randf_range(-95, 95), rect.position.y, rect.end.y)))
			low.append(Vector2(x, clampf(y + 240 + rg.randf_range(-70, 70), rect.position.y, rect.end.y)))
		var bottom := minf(y + step * 0.62, rect.end.y) if y + step * 0.62 < rect.end.y - 60.0 else rect.end.y
		for q in [[pts, COMIC_MID[n]], [low, COMIC_LOW[n]]]:
			for i in parts:   # по трапеции на кусок: ломаная с выступами в одну фигуру не всегда триангулируется
				var a: Vector2 = q[0][i]
				var b: Vector2 = q[0][i + 1]
				if a.y < bottom - 1.0 and b.y < bottom - 1.0:
					ci.draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, bottom), Vector2(a.x, bottom)]), q[1])
		y += step
		k += 1


## Дорога через поле: у «Сочной» грунтовая с колеями, у «Настольной» — мелом по сукну. Только вид, ехать не мешает.
const ROAD := [["a97842", "e2b777", "efcd94", "c99a5c"], ["a3562e", "d98a50", "eaad6c", "b56a38"], ["8fb8d8", "e6f4fc", "f7fcff", "a9cfe6"]]

func _road(ci: CanvasItem, rect: Rect2, n: int, rg: RandomNumberGenerator) -> void:
	for j in clampi(int(rect.size.y / 1100.0), 1, 4):
		var base := rect.position.y + rect.size.y * (j + rg.randf_range(0.35, 0.65)) / clampi(int(rect.size.y / 1100.0), 1, 4)
		var amp := minf(150.0, rect.size.y * 0.2)
		var w := rg.randf_range(0.0024, 0.0042)
		var ph := rg.randf() * TAU
		var from := rect.position.x if style == "table" else rect.position.x - (OUTSIDE if rect.size.x <= 1700.0 else 0.0)
		var to := rect.end.x + rect.position.x - from
		var line := PackedVector2Array()
		var x := from
		while x <= to + 0.1:
			line.append(Vector2(x, base + amp * sin(x * w + ph) + amp * 0.35 * sin(x * w * 2.3 + ph * 2.0)))
			x += (to - from) / 90.0
		if style == "table":
			ci.draw_polyline(line, Color("f3e2b8", 0.13), 84.0)
			for i in range(0, line.size() - 1, 2):
				ci.draw_line(line[i], line[i + 1], Color("f3e2b8", 0.6), 2.5)
			continue
		var c: Array = ROAD[n]
		ci.draw_polyline(line, Color(c[0]), 92.0, true)
		ci.draw_polyline(line, Color(c[1]), 80.0, true)
		ci.draw_polyline(line, Color(c[2], 0.6), 44.0)
		for off in [-20.0, 20.0]:
			for i in range(0, line.size() - 1, 2):
				ci.draw_line(line[i] + Vector2(0, off), line[i + 1] + Vector2(0, off), Color(c[3]), 4.5)


## Стена: NinePatchRect (поля 8 игровых px) + тень.
func make_wall(r: Rect2) -> Control:
	if pop:
		var pw: Control = PopWall.new()
		pw.size = r.size
		return pw
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := ColorRect.new()
	sh.color = Color(0, 0, 0, 0.35)
	sh.position = Vector2(8, 10)
	sh.size = r.size
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(sh)
	var np := NinePatchRect.new()
	np.texture = tex("wall_block")
	var s := scale_of("wall_block")
	var m := int(round(8.0 / s))
	np.patch_margin_left = m
	np.patch_margin_right = m
	np.patch_margin_top = m
	np.patch_margin_bottom = m
	np.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	np.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	np.size = r.size / s
	np.scale = Vector2(s, s)
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(np)
	return holder


func has_part(part: String) -> bool:
	return tex(part) != null


## Часть с запасным вариантом, пока нет своего спрайта.
func part_or(part: String, fallback: String) -> String:
	return part if has_part(part) else fallback


func icon(card_id: String) -> Texture2D:
	var id := card_id
	if has_part("icon_" + card_id):
		return tex("icon_" + card_id)
	if card_id.begins_with("syn_"):
		var c: Dictionary = Cards.get_card(card_id)
		id = c.get("needs", ["twin"])[0]
	elif card_id.begins_with("tk_"):   # у событий и реликвий «Похода» картинки общие с похожими карточками
		id = Cards.get_card(card_id).get("icon", card_id)
	return tex("icon_" + id)


## Цвета нарисованных кодом полей (гонки, футбол, гора) в неоновом стиле: обычный цвет → неоновый.
const NEON_TONES := {
	# гонки: асфальт, поребрик, газон, трибуна, покрышки, деревья, грязь, лёд, трамплин, валун
	"3a3d44": "191838", "d8443a": "ff3d8b", "f2f2f2": "2b2560", "2f5a33": "14283f", "3c6e3f": "112a3c", "427a45": "143346",
	"5a5f6b": "2a2758", "3e424b": "7a6bff", "1d1f24": "0d0c1e", "2d6a34": "0f5a5a", "3f8a45": "123044", "6b4a2b": "4a1f3e",
	"543820": "6b2c56", "a9d8ee": "2a6f9e", "2a2f3a": "1c1a44", "6f7685": "3a3580", "9aa3b5": "6a5cff", "4a4038": "ff5a9e",
	"8a7560": "3b2050", "3a3028": "ff5a9e", "5e4e3e": "ff5a9e",
	# футбол: бортик, полосы газона, сетка ворот, контуры
	"3a4150": "191838", "4d5668": "2a2758", "48974e": "163c52", "1d2430": "0d0c1e", "14181f": "0b0a1a", "232935": "7a6bff",
	# гора: насыпь
	"2a2119": "0f0d26", "8a6b45": "2a2262", "9d7c52": "382e80", "b39163": "4a3da6",
}


## То же для «Сочной»: ярче трава, теплее асфальт, контуры сливовые.
const POP_TONES := {
	"3a3d44": "5b5470", "d8443a": "ff5148", "2f5a33": "5fae3c", "3c6e3f": "7dc44b", "427a45": "86cc52", "5a5f6b": "7b7394", "3e424b": "4a4262",
	"1d1f24": "2a1836", "2d6a34": "3f9a45", "3f8a45": "5cbf4f", "6b4a2b": "c68a4c", "543820": "a86f38", "a9d8ee": "b9e6fb", "2a2f3a": "3d3459",
	"6f7685": "8d86ab", "9aa3b5": "c3cbe0", "4a4038": "2a1836", "8a7560": "d9cdbd", "3a3028": "2a1836", "5e4e3e": "8a6a70",
	"3a4150": "5b4b8a", "4d5668": "6d5ca3", "48974e": "8ad257", "1d2430": "2a1836", "14181f": "2a1836", "232935": "3d3459",
	"2a2119": "2a1836", "8a6b45": "d9a763", "9d7c52": "e8bd7d", "b39163": "f3d49c",
}


## Чем «Комикс» и «Настольная» отличаются от «Сочной»: чёрная тушь и яркие заливки; сукно, мел и дерево.
const OWN_TONES := {
	"comic": {"3a3d44": "8f8aa8", "d8443a": "ff3b30", "2f5a33": "ffab2e", "3c6e3f": "ffc53d", "427a45": "ffdf7a", "5a5f6b": "b9b4cf", "3e424b": "17120f",
		"1d1f24": "17120f", "2d6a34": "17120f", "3f8a45": "19b36b", "6b4a2b": "c9793a", "543820": "17120f", "a9d8ee": "7fe3ff", "2a2f3a": "3b3550",
		"4a4038": "17120f", "8a7560": "ffffff", "3a3028": "17120f", "5e4e3e": "8f8aa8", "3a4150": "7a4dff", "4d5668": "9a78ff", "48974e": "39c46a",
		"1d2430": "17120f", "14181f": "17120f", "232935": "17120f", "2a2119": "17120f", "8a6b45": "ff8a00", "9d7c52": "ffb000", "b39163": "ffd400"},
	"table": {"3a3d44": "6b4a32", "d8443a": "d8432f", "f2f2f2": "fff4dc", "2f5a33": "2f6f58", "3c6e3f": "38795f", "427a45": "3f8a6c", "5a5f6b": "8a6444", "3e424b": "3a241a",
		"1d1f24": "2a1408", "2d6a34": "3a5a2c", "3f8a45": "5f8c3f", "6b4a2b": "a06f45", "543820": "7a4f2c", "a9d8ee": "9cc4d6", "2a2f3a": "54382a",
		"6f7685": "a98a63", "9aa3b5": "e9c48e", "4a4038": "2a1408", "8a7560": "e9c48e", "3a3028": "2a1408", "5e4e3e": "a06f45",
		"3a4150": "8a5a36", "4d5668": "a06f45", "48974e": "45937a", "1d2430": "2a1408", "14181f": "2a1408", "232935": "54382a",
		"2a2119": "2a1408", "8a6b45": "b98a52", "9d7c52": "d3a469", "b39163": "e9c48e"},
}


func tone(hex: String) -> Color:
	if pop and POP_TONES.has(hex):
		return Color((OWN_TONES.get(style, {}) as Dictionary).get(hex, POP_TONES[hex]))
	if style == "neon" and NEON_TONES.has(hex):
		return Color(NEON_TONES[hex])
	return Color(hex)
