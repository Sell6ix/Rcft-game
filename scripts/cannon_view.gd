extends Node2D
## Картинка «Канонады»: задник и холмы рисуются шейдерами один раз в текстуру (и заново после взрыва),
## поверх — снаряды по сценарию, дымные следы, комья земли, огонь, прицел.

const Sim := preload("res://scripts/cannon_sim.gd")
const SKY := preload("res://art/shaders/cannon_sky.gdshader")
const GROUND := preload("res://art/shaders/cannon_ground.gdshader")
const INK := Color("14121c")

const THEMES := [
	{"name": "Луга", "leaf": Color("8fd05a"), "flag": Color("ff5a4a"), "sky_top": Color("5fb4e8"), "sky_low": Color("d3eef6"), "sun": Color("fff3b8"), "cloud": Color("ffffff"),
		"far": Color("8fb9c9"), "near": Color("79ab86"), "grass": Color("74b04c"), "soil": Color("b07e52"), "rock": Color("7d8092")},
	{"name": "Каньон", "leaf": Color("f3c98a"), "flag": Color("3fa7d6"), "sky_top": Color("e8935a"), "sky_low": Color("ffe2a8"), "sun": Color("fff6d8"), "cloud": Color("ffd9b0"),
		"far": Color("d98a63"), "near": Color("b9603f"), "grass": Color("d9a24e"), "soil": Color("b5653f"), "rock": Color("7a5560")},
	{"name": "Снега", "leaf": Color("ffffff"), "flag": Color("ff5a4a"), "sky_top": Color("7fa9d8"), "sky_low": Color("e6f1fa"), "sun": Color("ffffff"), "cloud": Color("f7fbff"), "snow": 1.0,
		"far": Color("8fa8c8"), "near": Color("6d8bb0"), "grass": Color("dcebf7"), "soil": Color("7f8aa3"), "rock": Color("5e6a86")},
	{"name": "Ночь", "leaf": Color("a9b8ff"), "flag": Color("ffc74d"), "sky_top": Color("1c1f45"), "sky_low": Color("5b4f8a"), "sun": Color("f2efdc"), "cloud": Color("4b4a80"), "stars": 1.0,
		"far": Color("3f3f74"), "near": Color("2e3560"), "grass": Color("4f8f7a"), "soil": Color("6d5470"), "rock": Color("4d4f70")},
]

## «Неон»: те же места ночью, под своим светом. Чего здесь нет, берётся из THEMES.
const NEON := [
	{"sky_top": Color("0d0d2e"), "sky_low": Color("3a2a7a"), "sun": Color("ff6bd6"), "cloud": Color("2c2a66"), "far": Color("2a2768"), "near": Color("1d1b4e"), "grass": Color("5affa8"), "soil": Color("2b2760"), "rock": Color("4a46a0"), "leaf": Color("5affa8")},
	{"sky_top": Color("1c0a2a"), "sky_low": Color("7a2a5e"), "sun": Color("ffc04a"), "cloud": Color("4a1f56"), "far": Color("4c1f58"), "near": Color("33143f"), "grass": Color("ff9a4a"), "soil": Color("4a2148"), "rock": Color("7a3a6a"), "leaf": Color("ff9a4a")},
	{"sky_top": Color("071a2e"), "sky_low": Color("1f5a86"), "sun": Color("bff4ff"), "cloud": Color("1c4266"), "far": Color("1b3f66"), "near": Color("122a48"), "grass": Color("6be4ff"), "soil": Color("1f3b5e"), "rock": Color("3f6f9a"), "leaf": Color("bff4ff")},
	{"sky_top": Color("08081f"), "sky_low": Color("2a1f5e"), "sun": Color("d8c8ff"), "cloud": Color("221f52"), "far": Color("241f58"), "near": Color("17143c"), "grass": Color("c77dff"), "soil": Color("2c1f52"), "rock": Color("5a4a94"), "leaf": Color("c77dff")},
]

## «Сочная»: чистые насыщенные цвета, грунт теплее, контур сливовый.
const POP := [
	{"sky_top": Color("3fb2f2"), "sky_low": Color("c9f0ff"), "far": Color("86cbe0"), "near": Color("5fbf8a"), "grass": Color("86cc52"), "soil": Color("d08a52"), "rock": Color("8a6f9a"), "leaf": Color("a2de69")},
	{"sky_top": Color("ff9a5c"), "sky_low": Color("ffe9a8"), "far": Color("f0986a"), "near": Color("d4684a"), "grass": Color("f7c56c"), "soil": Color("d9714a"), "rock": Color("8a4560"), "leaf": Color("fbd79b")},
	{"sky_top": Color("5fb0f5"), "sky_low": Color("dcf4ff"), "far": Color("9cc4f0"), "near": Color("6f9fe0"), "grass": Color("f4fbff"), "soil": Color("7c8fdc"), "rock": Color("5560ae"), "leaf": Color("ffffff")},
	{"sky_top": Color("2a1f66"), "sky_low": Color("8a5fc8"), "far": Color("5a4aa8"), "near": Color("3f3c8a"), "grass": Color("4fc79a"), "soil": Color("8a5aa0"), "rock": Color("5a4a94"), "leaf": Color("8fe6c0")},
]

