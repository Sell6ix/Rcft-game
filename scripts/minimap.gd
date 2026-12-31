extends Control
## Миникарта арены: стены, ящики, танки. Вы — белый, лидер — с золотой рамкой.

const GROUND := {"pop": [Color("4f8f3a"), Color("b9814a"), Color("6f9fc4")], "comic": [Color("e09a1c"), Color("c9486c"), Color("3d93c4")], "table": [Color("235f4a"), Color("6d2f35"), Color("2c4a70")]}
const WALL := {"pop": Color("fff3d6"), "comic": Color.WHITE, "table": Color("e9c48e")}

var game: Node


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if game == null or game.mode != "arena":
		return
	var wr: Rect2 = game.world_rect
	var k := minf(size.x / wr.size.x, size.y / wr.size.y)
	var pop := Art.pop
	if pop:
		draw_rect(Rect2(Vector2.ZERO, wr.size * k).grow(4.0), Art.ink)
	draw_rect(Rect2(Vector2.ZERO, wr.size * k), Color(0.02, 0.03, 0.05, 0.9) if not pop else GROUND[Art.style][Art.ground])
	draw_rect(Rect2(Vector2.ZERO, wr.size * k), Color(1, 1, 1, 0.25), false, 1.0)
	for w in game.arena.wall_rects:
		draw_rect(Rect2(w.position * k, w.size * k), Color(1, 1, 1, 0.18) if not pop else WALL[Art.style])
	if game.arena.orbs_node:
		for id in game.arena.orbs_node.crates:
			draw_rect(Rect2(game.arena.orbs_node.crates[id][0] * k - Vector2(2, 2), Vector2(4, 4)), Color("7ee081"))
	var me: int = multiplayer.get_unique_id()
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if t.dead or game.arena.boss.hidden(id):
			continue
		var p: Vector2 = t.position * k
		if t.is_leader:
			draw_circle(p, 5.0, Color("ffd84a"))
		var c: Color = Color.WHITE if id == me else (t.color if not game.is_bot(id) else t.color.darkened(0.3))
		if game.arena.bosses.has(id):
			draw_circle(p, 7.0, Color(0, 0, 0, 0.8))
			draw_circle(p, 5.5, t.color.lightened(0.3))
			continue
		draw_circle(p, 3.5 if id == me or not game.is_bot(id) else 2.5, c)
	# рамка видимой области
	var cam: Camera2D = game.camera
	var view := Vector2(1280, 720) / cam.zoom
	draw_rect(Rect2((cam.get_screen_center_position() - view / 2) * k, view * k), Color(1, 1, 1, 0.3), false, 1.0)
