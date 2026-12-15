extends Node2D
## Быстрые метки на карте для союзников: колёсико мыши (или G, или нажатие правого стика).
## Короткое нажатие — метка по ситуации (рядом враг — «Враг!», иначе «Сюда!»).
## Удержание — круговое меню: вверх «Сюда!», влево «Враг!», вправо «Нужна помощь!».

const KINDS := {
	"go": ["Сюда!", Color("6be38a")],
	"enemy": ["Враг!", Color("ff6b5e")],
	"help": ["Нужна помощь!", Color("ffd36b")],
}
const LIFE := 4.5
const HOLD := 0.22

var game: Node
var marks: Array = []  # {kind, pos, target, from, t}
var _overlay: Control
var _press_t := -1.0
var _press_screen := Vector2.ZERO
var _press_world := Vector2.ZERO
var _radial := false
var _sent: Array = []  # время своих последних меток (не чаще 3 за 3 с)


func _ready() -> void:
	z_index = 60
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	layer.add_child(_overlay)


func _can_ping() -> bool:
	return int(game.phase) in [2, 3] and not game.card_screen_open() and not game.pause_open


func _unhandled_input(event: InputEvent) -> void:
	if not InputMap.has_action("ping"):
		return
	if event.is_action_pressed("ping") and not event.is_echo():
		if not _can_ping():
			return
		if event is InputEventJoypadButton:
			_auto_ping(_pad_point())
			return
		_press_t = 0.0
		_press_screen = _overlay.get_local_mouse_position()
		_press_world = get_global_mouse_position()
		get_viewport().set_input_as_handled()
	elif event.is_action_released("ping") and _press_t >= 0.0:
		var was_radial := _radial
		_press_t = -1.0
		_radial = false
		_overlay.queue_redraw()
		if not was_radial:
			_auto_ping(_press_world)
			return
		var d := _overlay.get_local_mouse_position() - _press_screen
		if d.length() < 24.0:
			return  # передумал
		var kind := _sector(d)
		if kind == "help":
			var me: Node2D = game.tanks.get(multiplayer.get_unique_id())
			_send(kind, me.position if me and not me.dead else _press_world, 0)
		else:
			_send(kind, _press_world, _enemy_near(_press_world) if kind == "enemy" else 0)


func _sector(d: Vector2) -> String:
	var a := rad_to_deg(d.angle())  # 0 — вправо, -90 — вверх
	if a > -135.0 and a <= -45.0:
		return "go"
	if a > -45.0 and a < 90.0:
		return "help"
	return "enemy"


func _pad_point() -> Vector2:
	var me: Node2D = game.tanks.get(multiplayer.get_unique_id())
	if me == null:
		return get_global_mouse_position()
	return me.position + Vector2.RIGHT.rotated(me.turret_angle) * 260.0


func _enemy_near(p: Vector2) -> int:
	var me := multiplayer.get_unique_id()
	var best := 0
	var bd := 110.0
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if id == me or not is_instance_valid(t) or t.dead or game.same_team(id, me):
			continue
		var d := t.position.distance_to(p)
		if d < bd:
			bd = d
			best = id
	return best


func _auto_ping(p: Vector2) -> void:
	var e := _enemy_near(p)
	if e != 0:
		_send("enemy", game.tanks[e].position, e)
	else:
		_send("go", p, 0)


func _send(kind: String, p: Vector2, target: int) -> void:
	var now := float(Time.get_ticks_msec()) / 1000.0
	_sent = _sent.filter(func(t): return now - float(t) < 3.0)
	if _sent.size() >= 3:
		return
	_sent.append(now)
	rpc_ping.rpc(kind, p, target)


@rpc("any_peer", "call_local", "reliable")
func rpc_ping(kind: String, p: Vector2, target: int) -> void:
	if not KINDS.has(kind):
		return
	var from := multiplayer.get_remote_sender_id()
	var me := multiplayer.get_unique_id()
	if from == 0:
		from = me
	if from != me and not game.same_team(from, me):
		return  # метки видят только союзники
	if game.autotest:
		print("[ping] me=%d from=%d %s" % [me, from, kind])
	marks.append({"kind": kind, "pos": p, "target": target, "from": from, "t": 0.0})
	if marks.size() > 12:
		marks.pop_front()
	Sfx.play("pickup", null, -3.0)


func clear() -> void:
	marks.clear()
	queue_redraw()
	_overlay.queue_redraw()