var mode: Node
var dirty := false
var theme := 0
var _seed := 0
var _sky_vp: SubViewport
var _gr_vp: SubViewport
var _sky: Sprite2D
var _gr: Sprite2D
var _img: Image
var _tex: ImageTexture
var _over: Node2D                  # над танками
var _under: Node2D                 # между холмами и танками: флажки, «Будильники»
var _air: Array = []               # что несёт ветер: {p, z, s, streak}
var _gust := 0.0                   # видимая сила ветра, плавно догоняет настоящую
var _flags: Array = []
var _rings: Array = []             # {p, r, t, in, c}
var _quakes: Array = []            # {p, r, t}
var _bits: Array = []              # частицы: {p, v, r, c, t, life, kind}
var _bolts: Array = []             # {pts, t} — молнии
var _fires: Array = []             # {pts, t}
var _marks: Array = []
var _vis := Rect2()
var _time := 0.0


## Цвета места в текущем стиле графики.
func look() -> Dictionary:
	if Art.style == "pop":
		return THEMES[theme].merged(POP[theme % POP.size()], true)
	return THEMES[theme] if Art.style != "neon" else THEMES[theme].merged(NEON[theme % NEON.size()], true).merged({"stars": 1.0}, true)


func _ready() -> void:
	_sky = Sprite2D.new()
	_gr = Sprite2D.new()
	for s in [_sky, _gr]:
		s.centered = false
		add_child(s)
	_sky_vp = _make_vp()
	_gr_vp = _make_vp()
	_under = Node2D.new()
	_under.draw.connect(_draw_under)
	add_child(_under)
	_over = Node2D.new()
	_over.z_index = 5
	_over.draw.connect(_draw_over)
	add_child(_over)
	Art.style_changed.connect(func() -> void:
		if mode.on:
			build(_seed))
	get_viewport().size_changed.connect(func() -> void:
		if mode.on and not mode.h.is_empty():
			_layout.call_deferred())
	visible = false


func _make_vp() -> SubViewport:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var r := ColorRect.new()
	r.material = ShaderMaterial.new()
	vp.add_child(r)
	add_child(vp)
	return vp


func clear() -> void:
	visible = false
	for list in [_bits, _fires, _marks, _rings, _quakes, _bolts]:
		list.clear()


func build(sd: int) -> void:
	_seed = sd
	theme = posmod(sd / 7, THEMES.size())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cannon-theme="):
			theme = posmod(int(a.substr(15)), THEMES.size())
	clear()
	visible = true
	_layout()
	var rg := RandomNumberGenerator.new()
	rg.seed = sd
	_flags = [rg.randf_range(330, 560), rg.randf_range(720, 880), rg.randf_range(1040, 1270)]
	_air.clear()
	for i in 24 if Profile.fx_low else 64:
		_air.append({"p": Vector2(randf_range(_vis.position.x, _vis.end.x), randf_range(_vis.position.y, 760.0)), "z": randf_range(0.6, 1.25), "s": randf() * TAU, "streak": i % 3 == 0})


## Текстуры ровно на видимую часть мира: на широком экране холмы продолжаются за края поля.
func _layout() -> void:
	var vs: Vector2 = get_viewport().get_visible_rect().size / mode.ZOOM
	var c: Vector2 = mode.game.camera.position
	_vis = Rect2(c - vs / 2.0, vs).grow(24.0)
	_vis.position = (_vis.position / 2.0).floor() * 2.0
	_vis.size = (_vis.size / 2.0).ceil() * 2.0
	var th: Dictionary = look()
	var pix := Art.style == "pixel"
	# чёткость текстуры по экрану, а в пиксельном стиле — крупный пиксель в 2 единицы мира
	var k := 0.5 if pix else clampf(get_viewport().get_screen_transform().get_scale().x * mode.ZOOM, 0.8, 2.0)
	for pair in [[_sky_vp, _sky, SKY], [_gr_vp, _gr, GROUND]]:
		var vp: SubViewport = pair[0]
		vp.size = Vector2i((_vis.size * k).round())
		var r: ColorRect = vp.get_child(0)
		r.size = vp.size
		var m: ShaderMaterial = r.material
		m.shader = pair[2]
		m.set_shader_parameter("origin", _vis.position)
		m.set_shader_parameter("size", _vis.size)
		m.set_shader_parameter("pixel", 1.0 if pix else 0.0)
		for key in ["sky_top", "sky_low", "sun", "cloud", "far", "near", "grass", "soil", "rock"]:
			m.set_shader_parameter(key, th[key])
		m.set_shader_parameter("seed", float(posmod(_seed, 97)))
		m.set_shader_parameter("stars", float(th.get("stars", 0.0)))
		m.set_shader_parameter("snowcap", float(th.get("snow", 0.0)))
		m.set_shader_parameter("sun_at", Vector2(260.0 + posmod(_seed, 1080), 215.0))
		var s: Sprite2D = pair[1]
		s.texture = vp.get_texture()
		s.position = _vis.position
		s.scale = _vis.size / Vector2(vp.size)
	_sky_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	dirty = true


