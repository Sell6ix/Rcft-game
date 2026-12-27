extends Node2D
## Быстрые фразы и смайлики: колесо выбора, облачко над танком (в лобби — над именем), строка сбоку,
## если говорящего не видно на экране. Свободного текста нет, по сети идёт только id фразы.
##
## Клавиатура: держать T, навести мышь, отпустить; короткое нажатие оставляет колесо открытым до клика.
## Геймпад: B в бою или X на экранах, отклонить правый стик и отпустить.
## Новая фраза: строка в PHRASES, место в PAGES, спрайт emote_<id> (rcft_art/tools/emotes.py), перевод в lang/en.json.

const C := preload("res://scripts/controls.gd")

const PHRASES := {
	"laugh": "Ха-ха!", "gotcha": "Попался!", "miss": "Мимо!", "oops": "Ой…",
	"nice": "Красиво!", "again": "Ещё разок?", "thanks": "Спасибо!", "revenge": "Сейчас отомщу!",
	"cool": "", "cry": "", "shock": "", "sleep": "", "clown": "", "skull": "", "fire": "", "chicken": "",
}
## Колесо: восемь мест по часовой стрелке, первое — сверху.
const PAGES := [
	["laugh", "gotcha", "miss", "revenge", "again", "oops", "thanks", "nice"],
	["cool", "clown", "chicken", "skull", "cry", "shock", "sleep", "fire"],
]
## Чем бот может ответить на фразу.
const REPLIES := {
	"laugh": ["revenge", "miss", "cry"], "gotcha": ["oops", "revenge", "again"], "miss": ["laugh", "revenge", "cool"],
	"oops": ["laugh", "nice"], "nice": ["thanks", "cool"], "again": ["nice", "fire", "revenge"],
	"thanks": ["thanks", "nice"], "revenge": ["laugh", "chicken", "shock", "cool"],
	"cool": ["clown", "nice"], "cry": ["laugh", "thanks"], "shock": ["cool", "laugh"], "sleep": ["revenge", "oops"],
	"clown": ["revenge", "laugh"], "skull": ["shock", "laugh"], "fire": ["cool", "nice"], "chicken": ["revenge", "clown"],
}
const REPLY_CHANCE := 0.35
const TAUNT_CHANCE := 0.12         # бот сам говорит что-то, когда уничтожил человека или уничтожен им
const REPLY_REST := 8000           # мс между фразами ботов
const TAUNT_REST := 20000

const LIFE := 2.8
const FEED_LIFE := 4.0
const HOLD := 0.22
const STICKY_LIFE := 8.0           # забытое колесо закрывается само
const GAP := 1000                  # мс между своими фразами
const BURST := 4                   # и не больше стольких за WINDOW
const WINDOW := 10000
const HEAR := 6                    # больше стольких за WINDOW от одного игрока не показываем (чужая сборка без ограничений)
const RADIUS := 92.0
const DEAD_ZONE := 26.0
const BOTS := 0                    # «номер» всех ботов в списке заглушённых
const INK := Color("14121c")
const PAPER := Color(0.97, 0.97, 0.99, 0.9)

var game: Node
var open := false                  # колесо на экране
var muted: Dictionary = {}         # id игрока (или BOTS) → true, до выхода в меню
var bubbles: Dictionary = {}       # id → {key, t}
var feed: Array = []               # {id, key, t}: говорящего не видно
var page := 0
var lobby_btn: Button
var mute_btn: Button
var _world: Node2D                 # облачка: на земле, под мячом, танками и снарядами
var _overlay: Control
var _sticky := false
var _by_pad := false
var _press := Vector2.ZERO
var _center := Vector2.ZERO
var _hot := -1
var _armed := false                # правый стик был отклонён: отпустят — скажем
var _open_t := 0.0
var _swallow := false              # кнопка, которой закрыли колесо, ещё зажата — не стрелять
var _drawn := false
var _sent: Array = []
var _heard: Dictionary = {}        # id → времена его фраз
var _bot_next := 0                 # хост: раньше этого времени боты молчат
var _bot_due: Dictionary = {}      # хост: {at, id, key, gen}
var _rng := RandomNumberGenerator.new()
var _tex: Dictionary = {}