func _process(delta: float) -> void:
	if _press_t >= 0.0:
		_press_t += delta
		if not _radial and _press_t >= HOLD:
			_radial = true
		if not _can_ping():
			_press_t = -1.0
			_radial = false
	for m in marks:
		m["t"] = float(m["t"]) + delta
		var tid := int(m["target"])
		if tid != 0 and game.tanks.has(tid) and is_instance_valid(game.tanks[tid]) and not game.tanks[tid].dead:
			m["pos"] = game.tanks[tid].position
	marks = marks.filter(func(m): return float(m["t"]) < LIFE)
	if not marks.is_empty() or _radial:
		queue_redraw()
		_overlay.queue_redraw()
	elif get_meta("had", false):
		queue_redraw()
		_overlay.queue_redraw()
	set_meta("had", not marks.is_empty() or _radial)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for m in marks:
		var k: Array = KINDS[m["kind"]]
		var col: Color = k[1]
		var t := float(m["t"])
		var fade := clampf((LIFE - t) / 0.6, 0.0, 1.0)
		var p: Vector2 = m["pos"]
		var pulse := fmod(t, 1.0)
		draw_arc(p, 18.0 + pulse * 30.0, 0, TAU, 32, Color(col, (1.0 - pulse) * 0.8 * fade), 3.0)
		draw_circle(p, 9.0, Color(col, 0.9 * fade))
		draw_circle(p, 4.0, Color(1, 1, 1, fade))
		if m["kind"] == "enemy":
			draw_arc(p, 26.0, 0, TAU, 32, Color(col, fade), 2.0)
		var txt := "%s: %s" % [_who(int(m["from"])), k[0]]
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string_outline(font, p + Vector2(-w / 2.0, -30), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(0, 0, 0, fade))
		draw_string(font, p + Vector2(-w / 2.0, -30), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(col, fade))


func _who(id: int) -> String:
	if id == multiplayer.get_unique_id():
		return "Вы"
	return str(game.names.get(id, "Союзник"))


## Стрелки к меткам за краем экрана и круговое меню.
func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	var vs := _overlay.size
	var xf := get_viewport().get_canvas_transform()
	var inner := Rect2(Vector2(40, 40), vs - Vector2(80, 80))
	for m in marks:
		var sp: Vector2 = xf * (m["pos"] as Vector2)
		if inner.has_point(sp):
			continue
		var c := vs / 2.0
		var dir := (sp - c).normalized()
		var edge := c + dir * 1000.0
		edge.x = clampf(edge.x, inner.position.x, inner.end.x)
		edge.y = clampf(edge.y, inner.position.y, inner.end.y)
		# точка на краю по направлению к метке
		var tx := (inner.size.x / 2.0) / maxf(0.001, absf(dir.x))
		var ty := (inner.size.y / 2.0) / maxf(0.001, absf(dir.y))
		edge = c + dir * minf(tx, ty)
		var col: Color = KINDS[m["kind"]][1]
		var a := dir.angle()
		var pts := PackedVector2Array([edge + Vector2(16, 0).rotated(a), edge + Vector2(-8, 10).rotated(a), edge + Vector2(-8, -10).rotated(a)])
		_overlay.draw_colored_polygon(pts, col)
		_overlay.draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 2.0)
	if _radial:
		var c2 := _press_screen
		var cur := _overlay.get_local_mouse_position() - c2
		var pick := _sector(cur) if cur.length() >= 24.0 else ""
		_overlay.draw_circle(c2, 104.0, Color(0, 0, 0, 0.45))
		_overlay.draw_arc(c2, 104.0, 0, TAU, 48, Color(1, 1, 1, 0.3), 2.0)
		var spots := {"go": Vector2(0, -62), "enemy": Vector2(-74, 30), "help": Vector2(74, 30)}
		for kind in spots:
			var col2: Color = KINDS[kind][1]
			var sel: bool = kind == pick
			var p2: Vector2 = c2 + spots[kind]
			_overlay.draw_circle(p2, 26.0 if sel else 20.0, Color(col2, 0.95 if sel else 0.55))
			var label: String = KINDS[kind][0]
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			_overlay.draw_string_outline(font, p2 + Vector2(-w / 2.0, 44), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
			_overlay.draw_string(font, p2 + Vector2(-w / 2.0, 44), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		_overlay.draw_line(c2, c2 + cur.limit_length(80.0), Color(1, 1, 1, 0.6), 2.0)
