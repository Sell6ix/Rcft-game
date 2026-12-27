extends Control
## Полоса здоровья босса вверху экрана: имя, подсказка, засечки фаз. У «Близнецов» — две полосы рядом.

const W := 430.0
const H := 14.0

var game: Node
var _shown: Dictionary = {}   # id -> плавно догоняющее здоровье


func _process(delta: float) -> void:
	var b: Node = game.arena.boss
	visible = game.mode == "arena" and not b.info.is_empty() and game.phase == game.Phase.FIGHT and not game.card_screen_open()
	if not visible:
		_shown.clear()
		return
	for id in b.info:
		if game.tanks.has(id):
			var k: float = clampf(game.tanks[id].hp / float(game.tanks[id].st["max_hp"]), 0.0, 1.0)
			_shown[id] = move_toward(float(_shown.get(id, k)), k, delta * 0.35) if float(_shown.get(id, k)) > k else k
	queue_redraw()


func _draw() -> void:
	var b: Node = game.arena.boss
	var groups: Dictionary = {}
	for id in b.info:
		if not b.info[id].has("own") and game.tanks.has(id):
			var g: int = b.info[id].get("group", 0)
			if not groups.has(g):
				groups[g] = []
			groups[g].append(id)
	var y := 0.0
	var font := ThemeDB.fallback_font
	for g in groups:
		var ids: Array = groups[g]
		if ids.all(func(x): return game.tanks[x].dead):
			continue
		var kind: String = b.info[ids[0]]["kind"]
		var kd: Dictionary = b.KINDS["twins" if kind.begins_with("twin_") else kind]
		draw_string_outline(font, Vector2(0, y + 15), tr(kd["name"]), HORIZONTAL_ALIGNMENT_CENTER, W, 17, 6, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(0, y + 15), tr(kd["name"]), HORIZONTAL_ALIGNMENT_CENTER, W, 17, Color.WHITE)
		var w := (W - 8.0 * (ids.size() - 1)) / ids.size()
		for i in ids.size():
			_bar(b, ids[i], Rect2(i * (w + 8.0), y + 21, w, H), kd)
		if b.info[ids[0]]["phase"] == 0:
			var hs := 14
			draw_string_outline(font, Vector2(-100, y + 52), tr(kd["hint"]), HORIZONTAL_ALIGNMENT_CENTER, W + 200.0, hs, 5, Color(0, 0, 0, 0.9))
			draw_string(font, Vector2(-100, y + 52), tr(kd["hint"]), HORIZONTAL_ALIGNMENT_CENTER, W + 200.0, hs, Color("ffe9a8"))
			y += 20.0
		y += 42.0


func _bar(b: Node, id: int, r: Rect2, kd: Dictionary) -> void:
	var t: Node2D = game.tanks[id]
	var k: float = 0.0 if t.dead else clampf(t.hp / float(t.st["max_hp"]), 0.0, 1.0)
	var col: Color = b.TWIN_COLORS.get(b.info[id]["kind"], Color("e0453f"))
	draw_rect(r.grow(3.0), Color(0, 0, 0, 0.85))
	draw_rect(r, Color(0.2, 0.17, 0.22))
	draw_rect(Rect2(r.position, Vector2(r.size.x * float(_shown.get(id, k)), r.size.y)), Color(1, 1, 1, 0.75))
	draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), col)
	draw_rect(Rect2(r.position, Vector2(r.size.x * k, 4)), Color(1, 1, 1, 0.28))
	if not b.info[id].has("mate"):
		for e in kd["phases"]:
			draw_rect(Rect2(r.position + Vector2(r.size.x * float(e) - 1.5, -2), Vector2(3, r.size.y + 4)), Color(0, 0, 0, 0.9))
	if b.untouchable(id) and not t.dead:
		draw_rect(r, Color(0.55, 0.8, 1.0, 0.45))   # сейчас неуязвим
		draw_rect(r.grow(1.0), Color("bfe8ff"), false, 2.0)
	elif b.act(id) == "stun":
		draw_rect(r.grow(1.0), Color("ffd84a"), false, 2.5)