func _bake() -> void:
	dirty = false
	var h: PackedInt32Array = mode.h
	var h0: PackedInt32Array = mode.h0
	if h.size() != Sim.N or h0.size() != Sim.N or DisplayServer.get_name() == "headless":
		return
	var f := PackedFloat32Array()
	f.resize(Sim.N * 2)
	for i in Sim.N:
		f[i * 2] = h[i]
		f[i * 2 + 1] = h0[i]
	_img = Image.create_from_data(Sim.N, 1, false, Image.FORMAT_RGF, f.to_byte_array())
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)
	(_gr_vp.get_child(0) as ColorRect).material.set_shader_parameter("heights", _tex)
	_gr_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if dirty:
		_bake()
	for b in _bits:
		b["t"] += delta
		b["p"] += b["v"] * delta
		if b["kind"] in ["clod", "goo"]:
			b["v"].y += 620.0 * delta
			if b["t"] > 0.12 and b["p"].y > Sim.ground(mode.h, b["p"].x):
				b["t"] = b["life"]
		else:
			b["v"] *= exp(-delta * 2.2)
	_bits = _bits.filter(func(b): return b["t"] < b["life"])
	for f in _fires:
		f["t"] += delta
	_fires = _fires.filter(func(f): return f["t"] < 1.8)
	for f in _marks:
		f[1] += delta
	_marks = _marks.filter(func(f): return f[1] < 1.6)
	for f in _rings + _quakes + _bolts:
		f["t"] += delta
	_bolts = _bolts.filter(func(f): return f["t"] < 0.45)
	_rings = _rings.filter(func(f): return f["t"] < 0.6)
	for f in _quakes:
		for side in [-1.0, 1.0]:
			var x: float = f["p"].x + side * f["t"] * 620.0
			if f["t"] * 620.0 < f["r"] and x > 0.0 and x < Sim.W:
				_bit("clod", Vector2(x, Sim.ground(mode.h, x) - 3.0), Vector2(side * 60.0, randf_range(-260, -150)), randf_range(3, 6), look()["soil"], 0.9)
	_quakes = _quakes.filter(func(f): return f["t"] < 0.6)
	_blow(delta)
	_trails(delta)
	_under.queue_redraw()
	_over.queue_redraw()


## Листья, песок или снег и полоски воздуха летят по ветру: чем он сильнее, тем быстрее.
func _blow(delta: float) -> void:
	_gust = move_toward(_gust, mode.wind, delta * 9.0)
	for a in _air:
		var v: float = _gust * (62.0 if a["streak"] else 40.0) * a["z"]
		a["p"] += Vector2(v, 0.0 if a["streak"] else 26.0 * a["z"] + sin(_time * 2.6 + a["s"]) * 30.0) * delta
		if a["p"].x > _vis.end.x + 60.0:
			a["p"] = Vector2(_vis.position.x - 50.0, randf_range(_vis.position.y, 720.0))
		elif a["p"].x < _vis.position.x - 60.0:
			a["p"] = Vector2(_vis.end.x + 50.0, randf_range(_vis.position.y, 720.0))
		elif a["p"].y > Sim.ground(mode.h, clampf(a["p"].x, 0.0, Sim.W)) - 4.0:
			a["p"] = Vector2(randf_range(_vis.position.x, _vis.end.x), _vis.position.y - 10.0) if not a["streak"] else Vector2(a["p"].x, randf_range(_vis.position.y, 420.0))


# ---------- Эффекты ----------

func _bit(kind: String, p: Vector2, v: Vector2, r: float, c: Color, life: float) -> void:
	if _bits.size() < 260 and not (Profile.fx_low and kind == "smoke" and randf() < 0.6):
		_bits.append({"kind": kind, "p": p, "v": v, "r": r, "c": c, "t": 0.0, "life": life, "rot": randf() * TAU})


