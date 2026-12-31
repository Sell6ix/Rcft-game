extends StyleBox
## Лицо кнопки. Рисует себя по текущему стилю графики, поэтому при смене стиля кнопку не пересобирают:
## «Сочная» — глянцевая плитка, «Комикс» — косая плашка с тушью, «Настольная» — деревянная дощечка, остальные — прежний вид.

const PLANK := preload("res://art/ui/plank.png")

var bg := Color.WHITE       # цвет, который просит экран
var state := "normal"       # normal | hover | pressed | on (выбрана) | disabled | focus
var bar := false            # крупная цветная кнопка меню; false — обычная кнопка, «чип»
var slant := false          # «Комикс»: косая плашка
var border := Color(1, 1, 1, 0.22)   # прежние стили
var radius := 10
var width := 2


## Цвет кнопки в стиле: серо-синие кнопки прежнего меню становятся нейтральными, остальные — ярче.
static func tint(c: Color) -> Color:
	var grey := c.s < 0.32 or (c.v < 0.35 and c.h > 0.55 and c.h < 0.68)
	match Art.style:
		"comic":
			if grey:
				return Color.WHITE
			if c.h > 0.62 and c.h < 0.88:   # на сиреневом чёрные буквы читаются, на густо-фиолетовом нет
				return Color.from_hsv(c.h, 0.42, 1.0)
			return Color.from_hsv(c.h, 0.78 if c.h > 0.2 and c.h < 0.45 else 0.85, 0.82 if c.h > 0.2 and c.h < 0.45 else 1.0) if c.h > 0.03 and c.h < 0.97 else Color("ff5a4a")
		"table":
			if not grey and c.h > 0.62 and c.h < 0.88:
				return Color.from_hsv(c.h, 0.36, 0.92)
			return Color("e9c48e") if grey else Color.from_hsv(c.h, clampf(c.s, 0.5, 0.68), clampf(c.v, 0.78, 0.9))
		"pop":
			return Color("5b6a9a") if grey else Color.from_hsv(c.h, clampf(c.s, 0.62, 0.85), clampf(c.v, 0.72, 0.92))
	return c


## Цвет надписи на такой кнопке.
static func ink_on(c: Color) -> Color:
	match Art.style:
		"comic": return Color("17120f")
		"table": return Color("2e1608")
	return Color.WHITE


func _draw(ci: RID, r: Rect2) -> void:
	if not Art.pop:
		_old(ci, r)
		return
	if state == "focus":
		return
	var c := tint(bg) if state != "on" else {"comic": Color("ffd400"), "table": Color("f0b62e"), "pop": Color("ff9a2f")}[Art.style] as Color
	var down := state == "pressed"
	if state == "hover":
		c = c.lightened(0.18) if c != Color.WHITE else Color("fff3a8")
	var f := StyleBoxFlat.new()
	f.anti_aliasing = true
	match Art.style:
		"comic":
			var w := 3 if r.size.y < 44.0 else 4
			var off := Vector2(4, 5) if r.size.y >= 44.0 else Vector2(3, 3)
			if slant and r.size.x > r.size.y * 1.7:
				f.skew = Vector2(0.12, 0.0)
				r = r.grow_individual(-r.size.y * 0.06, 0, -r.size.y * 0.06 - off.x, -off.y)
			else:
				r = r.grow_individual(0, 0, -off.x, -off.y)
			if state == "disabled":
				c = c.lerp(Color("8f8aa8"), 0.65)
			f.bg_color = Color("17120f")
			if not down and state != "disabled":
				f.draw(ci, Rect2(r.position + off, r.size))
			f.bg_color = c
			f.border_color = Color("17120f")
			f.set_border_width_all(w)
			f.draw(ci, Rect2(r.position + (off * 0.7 if down else Vector2.ZERO), r.size))
		"table":
			f.bg_color = Color(0.09, 0.04, 0.01, 0.0)
			f.shadow_color = Color(0.09, 0.04, 0.01, 0.5)
			f.shadow_size = 5
			f.shadow_offset = Vector2(3, 4)
			f.set_corner_radius_all(9)
			if state != "disabled" and not down:
				f.draw(ci, r.grow(-1.0))
			if state == "disabled":
				c = c.lerp(Color("6d5440"), 0.6)
			if down:
				c = c.darkened(0.14)
				r.position += Vector2(1, 2)
			var m := minf(18.0, minf(r.size.x, r.size.y) * 0.32)
			_nine(ci, r, m, c)
		_:
			var rad := int(clampf(r.size.y * 0.3, 8.0, 18.0))
			f.set_corner_radius_all(rad)
			if state == "disabled":
				c = c.lerp(Color("4a4668"), 0.6)
			f.bg_color = Color("20203f")
			if not down:
				f.shadow_color = Color(0.1, 0.08, 0.2, 0.35)
				f.shadow_size = 2
				f.shadow_offset = Vector2(0, 4)
			f.draw(ci, r)
			f.shadow_size = 0
			var i := r.grow(-3.0)
			f.set_corner_radius_all(rad - 3)
			f.bg_color = c.darkened(0.24)
			f.draw(ci, i)
			f.bg_color = c
			f.draw(ci, i.grow_individual(0, 0, 0, -minf(6.0, i.size.y * 0.13) if not down else 0.0))
			var h := StyleBoxFlat.new()
			h.bg_color = Color(1, 1, 1, 0.32)
			h.set_corner_radius_all(3)
			h.draw(ci, Rect2(i.position + Vector2(rad * 0.6, 2), Vector2(maxf(4.0, i.size.x - rad * 1.2), 3)))


func _nine(ci: RID, r: Rect2, d: float, c: Color) -> void:
	var t := PLANK.get_rid()
	var s := PLANK.get_size()
	var m := 20.0
	var sx := [0.0, m, s.x - m, s.x]
	var sy := [0.0, m, s.y - m, s.y]
	var dx := [r.position.x, r.position.x + d, r.end.x - d, r.end.x]
	var dy := [r.position.y, r.position.y + d, r.end.y - d, r.end.y]
	for i in 3:
		for j in 3:
			RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j]), t,
				Rect2(sx[i], sy[j], sx[i + 1] - sx[i], sy[j + 1] - sy[j]), c)


func _old(ci: RID, r: Rect2) -> void:
	var f := StyleBoxFlat.new()
	f.set_corner_radius_all(radius)
	f.anti_aliasing = true
	if bar:
		f.bg_color = bg.lightened(0.15) if state == "hover" else (bg.darkened(0.1) if state == "pressed" else (bg.darkened(0.35) if state == "disabled" else bg))
		f.border_color = Color(1, 1, 1, 0.5) if state == "hover" else Color(1, 1, 1, 0.22)
		f.set_border_width_all(2)
		f.shadow_color = Color(0, 0, 0, 0.45)
		f.shadow_size = 6
		f.shadow_offset = Vector2(0, 4)
	else:
		f.bg_color = bg
		f.border_color = border
		f.set_border_width_all(width)
	f.draw(ci, r)
