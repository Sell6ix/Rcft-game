extends Control
## Killcam: после гибели — повтор последних секунд в замедлении глазами убийцы.
## Мир (пол, стены, ящики) рисует тот же World2D через SubViewport, а танки и снаряды —
## «призраки» из записанной истории на отдельном слое видимости (основной экран их не видит).

signal finished

const REC_STEP := 0.05      # запись 20 раз в секунду
const REC_LEN := 3.0        # хранить последние 3 с
const PLAY_LEN := 2.6       # сколько секунд показываем
const SPEED := 0.55         # замедление
const HOLD := 0.8           # пауза на моменте гибели
const PLAY_SHORT := 1.3     # раунд уже решён, и все ждут: показываем только сам выстрел
const HOLD_SHORT := 0.4
const HURRY := 2.0          # пора выбирать карточки: повтору остаётся не больше стольких секунд
const GHOST_LAYER := 2      # бит видимости призраков
const LIVE_LAYER := 4       # бит живых танков/снарядов/эффектов (в killcam их не видно)

var game: Node
var active := false
var history: Array = []     # [{t, tanks: {id: [pos, rot, tur, dead]}, bullets: [[pos, r, color]]}]
var info: Dictionary = {}   # id → {color, skin, cls, cos, k, bs}
var _rec_acc := 0.0
var _clock := 0.0
var _play: Array = []
var _t := 0.0
var _t0 := 0.0
var _t1 := 0.0
var _hold := HOLD
var _killer := 0
var _victim := 0
var _vp: SubViewport
var _cam: Camera2D
var _ghosts: Node2D
var _title: Label
var _bar: ProgressBar


func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var frame := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07)
	sb.border_color = Color(1.0, 0.35, 0.3)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	frame.add_theme_stylebox_override("panel", sb)
	frame.position = Vector2(137, 70)
	frame.size = Vector2(1006, 572)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	var cont := SubViewportContainer.new()
	cont.position = Vector2(140, 73)
	cont.size = Vector2(1000, 566)
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cont)
	_vp = SubViewport.new()
	_vp.size = Vector2i(1000, 566)
	_vp.world_2d = game.get_viewport().world_2d
	_vp.canvas_cull_mask = 0xFFFFF & ~LIVE_LAYER
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	cont.add_child(_vp)
	_cam = Camera2D.new()
	_cam.zoom = Vector2(1.05, 1.05)
	_vp.add_child(_cam)
	_title = Label.new()
	_title.position = Vector2(140, 22)
	_title.size = Vector2(1000, 40)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 6)
	add_child(_title)
	_bar = ProgressBar.new()
	_bar.position = Vector2(140, 646)
	_bar.size = Vector2(760, 14)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	var skip := Button.new()
	skip.text = "Пропустить"
	skip.position = Vector2(920, 646)
	skip.size = Vector2(220, 44)
	skip.add_theme_font_size_override("font_size", 18)
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(stop)
	skip.set_meta("pad_back", true)
	add_child(skip)
	var rec := Label.new()
	rec.text = "● ПОВТОР"
	rec.position = Vector2(156, 84)
	rec.add_theme_font_size_override("font_size", 18)
	rec.add_theme_color_override("font_color", Color(1, 0.3, 0.25))
	rec.add_theme_color_override("font_outline_color", Color.BLACK)
	rec.add_theme_constant_override("outline_size", 5)
	add_child(rec)
	# призраки живут в мире (чтобы камера SubViewport их видела), но на своём слое
	_ghosts = Node2D.new()
	_ghosts.name = "KillcamGhosts"
	_ghosts.visibility_layer = GHOST_LAYER
	_ghosts.z_index = 5
	_ghosts.draw.connect(_draw_ghosts)
	game.world.add_child(_ghosts)
	for n in [game.tank_layer, game.bullet_layer, game.fx_layer, game.live.mover_layer]:
		n.visibility_layer = LIVE_LAYER
	game.get_viewport().canvas_cull_mask = 0xFFFFF & ~GHOST_LAYER