func smoke(p: Vector2, r: float, c: Color) -> void:
	_bit("smoke", p, Vector2(randf_range(-12, 12) + mode.wind * 2.0, randf_range(-34, -14)), r, c, randf_range(0.6, 1.0))


func boom(p: Vector2, r: float, kind: String) -> void:
	dirty = true
	var g: Node = mode.game
	g.spawn_fx(p, r * 1.15, Color("ffb03a"), 0.4, true)
	g.spawn_fx(p, r, Color.WHITE, 0.22, false)
	g.shake(clampf(r * 0.13, 2.0, 13.0))
	Sfx.play("boom", p, -8.0 + r * 0.08)
	var soil: Color = look()["soil"]
	for i in int(r * (0.12 if Profile.fx_low else 0.28)):
		var a := randf_range(-PI * 0.92, -PI * 0.08)
		_bit("clod", p + Vector2.from_angle(a) * r * 0.4, Vector2.from_angle(a) * randf_range(120, 380), randf_range(2.5, 6.0),
			soil.darkened(randf_range(0.0, 0.35)), 2.0)
	for i in int(r * 0.1):
		smoke(p + Vector2(randf_range(-r, r), randf_range(-r, r)) * 0.5, randf_range(9, 18), Color(0.32, 0.29, 0.31, 0.65))


func dust(p: Vector2, r: float) -> void:
	dirty = true
	Sfx.play("crate", p, 0.0)
	for i in 16:
		var x := p.x + randf_range(-r, r)
		_bit("clod", Vector2(x, Sim.ground(mode.h, x) - 4.0), Vector2(randf_range(-60, 60), randf_range(-190, -60)), randf_range(2.5, 6.0), look()["soil"], 1.2)
		smoke(Vector2(x, Sim.ground(mode.h, x) - 6.0), randf_range(8, 15), Color(look()["soil"].lightened(0.35), 0.6))


func fire(pts: PackedVector2Array) -> void:
	_fires.append({"pts": pts, "t": 0.0})
	Sfx.play("boom", pts[0], -7.0)


func thud(t: Variant) -> void:
	if t != null:
		thud_at(t.position + Vector2(0, 15))


func ring(p: Vector2, r: float, inward: bool) -> void:
	_rings.append({"p": p, "r": r, "t": 0.0, "in": inward, "c": Color("7a8cff") if inward else Color("c8f58a")})
	Sfx.play("bounce", p, 2.0)
	mode.game.shake(5.0)


func quake(p: Vector2, r: float) -> void:
	_quakes.append({"p": p, "r": r, "t": 0.0})
	Sfx.play("boom", p, -5.0)
	mode.game.shake(11.0)


func splash(p: Vector2, r: float) -> void:
	Sfx.play("crate", p, -2.0)
	for i in 22:
		_bit("goo", p, Vector2.from_angle(randf_range(-PI, 0.0)) * randf_range(0.6, 3.2) * r, randf_range(5, 11), Color("5fd6a0"), 0.9)


func zap(p: Vector2) -> void:
	mode.game.spawn_fx(p, 30.0, Color("ff5a7a"), 0.3, true)
	Sfx.play("hit", p, 0.0)


func heal(p: Vector2) -> void:
	for i in 8:
		_bit("smoke", p + Vector2(randf_range(-24, 24), randf_range(-10, 10)), Vector2(0, randf_range(-90, -50)), 5.0, Color(0.5, 1.0, 0.6, 0.9), 0.9)
	Sfx.play("pickup", p, 0.0)


func thud_at(p: Vector2) -> void:
	Sfx.play("ram", p, -4.0)
	for i in 6:
		smoke(p + Vector2(randf_range(-26, 26), 0), randf_range(6, 11), Color(look()["soil"].lightened(0.3), 0.6))


func pop(p: Vector2) -> void:
	mode.game.spawn_fx(p, 16.0, Color.WHITE, 0.18, true)
	Sfx.play("bounce", p, -2.0)


## «Бур» прошёл ещё немного: земля осела, комья летят вверх.
func bore(p: Vector2) -> void:
	dirty = true
	mode.game.shake(1.5)
	var top := Vector2(p.x, Sim.ground(mode.h, p.x) - 3.0)
	for i in 2:
		_bit("clod", top, Vector2(randf_range(-70, 70), randf_range(-170, -70)), randf_range(2, 5), THEMES[theme]["soil"], 0.9)


