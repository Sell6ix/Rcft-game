## Проверка размеров для телефона: --pad-test --touch-audit обходит все экраны и печатает мелкие
## кнопки и надписи. Считаем в миллиметрах на телефоне 6.5″ (экран 68 мм в высоту).

const PHONE_MM := 68.0
const BTN_MM := 4.4      # меньше пальцем не попасть с первого раза
const TEXT_MM := 1.45    # кегль: мельче не прочитать с вытянутой руки


static func run(name: String, root: Node, vp: Viewport) -> void:
	var k := PHONE_MM / vp.get_visible_rect().size.y
	var seen := {}
	_walk(root, vp.get_visible_rect(), k, func(kind: String, c: Control, mm: float, text: String) -> void:
		var key := "%s %.1f мм «%s»" % [kind, mm, text.replace("\n", " ").left(40)]
		if not seen.has(key):
			seen[key] = true
			print("[audit] %s: %s" % [name, key]))


static func _walk(n: Node, view: Rect2, k: float, out: Callable) -> void:
	for c in n.get_children():
		if c is CanvasItem and not c.visible:
			continue
		if c is Control:
			var xf: Transform2D = c.get_global_transform_with_canvas()
			var r := Rect2(xf.origin, c.size * xf.get_scale())
			if not view.intersects(r) or c.modulate.a < 0.05:
				continue
			var t: String = c.text if (c is Button or c is Label or c is LineEdit) else ""
			if c is Button or c is Slider or c is LineEdit:
				var side := minf(r.size.x, r.size.y) * k
				if side < BTN_MM and not (c is Button and c.disabled) and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
					out.call("кнопка", c, side, t if t != "" else str(c.name))
			if t != "" and (c is Label or c is Button):
				var fs: float = c.get_theme_font_size("font_size") * xf.get_scale().y * k
				if fs < TEXT_MM:
					out.call("текст", c, fs, t)
		_walk(c, view, k, out)
