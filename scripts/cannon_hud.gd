extends Control
## Панель «Канонады» внизу экрана: угол, сила, топливо, снаряды и кнопка «Огонь»; вверху — чей ход, таймер и ветер.
## Рисуется сама и ловит мышь только на своих кнопках: остальное поле — для прицела.

const Sim := preload("res://scripts/cannon_sim.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const CELL := 52.0
const GAP := 6.0
const H := 74.0
const SIDE := 212.0                # угол, сила и топливо слева
const FIRE_W := 128.0
const ACCENT := Color("ffc74d")

var mode: Node
var _hover := ""
var _panel := Rect2()
var _cells: Dictionary = {}        # снаряд → Rect2
var _fire := Rect2()
var _cell := CELL                  # клетка: сужается, если с карточками снарядов набралось слишком много


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Кнопка — отдельный прозрачный Control: так мимо кнопок клики уходят в поле.
var _hit: Control


func build() -> void:
	_hit = Control.new()
	_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_hit.gui_input.connect(_on_input)
	_hit.mouse_exited.connect(func() -> void: _hover = "")
	add_child(_hit)


func _process(_d: float) -> void:
	visible = mode.on and mode.game.mode == "duel" and mode.game.phase in [mode.game.Phase.COUNTDOWN, mode.game.Phase.FIGHT, mode.game.Phase.ROUND_END]
	if visible:
		_layout()
		queue_redraw()


func kinds() -> Array:
	return mode.ammo.get(mode.me(), {}).keys()


func _layout() -> void:
	var list := kinds()
	_cell = clampf((size.x - 24.0 - SIDE - FIRE_W - 34.0) / maxf(1.0, list.size()) - GAP, 34.0, 66.0 if mode.game.ControlsScript.touch else CELL)
	var w := 14.0 + SIDE + list.size() * (_cell + GAP) + 8.0 + FIRE_W + 12.0
	_panel = Rect2((size.x - w) / 2.0, size.y - H - 8.0, w, H)
	_cells.clear()
	var x := _panel.position.x + 14.0 + SIDE
	for k in list:
		_cells[k] = Rect2(x, _panel.position.y + 9.0, _cell, CELL + 4.0)
		x += _cell + GAP
	_fire = Rect2(x + 8.0, _panel.position.y + 9.0, FIRE_W, H - 18.0)
	_hit.position = _panel.position
	_hit.size = _panel.size
	_hit.visible = mode.can_prepare()


## Касание (координаты экрана). true — попали в панель.
func touch_tap(screen: Vector2) -> bool:
	var p := get_global_transform_with_canvas().affine_inverse() * screen
	if not _hit.visible or not _panel.grow(6.0).has_point(p):
		return false
	if mode.blocked():
		return true
	if _fire.grow(8.0).has_point(p):
		mode.fire()
	for k in _cells:
		if _cells[k].grow(GAP / 2.0 + 1.0).has_point(p):
			mode.pick(k)
	return true


func _on_input(ev: InputEvent) -> void:
	if ev is InputEventMouse:
		var p: Vector2 = ev.position + _panel.position
		_hover = ""
		for k in _cells:
			if _cells[k].has_point(p):
				_hover = k
		if _fire.has_point(p):
			_hover = "!fire"
		if ev is InputEventMouseButton and ev.pressed and not mode.blocked():
			if ev.button_index == MOUSE_BUTTON_LEFT:
				if _hover == "!fire":
					mode.fire()
				elif _hover != "":
					mode.pick(_hover)
			elif ev.button_index == MOUSE_BUTTON_WHEEL_UP:
				mode.pick_next(-1)
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				mode.pick_next(1)
		_hit.accept_event()


func _text(p: Vector2, s: String, fs: int, col: Color, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT, outline := 0) -> void:
	var f := ThemeDB.fallback_font
	if outline > 0:
		draw_string_outline(f, p, s, al, w, fs, outline, Color(0.05, 0.05, 0.08, 0.95))
	draw_string(f, p, s, al, w, fs, col)


func _bar(r: Rect2, k: float, col: Color) -> void:
	draw_rect(r.grow(1.5), Color(0, 0, 0, 0.55))
	draw_rect(r, Color(1, 1, 1, 0.1))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0, 1), r.size.y)), col)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0, 1), 2)), Color(1, 1, 1, 0.3))


## Угол над горизонтом в сторону, куда смотрит ствол.
static func degrees(a: float) -> int:
	return roundi(rad_to_deg(-a if cos(a) >= 0.0 else a + PI))