## Молния с неба: ломаная линия, каждый раз другая.
func bolt(p: Vector2) -> void:
	var pts := PackedVector2Array()
	var y := _vis.position.y - 20.0
	while y < p.y - 30.0:
		pts.append(Vector2(p.x + randf_range(-26, 26), y))
		y += randf_range(38, 70)
	pts.append(p)
	_bolts.append({"pts": pts, "t": 0.0})
	Sfx.play("boom", p, -3.0)
	mode.game.shake(9.0)


## Снаряд пойман «Зонтом».
func block(p: Vector2) -> void:
	mode.game.spawn_fx(p, 26.0, _kind_col("dome"), 0.3, true)
	Sfx.play("bounce", p, 2.0)
	for i in 6:
		smoke(p, randf_range(5, 9), Color(0.75, 0.93, 1.0, 0.7))


func dig(p: Vector2) -> void:
	Sfx.play("crate", p, -6.0)
	for i in 6:
		_bit("clod", p, Vector2(randf_range(-90, 90), randf_range(-190, -80)), randf_range(2, 4.5), look()["soil"], 1.0)


func mark(p: Vector2) -> void:
	_marks.append([p, 0.0])
	Sfx.play("pickup", p, -4.0)


var _trail_t := 0.0


func _trails(delta: float) -> void:
	if mode.stage != "fly":
		return
	_trail_t += delta
	if _trail_t < 0.03:
		return
	_trail_t = 0.0
	for s in mode.script_now["shells"]:
		var at: Variant = shell_at(s, mode.play_t)
		if at != null and Rect2(-100, -400, 1800, 1300).has_point(at):
			var hot: bool = s["k"] in ["seeker", "drop", "needle", "napalm"]
			if s["k"] == "far":
				# чем дольше летит, тем жарче след: видно, что снаряд набирает силу
				var k := Sim.far_part(int(mode.play_t - s["t"]))
				_bit("smoke", at, Vector2(mode.wind * 2.0, -6.0), 3.5 + 8.0 * k, Color("ffe9a0").lerp(Color("ff4a1a"), k) * Color(1, 1, 1, 0.45 + 0.35 * k), 0.4 + 0.4 * k)
				continue
			_bit("smoke", at, Vector2(mode.wind * 2.0, -6.0), 3.6 if s["k"] in ["fan", "bomblet"] else 5.0,
				Color(1.0, 0.72, 0.35, 0.55) if hot else Color(0.95, 0.95, 0.97, 0.5), 0.55)


## Где снаряд в этом такте сценария (null — ещё не вылетел или уже взорвался).
func shell_at(s: Dictionary, t: float) -> Variant:
	if t < s["t"] or t > float(s.get("end", 0)):
		return null
	var pts: PackedVector2Array = s["pts"]
	var f: float = (t - s["t"]) / Sim.PTS
	var i := int(f)
	if i >= pts.size() - 1:
		return pts[pts.size() - 1]
	return pts[i].lerp(pts[i + 1], f - i)


# ---------- Рисование ----------

## Флажки на холмах и «Будильники».
func _draw_under() -> void:
	if mode.h.size() != Sim.N:
		return
	for i in _flags.size():
		var x: float = _flags[i]
		_draw_flag(Vector2(x, Sim.ground(mode.h, x)), i * 1.7)
	for d in mode.domes:
		_draw_dome(d)
	for b in mode.bombs:
		var p := Vector2(b["x"], Sim.ground(mode.h, b["x"]) - 9.0)
		var beat := 0.5 + 0.5 * sin(_time * (16.0 if b["left"] <= 1 else 7.0))
		_under.draw_arc(p, b["r"], PI, TAU, 40, Color(1.0, 0.45, 0.2, 0.25 + 0.3 * beat), 2.5)
		_under.draw_circle(p, 17.0 + 4.0 * beat, Color(1.0, 0.4, 0.15, 0.35))
		if Art.has_part("shell_clock"):
			Art.draw_part(_under, "shell_clock", p, sin(_time * 30.0) * 0.12 * beat, 1.7, Color.WHITE, 0.0, false)
		else:
			_under.draw_circle(p, 11.0, INK)
			_under.draw_circle(p, 9.0, _kind_col("clock"))


