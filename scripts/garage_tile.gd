extends Button
## Плитка гаража: танк игрока с одной заменённой деталью, под ним название. Рисуется один раз.

const TankScript := preload("res://scripts/tank.gd")
const Look := preload("res://scripts/look.gd")
const LookFx := preload("res://scripts/look_fx.gd")
const Pal := preload("res://scripts/look_pal.gd")
const LookWin := preload("res://scripts/look_win.gd")
const TokenTag := preload("res://scripts/token_tag.gd")
const Controls := preload("res://scripts/controls.gd")
const SIZE := Vector2(104, 96)

var _w: float = 104.0   # ширина плитки
var _key := ""
var _id := ""
var _title := ""


func setup(key: String, id: String, title: String, selected: bool) -> void:
	_key = key
	_id = id
	_title = title
	var open := Profile.is_unlocked(id)
	if Controls.touch:
		_w = 110.0   # семь плиток в ряд ещё помещаются
	custom_minimum_size = Vector2(_w, SIZE.y)
	focus_mode = Control.FOCUS_NONE
	toggle_mode = true
	button_pressed = selected
	disabled = not open
	clip_contents = true
	var l := Label.new()
	l.text = title if open else tr("ур. %d") % Profile.unlock_level(id)
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -24
	l.offset_bottom = -4
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", _font_size(l.text))
	l.add_theme_color_override("font_outline_color", Color(0.09, 0.1, 0.14))   # подпись лежит поверх танка
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	if not open:
		tooltip_text = title
	var item := key + "/" + id
	if open and Profile.ShopItems.ITEMS.has(item) and not Profile.owns(item):
		var tag: Control = TokenTag.new()
		tag.setup(Profile.ShopItems.ITEMS[item], 13, true)
		tag.position = Vector2(_w - tag.size.x - 4, 4)
		tag.z_index = 1
		add_child(tag)

	if key == "win" and id == "king":
		var win: Node2D = LookWin.new()
		win.start(id, Color(Profile.color), 0.8)
		win.t = 1.0
		win.set_process(false)
		win.position = Vector2(_w / 2, 62)
		add_child(win)
	elif key in ["flash", "boom"] and id != "std" or key == "win" and id not in ["std", "spin", "dance"]:
		var fx: Node2D = LookFx.new()
		seed(hash(id))
		fx.start(id, Color(Profile.color), key != "flash", 0.0, 0.55 if key != "flash" else 1.7)
		randomize()
		fx.still = true
		fx.t = fx.duration * (0.3 if key != "flash" else 0.45)
		fx.position = Vector2(_w / 2 - (26.0 if key == "flash" else 0.0), 40 if id != "ghost" else 52)
		add_child(fx)


## На телефоне подпись крупнее: 13 точек там около миллиметра. Длинное название чуть меньше, чтобы влезло в плитку.
func _font_size(text: String) -> int:
	if not Controls.touch:
		return 13
	var n := 18
	while n > 13 and ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x > _w - 2.0:
		n -= 1
	return n


func _draw() -> void:
	var a := 1.0 if not disabled else 0.35
	var c := Vector2(_w / 2, 28 if _key == "rear" else 38)
	var paint := Color(Profile.color)
	var acc := Look.accent(paint, Profile.cos)
	match _key:
		"pal":
			if _id != "none":
				Pal.draw_pal(self, c, -0.35, 2.2, paint, Profile.cos.merged({"pal": _id}, true), 0.0)
			return
		"win":
			if _id == "king":
				c.y += 14
			draw_look(self, c, 0.9, -PI / 2 - (0.5 if _id == "dance" else 0.0), -PI / 2 + (0.5 if _id == "dance" else 0.0), paint, Profile.skin, Profile.cos, a)
			if _id in ["spin", "dance"]:
				for i in 2:
					var from := i * PI + (0.4 if _id == "spin" else -0.5)
					var to := from + (2.0 if _id == "spin" else 1.0)
					draw_arc(c, 32.0, from, to, 16, Color(1, 1, 1, 0.8), 3.0)
					var tip := c + Vector2.from_angle(to) * 32.0
					var fw := Vector2.from_angle(to + PI / 2)
					draw_colored_polygon(PackedVector2Array([tip + fw * 8.0, tip + fw.orthogonal() * 6.0, tip - fw.orthogonal() * 6.0]), Color(1, 1, 1, 0.8))
			return
		"flash", "boom":
			if _id == "std":
				Art.draw_anim(self, "fx_muzzle" if _key == "flash" else "fx_explosion", c, 0.0, 1.3 if _key == "flash" else 0.9, 0.3)
			return
		"exhaust":
			var ec := Look.exhaust_color(_id)
			for i in 4:
				draw_circle(c + Vector2(14 - i * 11, sin(i * 2.0) * 2.0), 11.0 - i * 2.2, Color(ec, ec.a * (1.0 - i * 0.2) * a))
			return
		"trail":
			draw_rect(Rect2(4, 10, _w - 8, 60), Color("8a9a72"))   # на земле следы видно, на тёмной плитке — нет
			var tr_node = preload("res://scripts/tracks.gd")
			for i in 11:
				var x := 6.0 + i * 8.5
				for y in [26.0, 50.0]:
					var seg := [Vector2(x, y), Vector2(x + 8.5, y), 0.0, _id, acc, i]
					if _id == "std":
						draw_line(seg[0], seg[1], Color(0, 0, 0, 0.45), 6.0)
					else:
						tr_node.draw_own(self, seg, 1.0)
			return
	var cos: Dictionary = Profile.cos.duplicate()
	var skin := Profile.skin
	if _key == "skin":
		skin = _id
	else:
		cos[_key] = _id
	if _key == "emblem":
		cos["deco"] = "none"     # украшение закрыло бы эмблему
	if _key == "body":
		cos["rear"] = "none"
	draw_look(self, c, 1.1 if _key == "rear" else (0.95 if _key == "glow" else 1.35), -PI / 2 if _key == "rear" else (0.0 if _key in ["muz", "tower"] else -0.35), 0.0 if _key in ["muz", "tower"] else -0.35, paint, skin, cos, a)


## Танк для гаража в текущем стиле графики.
static func draw_look(ci: CanvasItem, at: Vector2, k: float, rot: float, tur: float, paint: Color, skin: String, cos: Dictionary, a := 1.0) -> void:
	if skin == "gold":
		paint = Color("e6b422")
	if Art.enabled():
		Look.draw_tank(ci, at, rot, tur, 0.0, k, paint, skin, cos)
	else:
		TankScript.draw_hull(ci, paint, skin, "", tur - rot, 5.0, cos, Transform2D(rot, Vector2(k, k), 0.0, at))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if a < 1.0:
		ci.draw_rect(Rect2(Vector2.ZERO, Vector2(110.0 if Controls.touch else SIZE.x, SIZE.y)), Color(0.07, 0.09, 0.13, 1.0 - a))