## Запись истории (вызывается из main._process во время боя).
func record(delta: float) -> void:
	_clock += delta
	_rec_acc += delta
	if _rec_acc < REC_STEP:
		return
	_rec_acc = 0.0
	var tk := {}
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		if not is_instance_valid(t):
			continue
		tk[id] = [t.position, t.rotation, t.turret_angle, t.dead]
		if not info.has(id):
			info[id] = {"color": t.color, "skin": t.skin, "cls": str(t.st.get("class", "")), "cos": t.cos, "k": t.size_k, "bs": float(t.st.get("bullet_size", 5.0))}
		else:
			info[id]["k"] = t.size_k
	var bl: Array = []
	for b in game.bullet_layer.get_children():
		if b.get("dead") == false and bl.size() < 120:
			bl.append([b.position, float(b.radius), b.color])
	history.append({"t": _clock, "live": game.live.clock, "tanks": tk, "bullets": bl})
	while history.size() > 0 and _clock - float(history[0]["t"]) > REC_LEN:
		history.pop_front()


func reset() -> void:
	history.clear()
	info.clear()
	if active:
		stop()


func can_start() -> bool:
	return Profile.killcam_on and history.size() > 10 and not game.autotest_killcam_off()


func start(victim: int, killer: int) -> void:
	if not can_start() or killer == 0 or killer == victim:
		return
	_play = history.duplicate()
	_victim = victim
	_killer = killer
	_t1 = float(_play[-1]["t"])
	# скоро возрождение или раунд уже решён — только сам выстрел: длинный повтор не уложится в ожидание
	var over: bool = game.phase == game.Phase.ROUND_END or game.mode == "arena" and game.arena._respawn_soon(victim)
	_hold = HOLD_SHORT if over else HOLD
	_t0 = maxf(float(_play[0]["t"]), _t1 - (PLAY_SHORT if over else PLAY_LEN))
	_t = _t0
	var kname: String = game._spec_name(killer) if game.has_method("_spec_name") else str(killer)
	_title.text = tr("Вас уничтожил: %s") % kname
	active = true
	visible = true
	move_to_front()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var wr: Rect2 = game.world_rect
	_cam.limit_left = int(wr.position.x)
	_cam.limit_top = int(wr.position.y)
	_cam.limit_right = int(wr.end.x)
	_cam.limit_bottom = int(wr.end.y)
	if game.autotest:
		print("[killcam] старт: убийца %d, кадров %d" % [killer, _play.size()])


## Все ждут нашего выбора: перематываем повтор ближе к концу.
func hurry() -> void:
	_t = maxf(_t, _t1 + _hold - HURRY * SPEED)


func stop() -> void:
	if not active:
		return
	active = false
	visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ghosts.queue_redraw()
	finished.emit()


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta * SPEED
	_bar.value = clampf((_t - _t0) / maxf(0.01, _t1 - _t0), 0.0, 1.0)
	if _t > _t1 + _hold:
		stop()
		return
	var fr := _frame_at(minf(_t, _t1))
	var kp: Variant = fr["tanks"].get(_killer)
	var vp: Variant = fr["tanks"].get(_victim)
	if kp != null and vp != null:
		var d: Vector2 = ((kp[0] as Vector2) - (vp[0] as Vector2)).abs()
		var z := clampf(minf(1000.0 / (d.x + 360.0), 566.0 / (d.y + 300.0)), 0.5, 1.05)
		_cam.zoom = _cam.zoom.lerp(Vector2(z, z), minf(1.0, delta * 6.0)) if _t > _t0 + 0.05 else Vector2(z, z)
		_cam.position = (kp[0] as Vector2).lerp(vp[0], 0.5)
	elif kp != null:
		_cam.position = kp[0]
	_ghosts.queue_redraw()