## «Зонт»: прозрачный купол цвета хозяина; две дужки сверху — сколько снарядов ещё поймает.
func _draw_dome(d: Dictionary) -> void:
	var c := Vector2(d["x"], Sim.ground(mode.h, d["x"]))
	var r: float = d["r"]
	var t: Node2D = mode.game.tanks.get(d["o"])
	var col: Color = t.color if t != null else _kind_col("dome")
	# дуга идёт от макушки в обе стороны, пока не уйдёт в землю: на склоне купол не висит в воздухе
	var pts := PackedVector2Array()
	for side in [-1.0, 1.0]:
		for i in 31:
			var p := c + Vector2.from_angle(-PI / 2.0 + side * PI * 0.8 * i / 30.0) * r
			if p.y > Sim.ground(mode.h, p.x) + 2.0:
				break
			pts.append(p)
		if side < 0.0:
			pts.reverse()
	var fill := Color(col.lightened(0.45), 0.2 + 0.05 * sin(_time * 3.0))
	for i in 26:
		var x := c.x - r + (i + 0.5) * r / 13.0
		var half := sqrt(maxf(0.0, r * r - (x - c.x) * (x - c.x)))
		var low := minf(c.y + half, Sim.ground(mode.h, x))
		if low > c.y - half:
			_under.draw_rect(Rect2(x - r / 26.0, c.y - half, r / 13.0, low - c.y + half), fill)
	if pts.size() > 1:
		_under.draw_polyline(pts, INK, 7.0)
		_under.draw_polyline(pts, col.lightened(0.3), 3.6)
	_under.draw_arc(c, r * 0.8, PI * 1.12, PI * 1.38, 12, Color(1, 1, 1, 0.55), 4.0)
	for i in int(d["left"]):
		var p := c + Vector2((i - (d["left"] - 1) * 0.5) * 20.0, -r - 13.0)
		_under.draw_circle(p, 7.0, INK)
		_under.draw_circle(p, 4.8, col.lightened(0.3))


## Полотнище висит в слабый ветер и вытягивается в струну в сильный.
func _draw_flag(at: Vector2, ph: float) -> void:
	var top := at + Vector2(0, -74)
	_under.draw_line(at + Vector2(0, 6), top, INK, 7.0)
	_under.draw_line(at + Vector2(0, 4), top, Color("cfd3de"), 3.4)
	_under.draw_circle(top, 5.0, INK)
	_under.draw_circle(top, 3.2, Color("ffe9a8"))
	var k := clampf(absf(_gust) / 10.0, 0.0, 1.0)
	var dir := 1.0 if _gust >= 0.0 else -1.0
	var droop := lerpf(1.25, 0.04, sqrt(k))
	var up := PackedVector2Array()
	var low := PackedVector2Array()
	for j in 9:
		var u := j / 8.0
		var ang := droop + sin(_time * (5.0 + k * 11.0) + ph - u * 5.0) * 0.32 * u
		var p := top + Vector2(0, 5) + Vector2(cos(ang) * dir, sin(ang)) * 50.0 * u
		up.append(p)
		low.append(p + Vector2(-dir * sin(droop) * 9.0, 25.0 * (1.0 - 0.35 * u)))
	var poly := up.duplicate()
	low.reverse()
	poly.append_array(low)
	var col: Color = look()["flag"]
	low.reverse()
	for j in 8:
		var tone := col.lightened(0.16) if j % 4 < 2 else col.darkened(0.12)
		# треугольниками: складку полотнища нельзя отдать как многоугольник
		for tri in [PackedVector2Array([up[j], up[j + 1], low[j]]), PackedVector2Array([up[j + 1], low[j + 1], low[j]])]:
			_under.draw_primitive(tri, PackedColorArray([tone, tone, tone]), PackedVector2Array())
	poly.append(poly[0])
	_under.draw_polyline(poly, INK, 2.6)


func _draw_air() -> void:
	var c: Color = look()["leaf"]
	var dir := signf(_gust)
	var k := clampf(absf(_gust) / 10.0, 0.0, 1.0)
	for a in _air:
		var p: Vector2 = a["p"]
		if a["streak"]:
			var L: float = (30.0 + 120.0 * k) * a["z"]
			var pts := PackedVector2Array()
			for j in 7:
				pts.append(p + Vector2(-dir * L * j / 6.0, sin(j * 0.9 + a["s"] + _time * 2.0) * 3.5))
			_over.draw_set_transform(Vector2.ZERO)
			_over.draw_polyline(pts, Color(1, 1, 1, 0.12 + 0.38 * k), 3.0)
		else:
			var r: float = 4.6 * a["z"]
			_over.draw_set_transform(p, _time * 3.0 * a["z"] + a["s"], Vector2(1.0, 0.55 if theme != 2 else 1.0))
			_over.draw_circle(Vector2.ZERO, r + 1.3, Color(INK, 0.5))
			_over.draw_circle(Vector2.ZERO, r, Color(c, 0.95))
	_over.draw_set_transform(Vector2.ZERO)


