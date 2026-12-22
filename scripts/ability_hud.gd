extends Control
## Плашка способности внизу экрана: «ПКМ / E — Блок» и полоска перезарядки.

var game: Node


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	var t: Node2D = game.tanks.get(multiplayer.get_unique_id())
	if t == null or t.dead or (game.siege_panel != null and game.siege_panel.visible):
		return
	# «Футбол» и «Царь горы»: поле занимает весь экран — плашка не прячет мяч и свой танк
	var sm: Node2D = game.score_mode()
	modulate.a = 0.2 if sm and sm.under_hud(get_global_rect().grow(16.0)) else 1.0
	if game.race.on and game.mode == "duel":
		var rr := Rect2(Vector2(-60, 0), size + Vector2(120, 0))
		var has: bool = not game.race.held.get(t.peer_id, []).is_empty()
		draw_rect(rr, Color(0, 0, 0, 0.55))
		draw_rect(rr, Color(1.0, 0.85, 0.4) if has else Color(1, 1, 1, 0.35), false, 2.0)
		var f0 := ThemeDB.fallback_font
		var tx: String = game.race.item_text()
		draw_string_outline(f0, Vector2(-60, 28), tx, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 18, 4, Color.BLACK)
		draw_string(f0, Vector2(-60, 28), tx, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 18, Color.WHITE if has else Color(1, 1, 1, 0.6))
		return
	var ab := str(t.st.get("ability", "block"))
	if not Cards.ABILITIES.has(ab):
		return
	var full: float = float(Cards.ABILITIES[ab][1]) * float(t.st.get("ab_cd_mult", 1.0))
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
	var txt: String = tr("ПКМ / E — %s") % tr(Cards.ABILITIES[ab][0])
	if not ready:
		txt += "  %.1f" % t.ability_cd
	draw_string_outline(font, Vector2(0, 28), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, 4, Color.BLACK)
	draw_string(font, Vector2(0, 28), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color.WHITE if ready else Color(1, 1, 1, 0.6))