## Кадр с интерполяцией между записями.
func _frame_at(t: float) -> Dictionary:
	var a: Dictionary = _play[0]
	var b: Dictionary = _play[0]
	for i in range(_play.size() - 1):
		if float(_play[i + 1]["t"]) >= t:
			a = _play[i]
			b = _play[i + 1]
			break
		a = _play[i + 1]
		b = _play[i + 1]
	var span := float(b["t"]) - float(a["t"])
	var k := 0.0 if span <= 0.0 else clampf((t - float(a["t"])) / span, 0.0, 1.0)
	var tanks := {}
	for id in b["tanks"]:
		var tb: Array = b["tanks"][id]
		var ta: Array = a["tanks"].get(id, tb)
		if (ta[0] as Vector2).distance_to(tb[0]) > 200.0:
			ta = tb   # прошёл через портал: не тянем танк через всю карту
		tanks[id] = [(ta[0] as Vector2).lerp(tb[0], k), lerp_angle(ta[1], tb[1], k), lerp_angle(ta[2], tb[2], k), tb[3] if k > 0.5 else ta[3]]
	return {"live": lerpf(a["live"], b["live"], k), "tanks": tanks, "bullets": a["bullets"] if k < 0.5 else b["bullets"]}


func _draw_ghosts() -> void:
	if not active:
		return
	var ci := _ghosts
	var fr := _frame_at(minf(_t, _t1))
	if game.live.on:
		game.live.draw_movers(ci, fr["live"])
	for b in fr["bullets"]:
		ci.draw_circle(b[0], b[1] + 2.0, Color(b[2], 0.35))
		ci.draw_circle(b[0], b[1], b[2])
	for id in fr["tanks"]:
		var s: Array = fr["tanks"][id]
		var inf: Dictionary = info.get(id, {})
		if inf.is_empty():
			continue
		_draw_tank(ci, s[0], s[1], s[2], s[3], inf, id == _killer)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tank(ci: CanvasItem, pos: Vector2, rot: float, tur: float, dead: bool, inf: Dictionary, killer: bool) -> void:
	var k: float = inf["k"]
	var paint: Color = inf["color"]
	if dead:
		paint = paint.darkened(0.7)
	var cos: Dictionary = inf["cos"]
	var skin: String = inf["skin"]
	var cls: String = inf["cls"]
	if killer and not dead:
		ci.draw_set_transform(pos, 0.0, Vector2.ONE)
		ci.draw_arc(Vector2.ZERO, 34.0 * k, 0, TAU, 32, Color(1, 0.3, 0.25, 0.9), 3.0)
	if Art.enabled():
		var hp_part := Art.part_or("hull_" + cls.trim_prefix("cls_"), "hull") if cls != "" else "hull"
		var mod := Color(0.35, 0.35, 0.35) if dead else Color.WHITE
		Art.draw_part(ci, hp_part, pos, rot, k, paint, 0.0, true, mod)
		if skin != "plain" and skin != "gold" and not dead:
			ci.draw_set_transform(pos, rot, Vector2(k, k))
			var c := paint
			c.a = 0.55
			var acc: Color = game.TankScript.accent_of(paint, cos)
			acc.a = 0.7
			game.TankScript._draw_skin(ci, c, skin, acc)
		var tp := Art.part_or("turret_" + cls.trim_prefix("cls_"), "turret") if cls != "" else "turret"
		Art.draw_part(ci, tp, pos, tur, k, paint, 0.0, true, mod)
		if not dead and str(cos.get("emblem", "none")) != "none":
			ci.draw_set_transform(pos, tur, Vector2(k, k))
			game.TankScript.draw_emblem(ci, str(cos["emblem"]), game.TankScript.accent_of(paint, cos).lightened(0.1))
	else:
		ci.draw_set_transform(pos, rot, Vector2(k, k))
		game.TankScript.draw_hull(ci, paint, skin, cls, tur - rot, float(inf["bs"]), cos)