func _draw_over() -> void:
	_draw_air()
	for f in _rings:
		var q: float = f["t"] / 0.6
		for j in 2:
			var r: float = f["r"] * clampf((1.0 - q if f["in"] else q) + j * 0.16, 0.05, 1.1)
			_over.draw_arc(f["p"], r, 0, TAU, 48, Color(INK, 0.6 * (1.0 - q)), 9.0)
			_over.draw_arc(f["p"], r, 0, TAU, 48, Color(f["c"], 1.0 - q), 5.0)
	for b in _bits:
		var k: float = b["t"] / b["life"]
		if b["kind"] == "clod":
			var r: float = b["r"]
			_over.draw_set_transform(b["p"], b["rot"] + b["t"] * 7.0)
			_over.draw_rect(Rect2(-r - 1.2, -r - 1.2, r * 2 + 2.4, r * 2 + 2.4), INK)
			_over.draw_rect(Rect2(-r, -r, r * 2, r * 2), b["c"])
			_over.draw_rect(Rect2(-r, -r, r * 2, r * 0.7), b["c"].lightened(0.25))
		elif b["kind"] == "goo":
			_over.draw_set_transform(Vector2.ZERO)
			_over.draw_circle(b["p"], b["r"] + 1.6, INK)
			_over.draw_circle(b["p"], b["r"], b["c"])
			_over.draw_circle(b["p"] - Vector2(b["r"], b["r"]) * 0.3, b["r"] * 0.3, Color(1, 1, 1, 0.7))
		else:
			var c: Color = b["c"]
			_over.draw_set_transform(Vector2.ZERO)
			_over.draw_circle(b["p"], b["r"] * (0.6 + k * 0.9), Color(c, c.a * (1.0 - k)))
	_over.draw_set_transform(Vector2.ZERO)
	for f in _fires:
		_draw_fire(f)
	for q in _marks:
		_draw_mark(q)
	for b in _bolts:
		var k: float = 1.0 - b["t"] / 0.45
		for lay in [[15.0, Color(INK, 0.8 * k)], [9.0, Color(1.0, 0.92, 0.35, k)], [3.5, Color(1, 1, 1, k)]]:
			_over.draw_polyline(b["pts"], lay[1], lay[0] * (0.5 + 0.5 * k))
	if mode.stage == "fly":
		for s in mode.script_now["shells"]:
			_draw_shell(s)
	_draw_aim()


func _draw_shell(s: Dictionary) -> void:
	var at: Variant = shell_at(s, mode.play_t)
	if at == null:
		return
	var p: Vector2 = at
	if s["k"] == "beam":
		var a0: Vector2 = s["pts"][0]
		for lay in [[13.0, Color(1.0, 0.25, 0.4, 0.35)], [6.0, Color("ff5a7a")], [2.4, Color.WHITE]]:
			_over.draw_line(a0, p, lay[1], lay[0])
			_over.draw_circle(p, lay[0] * 0.9, lay[1])
		return
	var ahead: Variant = shell_at(s, mode.play_t + 2.0)
	var dir: Vector2 = (ahead - p) if ahead != null and ahead != p else Vector2.RIGHT
	var part := "shell_" + str(s["k"])
	var rot: float = mode.play_t * 0.22 if s["k"] in ["roller", "bouncer", "dirt", "cluster", "boomer", "jump", "glue", "clock", "swap", "iron"] else dir.angle()
	if s["k"] == "canopy":
		rot = clampf(dir.x * 0.06, -0.3, 0.3)         # висит на стропах, его кренит ветром
	elif s["k"] == "spider" and dir.x < 0.0:
		rot += PI                                      # бежит влево не вверх ногами
	elif s["k"] == "dome" or s["k"] == "bolt":
		rot = sin(mode.play_t * 0.2) * 0.3
	if p.y < _vis.position.y + 20.0 and p.x > -40.0 and p.x < Sim.W + 40.0:
		# улетел выше экрана: стрелка показывает, где он
		var q := Vector2(p.x, _vis.position.y + 92.0)
		var col := _kind_col(s["k"])
		_over.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -15), q + Vector2(12, 7), q + Vector2(-12, 7)]), INK)
		_over.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -10), q + Vector2(8, 4), q + Vector2(-8, 4)]), col)
		return
	if Art.has_part(part):
		Art.draw_part(_over, part, p, rot, 1.15, Color.WHITE, 0.0, false)
	else:
		_over.draw_circle(p, 6.0, INK)
		_over.draw_circle(p, 4.5, _kind_col(s["k"]))


func _kind_col(k: String) -> Color:
	return Sim.KINDS.get({"bomblet": "cluster", "drop": "rain", "canopy": "chute"}.get(k, k), Sim.KINDS["ball"])["col"]


