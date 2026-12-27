extends Node
## Спрайты из art/sprites/<стиль>/. Стиль: cartoon | pixel | classic (простые фигуры без спрайтов).
## Все функции рисования принимают CanvasItem и рисуют в его локальных координатах.

signal style_changed

const ROOT := "res://art/sprites"
const SHADOW := Vector2(4, 5)

var style := "cartoon"
var manifest: Dictionary = {}
var _cache: Dictionary = {}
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
	_cache.clear()
	_parts.clear()
	_queue = manifest.get(style, {}).keys()
	set_process(not _queue.is_empty())
	var vp := get_tree().root
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST if style == "pixel" else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	style_changed.emit()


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
func _style_of(part: String) -> String:
	if style == "classic" and part.get_slice("_", 0) in ["rear", "decal", "deco", "pal", "spal", "sdeco", "srear", "sdecal"]:
		return "cartoon"
	return style


## Маска раскраски (240×192, поле корпуса 80×64 игровых px, центр посередине). idx: 0 — второй цвет, 1 — третий.
func pattern(skin: String, idx: int) -> Texture2D:
	var key := "pattern/%s/%d" % [skin, idx]
	if not _cache.has(key):
		var path := "res://art/patterns/%s_%s.png" % [skin, "ab"[idx]]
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
		var path := "%s/%s/%s" % [ROOT, _style_of(part), file]
		if ResourceLoader.exists(path):
			t = load(path)
	_cache[key] = t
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
		ci.draw_set_transform(pos + (SHADOW * k).rotated(-frame_rot), rot, Vector2(s, s))
		ci.draw_texture(pt[1], -pv, Color(0, 0, 0, 0.33 * modulate.a))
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
func draw_floor(ci: CanvasItem, rect: Rect2) -> void:
	var t := tex("floor_tile")
	if t == null:
		return
	var s := scale_of("floor_tile")
	ci.draw_set_transform(rect.position, 0.0, Vector2(s, s))
	ci.draw_texture_rect(t, Rect2(Vector2.ZERO, rect.size / s), true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Стена: NinePatchRect (поля 8 игровых px) + тень.
func make_wall(r: Rect2) -> Control:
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
	return tex("icon_" + id)