func _ready() -> void:
	_rng.randomize()
	_world = Node2D.new()
	_world.name = "EmoteBubbles"
	_world.set_meta("keep", true)
	_world.visibility_layer = 4        # как у танков: в повторе гибели облачков нет
	_world.draw.connect(_draw_world)
	game.world.add_child(_world)
	game.world.move_child(_world, game.football.ball.get_index())
	var layer := CanvasLayer.new()
	layer.layer = 21
	add_child(layer)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	layer.add_child(_overlay)
	Art.style_changed.connect(func() -> void: _tex.clear())
	_build_lobby()
	game.pad_nav.device_changed.connect(func(_pad: bool) -> void:
		close()
		refresh_lobby())


## Две кнопки в правом верхнем углу лобби.
func _build_lobby() -> void:
	var row: HBoxContainer = game.lobby_tools
	if row == null:
		row = HBoxContainer.new()
		row.anchor_left = 1.0
		row.anchor_right = 1.0
		row.offset_right = -20
		row.offset_top = 16
		row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		row.add_theme_constant_override("separation", 8)
		game.lobby_panel.add_child(row)
	lobby_btn = game._bar_button("", 130, Color(0.36, 0.28, 0.12), func() -> void: open_wheel(true))
	mute_btn = game._bar_button("Заглушить…", 130, Color(0.2, 0.24, 0.3), func() -> void: game.open_settings("Фразы"))
	mute_btn.tooltip_text = "Чьи фразы и смайлики не показывать"
	for b in [lobby_btn, mute_btn]:
		b.custom_minimum_size = Vector2(138, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		row.add_child(b)
	refresh_lobby()


func refresh_lobby() -> void:
	if C.touch and not C.pad:
		lobby_btn.text = tr("Фразы")
		return
	lobby_btn.text = tr("Фразы (%s)") % ("X" if C.pad else C.key_name(C.primary("emote")))


## Строка для подсказок к режимам.
func hint() -> String:
	if C.touch and not C.pad:
		return tr("Кнопка с облачком вверху — фразы и смайлики для соперников.")
	return tr("B — фразы и смайлики для соперников.") if C.pad else tr("Держите %s — фразы и смайлики для соперников.") % C.key_name(C.primary("emote"))


# ---------- Колесо ----------

func can_say() -> bool:
	if game.phase == game.Phase.MENU or game.tutorial.on or game.pause_open:
		return false
	if (game.settings_panel != null and game.settings_panel.visible) or game.bugreport.visible or game.menu_panel.visible:
		return false
	return _known(multiplayer.get_unique_id())


func _known(id: int) -> bool:
	return game.tanks.has(id) or (game.names.has(id) and (game.phase == game.Phase.WAITING or game.players.has(id)))


func open_wheel(sticky: bool) -> void:
	if not can_say():
		return
	open = true
	_sticky = sticky or C.pad
	_by_pad = C.pad
	C.pad_wheel = _by_pad
	_open_t = 0.0
	_hot = -1
	_armed = false
	var vs := _overlay.size
	_press = _overlay.get_local_mouse_position()
	# с геймпада колесо в углу, чтобы не закрывать свой танк
	_center = Vector2(vs.x - 250.0, vs.y - 230.0) if _by_pad else _press
	if C.touch and not C.pad:
		_center = vs / 2.0
		_press = Vector2(-1000, -1000)     # палец не «стоит» в точке открытия: любое касание — выбор
	_center = _center.clamp(Vector2(250, 175), (vs - Vector2(250, 195)).max(Vector2(250, 175)))
	_overlay.queue_redraw()


func close() -> void:
	if not open:
		return
	open = false
	C.pad_wheel = false
	_swallow = _sticky
	_overlay.queue_redraw()


## Пока колесо открыто «на клик» или с геймпада, огонь и способность не срабатывают.
func eats_fire() -> bool:
	return (open and _sticky) or _swallow


func _choose() -> void:
	var i := _hot
	close()
	if i >= 0:
		say(PAGES[page][i])


func _flip(d: int) -> void:
	page = posmod(page + d, PAGES.size())
	_armed = false
	_hot = -1
	Sfx.play("ui_hover", null, -10.0)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.is_action_pressed("emote") and not ev.is_echo() and not open and can_say():
		open_wheel(false)
		get_viewport().set_input_as_handled()


## Открытое колесо забирает мышь и клавиши раньше танка и экранов.
func _input(ev: InputEvent) -> void:
	if not open or _by_pad:
		return
	var mine := true
	if ev is InputEventKey and ev.is_action_released("emote"):
		if _open_t < HOLD and not _sticky:
			_sticky = true             # короткое нажатие: дальше кликом
		elif not _sticky:
			_choose()
	elif ev is InputEventKey and ev.pressed and not ev.echo and (ev.is_action_pressed("emote") or ev.physical_keycode == KEY_ESCAPE):
		close()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_flip(1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	elif ev is InputEventMouseButton and ev.pressed and _sticky and ev.button_index == MOUSE_BUTTON_LEFT:
		_aim_mouse()
		_choose()
	elif ev is InputEventMouseButton and ev.pressed and _sticky and ev.button_index == MOUSE_BUTTON_RIGHT:
		close()
	else:
		mine = false
	if mine:
		get_viewport().set_input_as_handled()


## Кнопки геймпада, вызывает pad_nav.gd до остальных экранов. true — нажатие забрали.
func pad_button(b: int, on_screen: bool) -> bool:
	if open:
		match b:
			JOY_BUTTON_LEFT_SHOULDER: _flip(-1)
			JOY_BUTTON_RIGHT_SHOULDER: _flip(1)
			JOY_BUTTON_A: _choose()
			JOY_BUTTON_B, JOY_BUTTON_X: close()
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN: pass
			_:
				close()
				return false
		return true
	if b == (JOY_BUTTON_X if on_screen else JOY_BUTTON_B) and can_say():
		open_wheel(true)
		return true
	return false


func _aim_mouse() -> void:
	var p := _overlay.get_local_mouse_position()
	var d := p - _center
	_hot = _sector(d) if p.distance_to(_press) >= DEAD_ZONE and d.length() >= DEAD_ZONE else -1


func _sector(d: Vector2) -> int:
	return posmod(int(round((d.angle() + PI / 2.0) / (TAU / 8.0))), 8)


func _aim_pad() -> void:
	var s: Vector2 = C.pad_stick
	if s.length() > 0.6:
		_hot = _sector(s)
		_armed = true
	elif s.length() < 0.3 and _armed:
		_choose()


# ---------- Сказать и услышать ----------

func _now() -> int:
	return Time.get_ticks_msec()


## Сколько мс ещё молчать.
func wait_left() -> int:
	var now := _now()
	_sent = _sent.filter(func(t): return now - t < WINDOW)
	var w := 0
	if not _sent.is_empty():
		w = GAP - (now - _sent[-1])
	if _sent.size() >= BURST:
		w = maxi(w, WINDOW - (now - _sent[0]))
	return maxi(0, w)


func say(key: String) -> bool:
	if not can_say():
		return false
	if wait_left() > 0:
		Sfx.play("ui_hover", null, -4.0)
		return false
	_sent.append(_now())
	rpc_say.rpc(multiplayer.get_unique_id(), key)
	return true


@rpc("any_peer", "call_local", "reliable")
func rpc_say(id: int, key: String) -> void:
	var me := multiplayer.get_unique_id()
	var from := multiplayer.get_remote_sender_id()
	if from == 0:
		from = me
	if not PHRASES.has(key) or not _known(id) or not (from == id or (from == 1 and game.is_bot(id))):
		return
	if multiplayer.is_server() and not game.is_bot(id):
		_bot_reply(key)
	if id != me and not hears(id):
		return
	var now := _now()
	var log: Array = _heard.get(id, []).filter(func(t): return now - t < WINDOW)
	if log.size() >= HEAR:
		return
	log.append(now)
	_heard[id] = log
	if game.autotest:
		print("[emote] me=%d from=%d %s" % [me, id, key])
	bubbles[id] = {"key": key, "t": 0.0}
	feed = feed.filter(func(f): return f["id"] != id)
	feed.append({"id": id, "key": key, "t": 0.0})
	if feed.size() > 4:
		feed.pop_front()
	Sfx.play("pickup", null, -6.0)


func hears(id: int) -> bool:
	return Profile.emotes_on and not muted.has(BOTS if game.is_bot(id) else id)


func set_muted(id: int, on: bool) -> void:
	if on:
		muted[id] = true
		for k in bubbles.keys():
			if k == id or (id == BOTS and game.is_bot(k)):
				bubbles.erase(k)
		feed = feed.filter(func(f): return bubbles.has(f["id"]))
	else:
		muted.erase(id)


## Живые игроки, кроме себя: их можно заглушить.
func others() -> Array:
	var me := multiplayer.get_unique_id()
	var out: Array = game.names.keys().filter(func(id): return id != me and not game.is_bot(id) and not game.takeover.has(id))
	out.sort()
	return out if game.phase != game.Phase.MENU else []


func reset() -> void:
	close()
	muted.clear()
	bubbles.clear()
	feed.clear()
	_heard.clear()
	_bot_due = {}


# ---------- Боты ----------

func _bots() -> Array:
	return game.recap.ids.filter(func(id): return game.is_bot(id) and game.tanks.has(id))


func _bot_plan(id: int, key: String, rest: int) -> void:
	_bot_next = _now() + rest
	_bot_due = {"at": _now() + _rng.randi_range(700, 1700), "id": id, "key": key, "gen": game.world_gen}


func _bot_reply(key: String) -> void:
	var b := _bots()
	if b.is_empty() or _now() < _bot_next or _rng.randf() > REPLY_CHANCE:
		return
	_bot_plan(b[_rng.randi() % b.size()], REPLIES[key][_rng.randi() % REPLIES[key].size()], REPLY_REST)


## Танк уничтожен (main.rpc_tank_died): бот изредка подначивает человека или огрызается.
func on_death(id: int, attacker: int) -> void:
	if not multiplayer.is_server() or game.is_bot(id) == game.is_bot(attacker) or attacker == 0 or _now() < _bot_next or game.tutorial.on:
		return
	var bot := id if game.is_bot(id) else attacker
	if not _bots().has(bot) or _rng.randf() > TAUNT_CHANCE:
		return
	var pool: Array = ["revenge", "oops", "cry", "nice"] if bot == id else ["gotcha", "laugh", "cool", "again"]
	_bot_plan(bot, pool[_rng.randi() % pool.size()], TAUNT_REST)


# ---------- Каждый кадр ----------

func _process(delta: float) -> void:
	if _swallow and not Input.is_action_pressed("fire") and not Input.is_action_pressed("ability"):
		_swallow = false
	if open:
		_open_t += delta / maxf(0.01, Engine.time_scale)
		if not can_say() or (_sticky and _open_t > STICKY_LIFE):
			close()
		elif _by_pad:
			_aim_pad()
		else:
			_aim_mouse()
	if not _bot_due.is_empty() and _now() >= _bot_due["at"]:
		var d := _bot_due
		_bot_due = {}
		if d["gen"] == game.world_gen and game.tanks.has(d["id"]) and multiplayer.is_server():
			rpc_say.rpc(d["id"], d["key"])
	var real := delta / maxf(0.01, Engine.time_scale)
	for id in bubbles.keys():
		bubbles[id]["t"] += real
		if bubbles[id]["t"] >= LIFE:
			bubbles.erase(id)
	for f in feed:
		f["t"] += real
	feed = feed.filter(func(f): return f["t"] < FEED_LIFE)
	var busy := open or not feed.is_empty() or not bubbles.is_empty()
	if busy or _drawn:
		_world.queue_redraw()
		_overlay.queue_redraw()
	_drawn = busy


## Поверх боя открыт экран: танков не видно, фразы — строками сбоку.
func _covered() -> bool:
	for p in [game.pick_panel, game.over_panel, game.round_panel, game.recap_panel, game.killcam]:
		if p.visible:
			return true
	return game.tour.showing()


## Танк, над которым можно показать облачко: он на экране и его ничто не прячет.
func _tank_on_screen(id: int) -> Node2D:
	var t: Node2D = game.tanks.get(id)
	if t == null or not is_instance_valid(t) or not t.is_visible_in_tree() or _covered():
		return null
	var p: Vector2 = get_viewport().get_canvas_transform() * t.position
	return t if get_viewport().get_visible_rect().grow(-6.0).has_point(p) else null


# ---------- Рисование ----------

func icon(key: String) -> Texture2D:
	if not _tex.has(key):
		var t: Texture2D = Art.tex("emote_" + key)
		_tex[key] = t if t else load("res://art/sprites/cartoon/emote_%s.png" % key)   # простая графика без спрайтов
	return _tex[key]


func _icon_size(key: String) -> float:
	return (32.0 if Art.style == "pixel" else 28.0) if PHRASES[key] != "" else 44.0


func _bubble_size(key: String) -> Vector2:
	var s := _icon_size(key)
	if PHRASES[key] == "":
		return Vector2(s + 10.0, s + 8.0)
	return Vector2(s + 18.0 + ThemeDB.fallback_font.get_string_size(tr(PHRASES[key]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, s + 6.0)


## Облачко: at — кончик хвостика, up — облачко над ним. lim — где оно обязано поместиться (в тех же координатах).
func _bubble(ci: CanvasItem, key: String, at: Vector2, up: bool, k: float, alpha: float, edge: Color, lim: Rect2) -> void:
	var sz := _bubble_size(key)
	var x := clampf(at.x, lim.position.x + sz.x * k / 2.0, maxf(lim.position.x + sz.x * k / 2.0, lim.end.x - sz.x * k / 2.0)) - at.x
	var r := Rect2(x / k - sz.x / 2.0, (-9.0 - sz.y) if up else 9.0, sz.x, sz.y)
	ci.draw_set_transform(at, 0.0, Vector2(k, k))
	var pixel := Art.style == "pixel"
	var paper := Color(PAPER, PAPER.a * alpha)
	var sb := StyleBoxFlat.new()
	sb.bg_color = paper
	sb.border_color = Color(INK, alpha)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0 if pixel else 11)
	sb.anti_aliasing = not pixel
	ci.draw_style_box(sb, r)
	# хвостик и полоска цвета игрока со стороны хвостика
	var y := r.end.y if up else r.position.y
	var s := 1.0 if up else -1.0
	var tx := clampf(0.0, r.position.x + 16.0, r.end.x - 16.0)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(tx - 8, y - 2 * s), Vector2(tx + 8, y - 2 * s), Vector2(tx, y + 9 * s)]), Color(INK, alpha))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(tx - 5, y - 2 * s), Vector2(tx + 5, y - 2 * s), Vector2(tx, y + 5 * s)]), Color(edge, alpha))
	ci.draw_line(Vector2(r.position.x + 12, y - 3.5 * s), Vector2(r.end.x - 12, y - 3.5 * s), Color(edge, alpha), 3.0)
	var i := _icon_size(key)
	var ix := r.position.x + (5.0 if PHRASES[key] == "" else 6.0)
	ci.draw_texture_rect(icon(key), Rect2(ix, r.position.y + (sz.y - i) / 2.0 - s, i, i), false, Color(1, 1, 1, alpha))
	if PHRASES[key] != "":
		ci.draw_string(ThemeDB.fallback_font, Vector2(ix + i + 4.0, r.get_center().y + 5.0 - s), tr(PHRASES[key]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(INK, alpha))
	ci.draw_set_transform(Vector2.ZERO)


## Появление с лёгким «прыжком» и плавное исчезновение: [размер, прозрачность].
func _anim(t: float, life: float) -> Array:
	var k := clampf(t / 0.16, 0.0, 1.0)
	return [lerpf(0.4, 1.0, k) + sin(k * PI) * 0.14, clampf((life - t) / 0.4, 0.0, 1.0)]


func _draw_world() -> void:
	if bubbles.is_empty() or game.phase == game.Phase.WAITING:
		return
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var view: Rect2 = (inv * get_viewport().get_visible_rect()).grow(-6.0)
	var side: bool = game.cannon.on and game.mode == "duel"
	for id in bubbles:
		var t := _tank_on_screen(id)
		if t == null:
			continue
		var key: String = bubbles[id]["key"]
		var an := _anim(bubbles[id]["t"], LIFE)
		var ui := Profile.ui_scale
		var h := (_bubble_size(key).y + 9.0) * ui
		var top: float = (84.0 + (16.0 if t.turret_angle < -0.9 and t.turret_angle > -PI + 0.9 else 0.0)) if side else 24.0 * t.size_k + 24.0 + 14.0 * ui
		if t.is_leader:
			top += 18.0
		if t.dead:
			top = 30.0 * t.size_k
		var up: bool = t.position.y - top - h > view.position.y + 18.0     # вверху экрана счёт
		var at := Vector2(t.position.x, t.position.y - top if up else t.position.y + 22.0 * t.size_k + 34.0)
		var a: float = an[1]
		if side and _shell_near(Rect2(at.x - 100, at.y - h if up else at.y, 200, h).grow(24.0)):
			a *= 0.2
		_bubble(_world, key, at, up, ui * an[0], a, t.color, view)


## «Канонада»: снаряды рисуются ниже облачков, поэтому рядом со снарядом облачко почти прозрачное.
func _shell_near(r: Rect2) -> bool:
	var c: Node2D = game.cannon
	if c.stage != "fly":
		return false
	for s in c.script_now["shells"]:
		var at: Variant = c.view.shell_at(s, c.play_t)
		if at != null and r.has_point(at):
			return true
	return false


## Где в списке лобби написано имя игрока (INF — не нашли).
func _name_spot(id: int) -> Vector2:
	var row: Control = game.lobby_player_rows.get(id)
	if row == null or not is_instance_valid(row) or not row.is_visible_in_tree():
		return Vector2.INF
	# пузырь над серединой строки игрока в левой колонке лобби
	return row.get_global_transform_with_canvas() * Vector2(row.size.x * 0.5, 4.0)


func _color_of(id: int) -> Color:
	if game.tanks.has(id):
		return game.tanks[id].color
	return Color(str(game.profiles.get(id, {}).get("color", "ffffff")))


func _draw_overlay() -> void:
	if game.settings_panel != null and game.settings_panel.visible:
		return
	var rows := 0
	for f in feed:
		var an := _anim(f["t"], FEED_LIFE)
		if game.phase == game.Phase.WAITING:
			var spot := _name_spot(f["id"])
			if spot != Vector2.INF:
				_bubble(_overlay, f["key"], spot, true, Profile.ui_scale * an[0], an[1], _color_of(f["id"]), Rect2(Vector2.ZERO, _overlay.size).grow(-6.0))
				continue
		elif _tank_on_screen(f["id"]) != null:
			continue
		_draw_row(f, rows, an[1])
		rows += 1
	if open and (_open_t >= 0.06 or _by_pad):
		_draw_wheel()


## Строка «имя: фраза» слева под мини-картой. Где сам танк, не показывает.
func _draw_row(f: Dictionary, i: int, alpha: float) -> void:
	var font := ThemeDB.fallback_font
	var nm: String = tr("Вы") if f["id"] == multiplayer.get_unique_id() else str(game.names.get(f["id"], ""))
	var txt: String = tr(PHRASES[f["key"]])
	var w1 := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var w2 := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var k := Profile.ui_scale
	_overlay.draw_set_transform(Vector2(16, 148.0 * k + i * 42.0 * k), 0.0, Vector2(k, k))
	_overlay.draw_rect(Rect2(0, 0, w1 + w2 + 60.0, 38), Color(0.04, 0.05, 0.08, 0.72 * alpha))
	_overlay.draw_rect(Rect2(0, 0, 4, 38), Color(_color_of(f["id"]), alpha))
	_overlay.draw_string(font, Vector2(12, 25), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(_color_of(f["id"]).lightened(0.35), alpha))
	_overlay.draw_texture_rect(icon(f["key"]), Rect2(w1 + 18, 3, 32, 32), false, Color(1, 1, 1, alpha))
	_overlay.draw_string(font, Vector2(w1 + 54, 25), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, alpha))
	_overlay.draw_set_transform(Vector2.ZERO)