func _draw_fire(f: Dictionary) -> void:
	var pts: PackedVector2Array = f["pts"]
	var t: float = f["t"]
	var fade := clampf((1.8 - t) / 0.5, 0.0, 1.0)
	for i in pts.size():
		var born := absf(pts[i].x - pts[0].x) * 0.0022
		if t < born:
			continue
		var x := pts[i].x
		var base := Vector2(x, Sim.ground(mode.h, x) + 2.0)
		var hgt := (20.0 + 9.0 * sin(t * 17.0 + i * 2.3)) * fade * clampf((t - born) * 6.0, 0.0, 1.0)
		if hgt < 2.0:
			continue
		for lay in [[1.0, INK, 3.0], [1.0, Color("ff6a1f"), 0.0], [0.62, Color("ffd23f"), -1.0]]:
			var hh: float = hgt * lay[0] + lay[2]
			var ww: float = 10.0 * lay[0] + lay[2]
			if hh < 6.0:
				continue   # едва занялся или догорает: рисовать нечего
			var lean := sin(t * 11.0 + i) * 4.0
			_over.draw_colored_polygon(PackedVector2Array([base + Vector2(-ww, 0), base + Vector2(-ww * 0.7, -hh * 0.45),
				base + Vector2(lean, -hh - lay[2]), base + Vector2(ww * 0.7, -hh * 0.45), base + Vector2(ww, 0)]), lay[1])


func _draw_mark(q: Array) -> void:
	var p: Vector2 = q[0]
	var k := 0.5 + 0.5 * sin(q[1] * 18.0)
	_over.draw_line(p, p + Vector2(0, -900), Color(0.43, 0.78, 1.0, 0.16 + 0.12 * k), 6.0)
	_over.draw_arc(p, 16.0 + 6.0 * k, 0, TAU, 24, INK, 6.0)
	_over.draw_arc(p, 16.0 + 6.0 * k, 0, TAU, 24, Color("6ec6ff"), 3.0)


## Прицел: начало дуги пунктиром, шкала силы вдоль ствола и бледный след прошлого выстрела.
func _draw_aim() -> void:
	if not mode.last_trace.is_empty() and mode.stage != "fly" and mode.can_prepare():
		var pts: PackedVector2Array = mode.last_trace["pts"]
		for i in range(0, pts.size(), 3):
			_over.draw_circle(pts[i], 2.0, Color(1, 1, 1, 0.3))
	for id in mode.active:
		if mode.stage == "aim" and not mode.salvo and id != mode.me() and mode.game.tanks.has(id):
			_draw_turn(mode.game.tanks[id])
	if not mode.can_prepare() or mode.stage == "fly":
		return
	var t: Node2D = mode.my_tank()
	if mode.my_turn():
		_draw_turn(t)
	var d: Dictionary = mode.aim[mode.me()]
	var bright := 1.0 if mode.my_turn() else 0.45
	var from: Vector2 = Sim.muzzle(t.position.x, t.ground_y(), d["a"])
	var col := _kind_col(d["k"])
	# шкала силы
	var dir := Vector2.from_angle(d["a"])
	var side := dir.orthogonal()
	var L := 92.0
	var s0 := from + dir * 10.0
	var wedge := func(k: float, grow: float) -> PackedVector2Array:
		return PackedVector2Array([s0 - side * (2.0 + grow), s0 + side * (2.0 + grow), s0 + dir * (L * k + grow) + side * (2.0 + 8.0 * k + grow), s0 + dir * (L * k + grow) - side * (2.0 + 8.0 * k + grow)])
	_over.draw_colored_polygon(wedge.call(1.0, 2.0), Color(INK, 0.45 * bright))
	var kk: float = float(d["p"]) / 100.0
	_over.draw_colored_polygon(wedge.call(kk, 0.0), Color(Color("ffe066").lerp(Color("ff4a3a"), kk), 0.85 * bright))
	var out: Array = []
	var st: Dictionary = t.st
	var ticks := int(46.0 * float(st.get("cn_sight", 1.0)))
	Sim.trace(mode.h, from, d["a"], d["p"], d["k"], mode.wind, float(st.get("cn_wind", 1.0)), ticks, out)
	for i in out.size():
		var a := bright * (1.0 - 0.6 * float(i) / maxf(1.0, out.size()))
		_over.draw_circle(out[i], 4.2, Color(INK, a))
		_over.draw_circle(out[i], 2.8, Color(col, a))


## Стрелка над тем, чей ход.
func _draw_turn(t: Node2D) -> void:
	var p := t.position + Vector2(0, -100.0 + sin(_time * 5.0) * 4.0)
	_over.draw_colored_polygon(PackedVector2Array([p + Vector2(-13, -12), p + Vector2(13, -12), p + Vector2(0, 9)]), INK)
	_over.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -9), p + Vector2(8, -9), p + Vector2(0, 4)]), Color("ffd84a"))
