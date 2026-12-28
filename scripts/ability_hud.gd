extends Control
## Плашка способности внизу экрана: «ПКМ / E — Блок» и полоска перезарядки.
## В «Гонках» — слоты предметов: крупный сработает следующим, мелкие ждут очереди.

var game: Node


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	var t: Node2D = game.tanks.get(multiplayer.get_unique_id())
	if (game.ControlsScript.touch and not game.ControlsScript.pad) or game.cannon.on or t == null or t.dead or (game.siege_panel != null and game.siege_panel.visible):
		return
	# поле видно целиком или камера упёрлась в край карты — плашка не прячет танки и мяч
	var sm: Node2D = game.score_mode()
	var r0 := get_global_rect().grow(16.0)
	modulate.a = 0.2 if game.tank_under(r0) or (sm and sm.under_hud(r0)) else 1.0
	if game.race.on and game.mode == "duel":
		_draw_race(t)
		return
	var ab := str(t.st.get("ability", "block"))
	if not Cards.ABILITIES.has(ab):
		return
	var full: float = Cards.ability_cooldown(t.st, ab)
	var k: float = 1.0 - clampf(t.ability_cd / maxf(full, 0.01), 0.0, 1.0)
	var ready: bool = t.ability_cd <= 0.0
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0, 0, 0, 0.55))
	draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), Color(0.25, 0.8, 0.7, 0.55) if ready else Color(0.3, 0.45, 0.6, 0.5))
	draw_rect(r, Color(0.6, 1.0, 0.9) if ready else Color(1, 1, 1, 0.35), false, 2.0)
	var font := ThemeDB.fallback_font
	var ic: Texture2D = Art.icon("ab_" + ab) if Art.enabled() else null
	if ic:
		draw_texture_rect(ic, Rect2(-44, 0, 40, 40), false, Color.WHITE if ready else Color(1, 1, 1, 0.5))
	var txt: String = game.ControlsScript.kt("ПКМ / E — %s") % tr(Cards.ABILITIES[ab][0])
	if not ready:
		txt += "  %.1f" % t.ability_cd
	draw_string_outline(font, Vector2(0, 28), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, 4, Color.BLACK)
	draw_string(font, Vector2(0, 28), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color.WHITE if ready else Color(1, 1, 1, 0.6))


func _draw_race(t: Node2D) -> void:
	var held: Array = game.race.held.get(t.peer_id, [])
	var slots: int = maxi(1 + int(t.st.get("item_slots", 0)), held.size())
	var big := 60.0
	var small := 42.0
	var gap := 8.0
	var bottom := size.y
	var x := (size.x - big - (slots - 1) * (small + gap)) / 2.0
	for i in (0 if game.race.kind == "tt" else slots):   # на время предметов нет — пустой ячейки тоже
		var s := big if i == 0 else small
		_draw_slot(Rect2(x, bottom - s, s, s), str(held[i]) if i < held.size() else "", i == 0)
		x += s + gap
	var font := ThemeDB.fallback_font
	var y := bottom - big - 9.0
	var tx: String = game.race.item_text()
	draw_string_outline(font, Vector2(-140, y), tx, HORIZONTAL_ALIGNMENT_CENTER, size.x + 280, 18, 6, Color.BLACK)
	draw_string(font, Vector2(-140, y), tx, HORIZONTAL_ALIGNMENT_CENTER, size.x + 280, 18, Color(1, 1, 1, 0.75) if held.is_empty() else Color.WHITE)


func _draw_slot(r: Rect2, item: String, main_slot: bool) -> void:
	var col := Color(1, 1, 1, 0.35)
	if item != "":
		col = game.race.ITEMS[item][1]
	draw_rect(r, Color(0, 0, 0, 0.6))
	if item != "":
		draw_rect(r, Color(col, 0.22))
		var ic: Texture2D = Art.icon("item_" + item)
		if ic:
			draw_texture_rect(ic, r.grow(-4), false, Color.WHITE if main_slot else Color(1, 1, 1, 0.85))
		else:
			draw_circle(r.get_center(), r.size.x * 0.3, col)
	draw_rect(r, col, false, 3.0 if main_slot else 2.0)