func _text(p: Vector2, txt: String, size: int, col: Color, align: int) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	p.x -= w * [0.0, 0.5, 1.0][align]
	_overlay.draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, INK)
	_overlay.draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw_wheel() -> void:
	var wait := wait_left()
	_overlay.draw_circle(_center, RADIUS + 34.0, Color(0.03, 0.04, 0.07, 0.5))
	_overlay.draw_arc(_center, RADIUS + 34.0, 0, TAU, 64, Color(1, 1, 1, 0.3), 2.0, true)
	for i in 8:
		var key: String = PAGES[page][i]
		var dir := Vector2.UP.rotated(i * TAU / 8.0)
		var p := _center + dir * RADIUS
		var sel := i == _hot
		var s := 56.0 if sel else 44.0
		if sel:
			var a := dir.angle()
			var pts := PackedVector2Array()
			for j in 9:
				pts.append(_center + Vector2.from_angle(a - TAU / 16.0 + TAU / 8.0 * j / 8.0) * (RADIUS + 34.0))
			for j in 9:
				pts.append(_center + Vector2.from_angle(a + TAU / 16.0 - TAU / 8.0 * j / 8.0) * 40.0)
			_overlay.draw_colored_polygon(pts, Color(1.0, 0.78, 0.3, 0.35))
		_overlay.draw_texture_rect(icon(key), Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s)), false, Color(1, 1, 1, 0.4 if wait > 0 else 1.0))
		if PHRASES[key] != "":
			var q := _center + dir * (RADIUS + 42.0)
			var al := 1 if i % 4 == 0 else (0 if i < 4 else 2)
			q.y += -2.0 if i == 0 else (16.0 if i == 4 else 6.0)
			_text(q, tr(PHRASES[key]), 18 if sel else 16, Color("ffd66b") if sel else Color.WHITE, al)
	if wait > 0:
		_text(_center + Vector2(0, 8), str(ceili(wait / 1000.0)), 24, Color(1, 0.7, 0.5), 1)
	else:
		for i in PAGES.size():
			_overlay.draw_circle(_center + Vector2((i - 0.5) * 16.0, 0), 5.0 if i == page else 3.0, Color(1, 1, 1, 0.95 if i == page else 0.45))
	var other := tr("смайлики") if page == 0 else tr("фразы")
	_text(_center + Vector2(0, RADIUS + (78.0 if page == 0 else 58.0)), "%s — %s" % ["LB / RB" if _by_pad else tr("колёсико"), other], 14, Color(1, 1, 1, 0.8), 1)
