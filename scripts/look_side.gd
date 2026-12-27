extends RefCounted
## Вид танка в «Канонаде» (сбоку): раскраска, цвет ствола, наклейки, номер, эмблема, украшения, подсветка.
## Форма корпуса и башни здесь у всех одна. Картинки sdeco_*, srear_*, sdecal_*: 0,0 — земля под серединой танка.

const Look := preload("res://scripts/look.gd")
const DOME := -20.7      # на этой высоте башня переходит в корпус


## foot — земля под танком, pivot — ось ствола, a — угол ствола, k — масштаб.
static func draw(ci: CanvasItem, foot: Vector2, tilt: float, pivot: Vector2, a: float, k: float, paint: Color, skin: String, c: Dictionary, mod: Color, dead: bool) -> void:
	var flip := cos(a) < 0.0
	var acc := Look.accent(paint, c)
	if skin == "gold" and not dead:
		paint = Color("e6b422")
	var tower := paint
	var tower_col := str(c.get("tower_col", "main")) if not dead else "main"
	match tower_col:
		"second": tower = acc
		"third": tower = Look.accent2(paint, c)
	var body := Vector2(-k if flip else k, k)
	var gun := Vector2(k, -k if flip else k)
	var rear := str(c.get("rear", "none"))
	if not dead:
		Look.draw_glow(ci, foot, tilt, Vector2(1.15, 0.5) * k, paint, c)
		if rear in ["pennant", "balloon"]:
			ci.draw_set_transform_matrix(Transform2D(tilt, body, 0.0, foot) * Transform2D(0.0, Vector2(-10, -11)))
			Look._draw_flag(ci, rear, acc, -tilt if flip else tilt)
			ci.draw_set_transform(Vector2.ZERO)
		elif rear != "none":
			_part(ci, "srear_" + rear, foot, tilt, body, acc, mod)
	_part(ci, "side_barrel", pivot, a, gun, tower, mod)
	if not dead and str(c.get("muz", "none")) != "none":
		_part(ci, "muz_" + str(c["muz"]), pivot, a, gun, acc, mod)
	_part(ci, "side_hull", foot, tilt, body, paint, mod)
	if not dead:
		if tower != paint:
			_strip(ci, Art.tex("side_hull", "paint"), foot, tilt, body, -99.0, DOME, tower * mod)
		if skin != "plain":
			for i in 2:
				_strip(ci, Art.skin_tex("side_hull", skin, i), foot, tilt, body, -99.0 if tower_col == "skin" else DOME, 99.0, Look.skin_color(skin, i, paint, c))
		extras(ci, foot, tilt, k, flip, paint, acc, c, mod)


## Всё, что поверх корпуса; годится и для «простой» графики.
static func extras(ci: CanvasItem, foot: Vector2, tilt: float, k: float, flip: bool, paint: Color, acc: Color, c: Dictionary, mod: Color) -> void:
	var body := Vector2(-k if flip else k, k)
	var side := -1.0 if flip else 1.0
	if str(c.get("decal", "none")) != "none":
		_part(ci, "sdecal_" + str(c["decal"]), foot, tilt, body, acc, mod)
	# номер и эмблема не отражаются: иначе цифры и буквы читались бы задом наперёд
	if str(c.get("emblem", "none")) != "none":
		ci.draw_set_transform(foot + Vector2(3.0 * side, -17.0).rotated(tilt) * k, tilt, Vector2(k, k) * 0.8)
		Look.draw_emblem(ci, str(c["emblem"]), Look.accent2(paint, c), -PI / 2, str(c.get("own", "")))
		ci.draw_set_transform(Vector2.ZERO)
	var num := int(c.get("num", -1))
	if num >= 0:
		var font := ThemeDB.fallback_font
		ci.draw_set_transform(foot + Vector2(-13.0 * side, -16.0).rotated(tilt) * k, tilt, Vector2(k, k) * 0.27)
		ci.draw_string_outline(font, Vector2(-40, 14), str(num), HORIZONTAL_ALIGNMENT_CENTER, 80, 40, 14, Color(0.08, 0.07, 0.1))
		ci.draw_string(font, Vector2(-40, 14), str(num), HORIZONTAL_ALIGNMENT_CENTER, 80, 40, Color.WHITE)
		ci.draw_set_transform(Vector2.ZERO)
	var deco := str(c.get("deco", "none"))
	if deco != "none":
		var sc := body
		if deco == "propeller":
			sc.x *= 0.25 + 0.75 * absf(sin(Time.get_ticks_msec() / 60.0))
		_part(ci, "sdeco_" + deco, foot, tilt, sc, acc, mod)
		if deco == "siren":
			var red := fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.3
			var p := foot + Vector2((-4.0 if red else 2.0) * side, -39.0).rotated(tilt) * k
			ci.draw_circle(p, 8.0 * k, Color(1.0, 0.25, 0.2, 0.4) if red else Color(0.3, 0.6, 1.0, 0.4))


static func _part(ci: CanvasItem, part: String, at: Vector2, rot: float, sc: Vector2, paint: Color, mod: Color) -> void:
	var s := Art.scale_of(part)
	for layer in ["base", "paint"]:
		var t := Art.tex(part, layer)
		if t:
			ci.draw_set_transform_matrix(Transform2D(rot, sc * s, 0.0, at))
			ci.draw_texture(t, -Art.pivot(part), paint * mod if layer == "paint" else mod)
	ci.draw_set_transform(Vector2.ZERO)


## Полоса корпуса между высотами top и bottom: башня и корпус нарисованы одной картинкой.
static func _strip(ci: CanvasItem, t: Texture2D, at: Vector2, rot: float, sc: Vector2, top: float, bottom: float, col: Color) -> void:
	if t == null:
		return
	var s := Art.scale_of("side_hull")
	var pv := Art.pivot("side_hull")
	var y0 := clampf(roundf(pv.y + top / s), 0.0, t.get_height())
	var y1 := clampf(roundf(pv.y + bottom / s), 0.0, t.get_height())
	ci.draw_set_transform_matrix(Transform2D(rot, sc * s, 0.0, at))
	ci.draw_texture_rect_region(t, Rect2(-pv.x, y0 - pv.y, t.get_width(), y1 - y0), Rect2(0, y0, t.get_width(), y1 - y0), col)
	ci.draw_set_transform(Vector2.ZERO)