func _draw() -> void:
	_draw_top()
	if not mode.can_prepare() or not mode.aim.has(mode.me()):
		return
	var d: Dictionary = mode.aim[mode.me()]
	var mine: bool = mode.my_turn()
	draw_style_box(UiTheme.box_once(Color(0.06, 0.075, 0.11, 0.93), Color(ACCENT, 0.85) if mine else Color(1, 1, 1, 0.16), 12, 2), _panel)
	var x := _panel.position.x + 14.0
	var y := _panel.position.y
	# угол со стрелкой направления
	var ang: float = d["a"]
	var c := Vector2(x + 22.0, y + 37.0)
	draw_circle(c, 21.0, Color(0, 0, 0, 0.45))
	draw_arc(c, 21.0, -PI, 0.0, 20, Color(1, 1, 1, 0.3), 2.0, true)
	draw_line(c, c + Vector2.from_angle(ang) * 18.0, ACCENT, 4.0, true)
	_text(Vector2(x + 50.0, y + 32.0), "%d°" % degrees(ang), 24, Color.WHITE)
	_text(Vector2(x + 50.0, y + 50.0), tr("угол"), 13, UiTheme.MUTED)
	var bx := x + 104.0
	_text(Vector2(bx, y + 21.0), tr("сила"), 13, UiTheme.MUTED)
	_text(Vector2(bx, y + 21.0), str(roundi(d["p"])), 16, Color.WHITE, 92.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_bar(Rect2(bx, y + 26.0, 92.0, 8.0), float(d["p"]) / 100.0, Color("ffe066").lerp(Color("ff4a3a"), float(d["p"]) / 100.0))
	var full: float = mode.FUEL * float(mode.my_tank().st.get("cn_fuel", 1.0))
	_text(Vector2(bx, y + 51.0), tr("топливо"), 13, UiTheme.MUTED)
	_bar(Rect2(bx, y + 56.0, 92.0, 8.0), mode.fuel / full if mine else 0.0, Color("7ee081"))
	# снаряды
	var i := 0
	for k in _cells:
		i += 1
		_draw_cell(k, _cells[k], d["k"] == k, i)
	# огонь
	var hot := _hover == "!fire" and mine
	var fc := Color("e8452f") if mine else Color(0.25, 0.27, 0.33)
	draw_style_box(UiTheme.box_once(fc.lightened(0.15) if hot else fc, Color(1, 1, 1, 0.5 if mine else 0.12), 10, 2), _fire)
	_text(_fire.position + Vector2(0, 27), tr("ОГОНЬ"), 22, Color(1, 1, 1, 1.0 if mine else 0.4), FIRE_W, HORIZONTAL_ALIGNMENT_CENTER)
	_text(_fire.position + Vector2(0, 46), mode.game.ControlsScript.kt("Пробел"), 13, Color(1, 1, 1, 0.75 if mine else 0.3), FIRE_W, HORIZONTAL_ALIGNMENT_CENTER)
	# подпись снаряда над панелью
	var show: String = _hover if Sim.KINDS.has(_hover) else d["k"]
	var info: Dictionary = Sim.KINDS[show]
	_text(Vector2(_panel.position.x, y - 11.0), "%s — %s" % [tr(info["name"]), tr(info["desc"])], 16, info["col"].lightened(0.35), _panel.size.x, HORIZONTAL_ALIGNMENT_CENTER, 6)


func _draw_cell(k: String, r: Rect2, sel: bool, no: int) -> void:
	var n: int = int(mode.ammo[mode.me()].get(k, 0))
	var col: Color = Sim.KINDS[k]["col"]
	var off := n == 0
	draw_style_box(UiTheme.box_once(Color(col, 0.32) if sel else (Color(1, 1, 1, 0.14) if _hover == k and not off else Color(0, 0, 0, 0.35)),
		ACCENT if sel else Color(1, 1, 1, 0.14), 8, 3 if sel else 1), r)
	var mod := Color(1, 1, 1, 0.25) if off else Color.WHITE
	var part := "shell_" + k
	if Art.has_part(part):
		Art.draw_part(self, part, r.position + Vector2(_cell / 2.0, 25.0), -0.5, 1.75, Color.WHITE, 0.0, false, mod)
	else:
		draw_circle(r.position + Vector2(_cell / 2.0, 25.0), 12.0, col * mod)
	if no <= 10 and not mode.game.ControlsScript.pad and not mode.game.ControlsScript.touch:
		_text(r.position + Vector2(5, 14), str(no % 10), 11, Color(1, 1, 1, 0.45))
	_text(r.position + Vector2(0, 52), "∞" if n < 0 else str(n), 15, Color(1, 1, 1, 0.35 if off else 0.95), _cell - 5.0, HORIZONTAL_ALIGNMENT_RIGHT, 4)


func _draw_top() -> void:
	var cx := size.x / 2.0
	# ветер
	var w: int = mode.wind
	var r := Rect2(cx - 150.0, 38.0, 300.0, 40.0)
	draw_style_box(UiTheme.box_once(Color(0.06, 0.075, 0.11, 0.86), Color(1, 1, 1, 0.2), 12, 2), r)
	var col := Color("9be7ff").lerp(Color("ff8a5a"), clampf((absf(w) - 2.0) / 8.0, 0.0, 1.0))
	_text(r.position + Vector2(12, 26), tr("ветер"), 16, Color(1, 1, 1, 0.8))
	_text(r.position + Vector2(0, 29), str(absi(w)), 26, col, r.size.x - 14.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# десять стрелочек по направлению ветра: горит столько, сколько его сила; по ним бежит волна
	var dir := signf(w)
	var t0 := Time.get_ticks_msec() * 0.001 * (3.0 + absf(w))
	for i in 10:
		var x := r.position.x + (74.0 + i * 18.0 if dir >= 0.0 else 74.0 + (9 - i) * 18.0) + 9.0
		var y := r.position.y + 20.0
		var lit := i < absi(w)
		var c := Color(col, 0.7 + 0.3 * sin(t0 - i * 0.8)) if lit else Color(1, 1, 1, 0.13)
		draw_polyline(PackedVector2Array([Vector2(x - dir * 5.0, y - 9), Vector2(x + dir * 5.0, y), Vector2(x - dir * 5.0, y + 9)]), c, 5.0 if lit else 3.0, true)
	if mode.stage != "aim" or mode.game.phase != mode.game.Phase.FIGHT:
		return
	var t: String = mode.turn_text()
	var mine: bool = mode.my_turn()
	var sec := maxi(0, ceili(mode.left))
	var hurry := sec <= 5
	_text(Vector2(0, 100.0), t, 17, ACCENT if mine else Color(1, 1, 1, 0.85), size.x, HORIZONTAL_ALIGNMENT_CENTER, 6)
	_text(Vector2(cx + 162.0, 70.0), str(sec), 30, Color("ff6a55") if hurry else Color.WHITE, 60.0, HORIZONTAL_ALIGNMENT_LEFT, 7)
