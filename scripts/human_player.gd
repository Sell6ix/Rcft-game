extends Node
## Тестовый игрок, похожий на человека (--human=кто:режим[:матчей[:секунд[:файл.json]]]).
## Не ИИ соперников, а замена живому игроку на проверках: видит только то, что на экране, узнаёт об этом
## с задержкой, целится мышью с ошибкой, жмёт настоящие клавиши и кнопки меню (human_hands.gd),
## забывает про способность, жадничает и отвлекается. Что его бесило, записывает human_watch.gd.
##   кто:   novice — новичок, usual — обычный, strong — сильный, cheese — ищет самый дешёвый способ выиграть
##   режим: номер в main.MENU_MODES; для сети — host@режим или join@адрес
## С людьми не путать: он находит раздражающее и пустое время, но не говорит, весело ли играть.

const Hands := preload("res://scripts/human_hands.gd")
const Watch := preload("res://scripts/human_watch.gd")
const Sim := preload("res://scripts/cannon_sim.gd")

## react — задержка, с; err — ошибка прицела, рад; lead — какую часть упреждения берёт; dodge — доля
## замеченных снарядов, от которых уходит; ability — как часто вспоминает о способности (раз в секунду);
## lapse — доля времени «завис, думаю»; wrong — путает поворот; read — знаков в секунду; greed — жадность
const WHO := {
	"novice": {"react": 0.42, "err": 0.15, "lead": 0.15, "dodge": 0.12, "ability": 0.05, "lapse": 0.14, "wrong": 0.10, "read": 11.0, "greed": 0.8, "smooth": 8.0, "tremor": 6.0},
	"usual": {"react": 0.30, "err": 0.08, "lead": 0.55, "dodge": 0.40, "ability": 0.25, "lapse": 0.05, "wrong": 0.03, "read": 15.0, "greed": 0.5, "smooth": 12.0, "tremor": 3.5},
	"strong": {"react": 0.21, "err": 0.035, "lead": 0.92, "dodge": 0.75, "ability": 0.8, "lapse": 0.01, "wrong": 0.0, "read": 20.0, "greed": 0.25, "smooth": 18.0, "tremor": 2.0},
	"cheese": {"react": 0.28, "err": 0.07, "lead": 0.6, "dodge": 0.45, "ability": 0.6, "lapse": 0.03, "wrong": 0.02, "read": 18.0, "greed": 0.1, "smooth": 13.0, "tremor": 3.0},
}
const CELL := 40.0

var game: Node
var who := "usual"
var p: Dictionary
var hands: Node
var watch: Node
var mode := 0
var net := ""
var matches := 1
var limit := 900.0
var file := ""
var played := 0
var last_click := -9.0
var back_off := 0.0
var back_way := false
var out: Array = []

var _life := 0.0
var _busy := false
var _eyes: Array = []            # снимки того, что на экране: [время, {id: [где, скорость, здоровье]}, [снаряды]]
var _eye_t := 0.0
var _grid: AStarGrid2D
var _grid_t := 0.0
var _path_t := 0.0
var _way := Vector2.INF
var _goal := Vector2.INF
var _wander := Vector2.INF
var _wander_t := 0.0
var _err := 0.0
var _err_t := 0.0
var _lapse := 0.0
var _swap := 0.0                 # спутал поворот: столько ещё жмёт не ту сторону
var _bul_seen := {}
var _dodge := {}
var _side := 1.0
var _side_t := 0.0
var _trig := 0.0
var _cards_t := 0.0
var _cards_n := -1
var _tab_t := 0.0
var _built := -1
var _poly_plan: Array = []
var _pp := 0
var _aim_mem := {}               # «Канонада»: чему научился по прошлым выстрелам
var _turn := -1
var _menu_fail := 0
var _over_t := 0.0
var _round_t := 0.0
var _use_t := 0.0
var _hint_t := 0.0
var _foe_hits := {}
var _modes: Array = []            # что играть дальше: «5>10» — после «Полигона» выйти в меню и взять «Канонаду»
var _hud_was := {}
var _poke_t := 25.0
var _shape: Node2D
var _shape_t := 0.0


func run(spec: String) -> void:
	var a := spec.split(":")
	who = a[0]
	p = WHO[who]
	if a[1].begins_with("host@") or a[1].begins_with("join@"):
		net = a[1].get_slice("@", 0)
		if net == "host":
			mode = int(a[1].get_slice("@", 1))
		else:
			file = a[1].get_slice("@", 1)       # адрес; файл — последним полем
	else:
		for x in a[1].split(">"):
			_modes.append(int(x))
		mode = _modes.pop_front()
	if a.size() > 2:
		matches = int(a[2])
	if a.size() > 3:
		limit = float(a[3])
	var addr := file
	file = a[4] if a.size() > 4 else ""
	get_window().size = Vector2i(1280, 720)
	hands = Hands.new()
	hands.game = game
	hands.smooth = p["smooth"]
	hands.tremor = p["tremor"]
	add_child(hands)
	watch = Watch.new()
	watch.game = game
	watch.player = self
	add_child(watch)
	await hands.wait(1.0)
	_busy = true
	if net == "host":
		await _host_lobby()
	elif net == "join":
		await _join_lobby(addr)
	else:
		await _pick_mode()
	_busy = false


# ---------- Меню ----------

## Нажать кнопку мышью, как человек. Не сработало — записать и попробовать ещё раз.
func press(target: Variant, what: String) -> bool:
	if not is_instance_valid(target):
		return false
	var ref: WeakRef = weakref(target)      # пока едет мышь, окно может закрыться само
	for i in 3:
		var b: Control = ref.get_ref()
		if b == null or not b.is_visible_in_tree():
			return false
		var hit := [false]
		var cb := func() -> void: hit[0] = true
		if b is BaseButton:
			b.pressed.connect(cb, CONNECT_ONE_SHOT)
		var at: Vector2 = hands.center_of(b)
		b = null
		var under: String = await hands.click(at + Vector2(randf_range(-6, 6), randf_range(-4, 4)))
		last_click = watch.t
		if hit[0]:
			return true
		b = ref.get_ref()
		if b == null or not b.is_visible_in_tree():
			return false            # закрылось раньше, чем успел нажать
		if b is BaseButton and b.pressed.is_connected(cb):
			b.pressed.disconnect(cb)
		watch.note("кнопка не ответила", "%s; под курсором %s%s" % [what, under, "; выключена" if b is BaseButton and b.disabled else ""])
		b = null
		await hands.wait(0.6)
	return false


func button(text: String, root: Control = null) -> BaseButton:
	for b in (root if root else game.ui).find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and str(b.text).contains(text):
			return b
	return null


func _pick_mode() -> void:
	await hands.wait(randf_range(0.5, 1.5))
	if mode < 0:
		await press(button("Ещё"), "Ещё")
		await press(button("Обучение"), "Обучение")
		return
	await press(game.home.btns["mode"], "Выбрать режим")
	await hands.wait(randf_range(0.3, 0.8))
	if not await press(game.menu_modes.cards[mode], "карточка режима"):
		game.call(game.MENU_MODES[mode][4])
		return
	await hands.wait(randf_range(0.5, 1.2))
	await press(game.home.btns["play"], "В бой!")
	await hands.wait(0.5)


## Надоело: пауза, «В меню», другой режим.
func _next_mode() -> void:
	_busy = true
	_life = 0.0
	hands.release()
	var old := mode
	_hud_was = watch.hud_now()
	_save_match("переключился")
	if game.phase == game.Phase.MATCH_OVER:
		await press(button("меню", game.over_panel), "в меню")
	else:
		await hands.tap(KEY_ESCAPE)
		await hands.wait(0.5)
		await press(button("меню", game.pause_panel), "в меню")
	await hands.wait(0.6)
	mode = _modes.pop_front()
	await _pick_mode()
	await hands.wait(6.0)
	watch.new_mode(game.MENU_MODES[mode][0], _hud_was, game.MENU_MODES[old][0])
	_busy = false


## Любопытство: нажать на что-нибудь в углу экрана. Живая кнопка должна хоть что-то сделать.
func _poke(delta: float) -> void:
	_poke_t -= delta
	if _poke_t > 0.0:
		return
	_poke_t = 40.0
	var list: Array = game.hud.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)
	if list.is_empty():
		return
	var b: Button = list[randi() % list.size()]
	var was := _hud_state()
	_busy = true
	var title := b.text.left(40)
	var ok := await press(b, title)
	await hands.wait(0.6)
	if ok and _hud_state() == was:
		watch.note("кнопка ничего не делает", title)
	_busy = false


func _hud_state() -> String:
	var s := ""
	for b in game.hud.find_children("*", "Button", true, false):
		s += b.text + str(b.disabled) + str(b.is_visible_in_tree())
	return s + str(game.card_screen_open())


func _host_lobby() -> void:
	await press(button("С друзьями"), "С друзьями")
	await press(button("Игра по IP"), "Игра по IP")
	await hands.wait(0.4)
	await press(button("Создать игру"), "Создать игру")
	var need := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--human-friends="):
			need = 1 + int(a.substr(16))
	while game.names.size() < need:
		await hands.wait(0.3)
	await _lobby_start()


func _lobby_start() -> void:
	await hands.wait(randf_range(0.8, 1.6))
	await press(game.lobby_modes.cards[mode], "режим в лобби")
	await hands.wait(0.6)
	await press(game.lobby_start_btn, "Начать")
	await hands.wait(1.0)


func _join_lobby(addr: String) -> void:
	await hands.wait(1.5)
	await press(button("С друзьями"), "С друзьями")
	await press(button("Игра по IP"), "Игра по IP")
	await hands.wait(0.4)
	await hands.click(hands.center_of(game.ip_edit))
	await hands.type(addr)
	await press(button("Подключиться"), "Подключиться")
	await hands.wait(1.0)


# ---------- Каждый такт ----------

func _physics_process(delta: float) -> void:
	if hands == null:
		return
	_life += delta
	if _life > limit and not _modes.is_empty() and not _busy:
		_next_mode()
		return
	if _life > limit and _modes.is_empty():
		_finish("время вышло")
		return
	if _busy:
		return
	var ph: int = game.phase
	if ph in [game.Phase.MENU, game.Phase.WAITING]:
		if net == "" and played > 0:
			_finish("в меню")
		return
	if game.card_screen_open():
		_cards(delta)
		return
	_cards_n = -1
	if game.round_panel.visible and not game.over_panel.visible:   # «Арена»: пауза между раундами
		_between(delta)
		return
	if ph == game.Phase.MATCH_OVER:
		_over(delta)
		return
	_over_t = 0.0
	_round_t = 0.0
	if game.scoreboard.visible and not hands.held.has("cards"):
		pass
	_hint(delta)
	if _busy:
		return
	_look(delta)
	if who != "strong" and not (game.mode == "arena" and game.arena.submode == "siege"):
		_poke(delta)
		if _busy:
			return
	if game.cannon.on and game.mode == "duel":
		_cannon(delta)
		return
	if game.mode == "arena" and game.arena.submode == "siege" and game.arena.siege.building:
		_build(delta)
		return
	if _sub() == "trek" and game.arena.trek.view.visible:
		_trek(delta)
		return
	var m: Node2D = watch.me()
	if m == null or m.dead:
		hands.release()
		_eyes.clear()
		return
	_play(m, delta)


## «Поход»: карта и магазин. Думает, жмёт остановку и «В путь»; в магазине берёт, на что хватает.
var _trek_t := 0.0


func _trek(delta: float) -> void:
	hands.release()
	var tk: Node = game.arena.trek
	var me: int = game.multiplayer.get_unique_id()
	_trek_t += delta
	watch.add("t_trek_map", delta)
	if tk.stage == "pick" or _trek_t < 24.0 / float(p["read"]) or tk.votes.has(me):
		return
	if tk.stage == "shop" and (not tk.shop.has(me) or tk.shop[me]["ready"]):
		return
	_busy = true
	_trek_t = 0.0
	if tk.stage == "map":
		var o: Array = tk.options()
		var c: int = o[randi() % o.size()] if who == "novice" else tk._bot_choice(o)
		await press(tk.view._nodes["%d/%d" % [tk.row + 1, c]], "остановка на карте")
		await hands.wait(randf_range(0.3, 0.8))
		if tk.stage == "map" and tk.view._sel >= 0:
			await press(tk.view._go, "В путь")
	else:
		var items: Array = tk.shop[me]["items"]
		var want: Array = range(items.size()).filter(func(i): return items[i][0] != "reroll" and tk.why_not(me, i) == "" and (items[i][0] != "tk_repair" or float(tk.hp[me]) < 0.7))
		if want.is_empty():
			await press(tk.view._go, "Готово")
		else:
			var i: int = want[randi() % want.size()]
			for b in tk.view._shop.get_children():
				if b is Button and b.get_meta("item", -1) == i:
					await press(b, "товар")
					break
	await hands.wait(0.5)
	_busy = false


func _finish(why: String) -> void:
	set_physics_process(false)
	hands.release()
	if watch.t > 5.0:
		_save_match(why)
	var res := {"who": who, "mode": mode, "net": net, "matches": out}
	if file != "":
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(JSON.stringify(res))
		f.close()
	for m in out:
		print("[human] ", who, " ", m["mode"], " ", m["why"], " ", m["sec"], " c, итог ", m["final"], " ", m["n"])
	get_tree().create_timer(0.5 if net != "host" else 2.0).timeout.connect(func() -> void: get_tree().quit())


func _save_match(why: String) -> void:
	var r: Dictionary = watch.report()
	r["why"] = why
	r["mode"] = game.arena.submode if game.mode == "arena" else game.sub_mode()
	r["cards"] = game.cards_taken.get(game.multiplayer.get_unique_id(), []).duplicate()
	r["skill"] = game.bot_skill
	out.append(r)
	watch.reset()


func _over(delta: float) -> void:
	hands.release()
	if _over_t == 0.0:
		played += 1
		_save_match("матч доигран")
		_aim_mem.clear()
	_over_t += delta
	if played >= matches:
		if _over_t > 2.0:
			_finish("всё")
		return
	if _over_t > 4.0 and not _busy and net != "join":
		_busy = true
		_over_t = 0.1
		if net == "host":
			await press(game.lobby_back_btn, "В лобби")
			await _lobby_start()
		else:
			await press(button("Реванш", game.recap_panel) if game.recap_panel.visible else game.rematch_btn, "Реванш")
		await hands.wait(0.5)
		_busy = false


func _between(delta: float) -> void:
	hands.release()
	_round_t += delta
	if _round_t > 2.5 and net != "join" and game.round_next_btn.visible and not game.round_next_btn.disabled:
		_round_t = 0.0
		_busy = true
		if game.arena.limit_hit():
			await press(game.round_finish_btn, "Итоги матча")
		else:
			await press(game.round_next_btn, "Следующий раунд")
		_busy = false


## Подсказка режима: читает и закрывает; новичок читает всю, сильный закрывает сразу.
func _hint(delta: float) -> void:
	if not is_instance_valid(game.hint_panel):
		_hint_t = 0.0
		return
	_hint_t += delta
	var m: Node2D = watch.me()
	if m and not m.dead and _hint_t > 0.5:
		var r: Rect2 = game.hint_panel.get_global_rect()
		var sp: Vector2 = get_viewport().get_canvas_transform() * m.position
		if r.has_point(sp) and game.phase == game.Phase.FIGHT:
			watch.add("t_hint_over_tank", delta)
	var text: String = game.hint_panel.get_meta("label").text
	var need: float = text.length() / float(p["read"]) if who != "strong" else 2.0
	if _hint_t > need and not _busy:
		_busy = true
		_hint_t = 0.0
		await press(game.hint_panel.get_meta("btn"), "Понятно")
		_busy = false


# ---------- Карточки ----------

func _cards(delta: float) -> void:
	hands.release()
	if _cards_n != game._cs_gen:
		_cards_n = game._cs_gen
		_cards_t = 0.0
		for o in game._cs_opts:
			_cards_t += Cards.desc(o).length() / float(p["read"]) / 2.5 + 0.3
		_cards_t = clampf(_cards_t, 1.2, 9.0)
	_cards_t -= delta
	watch.add("t_cards", delta)
	if _cards_t > 0.0 or _busy or not game._cs_ready:
		return
	_busy = true
	var opts: Array = game._cs_opts
	var i := _choose(opts)
	var gen: int = game._cs_gen
	if i < game.pick_row.get_child_count():
		await press(game.pick_row.get_child(i), "карточка")
		await hands.wait(randf_range(0.3, 0.7))
		if gen == game._cs_gen and game.pick_confirm.visible:
			await press(game.pick_confirm, "Взять")
	await hands.wait(0.3)
	_cards_n = -1
	_busy = false


func _choose(opts: Array) -> int:
	var own: Array = game.cards_taken.get(game.multiplayer.get_unique_id(), [])
	var best := 0
	var bv := -1.0
	for i in opts.size():
		var v := randf()
		if str(opts[i]).begins_with("syn_"):
			v += 1.0
		if own.has(opts[i]):
			v += 1.2 if who == "cheese" else -0.2      # «ломающий» складывает одно и то же
		if opts[i] == "tk_repair" and float(game.arena.trek.hp.get(game.multiplayer.get_unique_id(), 1.0)) < 0.55:
			v += 2.0
		if Cards.is_rare(opts[i]) and who != "novice":
			v += 0.4
		if v > bv:
			bv = v
			best = i
	return best


# ---------- Глаза ----------

func _look(delta: float) -> void:
	_eye_t -= delta
	if _eye_t > 0.0:
		return
	_eye_t = 0.05
	var m: Node2D = watch.me()
	if m == null:
		return
	var seen := {}
	for id in game.tanks:
		var o: Variant = game.tanks[id]
		if not is_instance_valid(o) or o == m or o.dead or not watch.on_screen(o.position):
			continue
		var was: Array = _eyes[-1][1].get(id, []) if not _eyes.is_empty() else []
		var v: Vector2 = (o.position - was[0]) / 0.05 if not was.is_empty() else Vector2.ZERO
		if not was.is_empty():
			v = was[1].lerp(v, 0.35)
		seen[id] = [o.position, v.limit_length(700.0), o.hp, o.protect_left > 0.0 or o.block_left > 0.0]
	var bl: Array = []
	for b in game.bullet_layer.get_children():
		if b.get_script() == game.BulletScript and not b.dead and b.owner_id != m.peer_id and not game.same_team(b.owner_id, m.peer_id) and watch.on_screen(b.position):
			bl.append([b.get_instance_id(), b.position, b.dir * b.speed])
	_eyes.append([_life, seen, bl])
	while _eyes.size() > 14:
		_eyes.pop_front()


## То, что игрок уже осознал: картинка с опозданием на его реакцию.
func _seen() -> Array:
	var need: float = _life - float(p["react"])
	for i in range(_eyes.size() - 1, -1, -1):
		if _eyes[i][0] <= need:
			return _eyes[i]
	return [_life, {}, []]


func _los(a: Vector2, b: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, 1)
	return game.world.get_world_2d().direct_space_state.intersect_ray(q).is_empty()


# ---------- Ноги: клавиши езды ----------

func _build_grid(m: Node2D) -> void:
	var r: Rect2 = game.world_rect
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, int(r.size.x / CELL) + 1, int(r.size.y / CELL) + 1)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = r.position + Vector2(CELL, CELL) / 2.0
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var sh := CircleShape2D.new()
	sh.radius = m.radius + 4.0
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = sh
	q.collision_mask = m.collision_mask & ~2
	var space := m.get_world_2d().direct_space_state
	for x in _grid.region.size.x:
		for y in _grid.region.size.y:
			q.transform = Transform2D(0.0, _grid.get_point_position(Vector2i(x, y)))
			if not space.intersect_shape(q, 1).is_empty():
				_grid.set_point_solid(Vector2i(x, y))


func _cell(q: Vector2) -> Vector2i:
	var c := Vector2i(((q - game.world_rect.position) / CELL).floor())
	return c.clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)


func _free_cell(q: Vector2) -> Vector2i:
	var c := _cell(q)
	if not _grid.is_point_solid(c):
		return c
	for r in range(1, 5):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var k := c + Vector2i(dx, dy)
				if _grid.region.has_point(k) and not _grid.is_point_solid(k):
					return k
	return c


func _room(a: Vector2, b: Vector2, m: Node2D) -> bool:
	var e: Vector2 = (b - a).normalized().orthogonal() * (m.radius + 2.0)
	for s in [-1.0, 1.0]:
		var q := PhysicsRayQueryParameters2D.create(a + e * s, b + e * s, m.collision_mask & ~2)
		if not m.get_world_2d().direct_space_state.intersect_ray(q).is_empty():
			return false
	return true


func _drive(m: Node2D, goal: Vector2, delta: float, near := 24.0) -> void:
	_grid_t -= delta
	if _grid == null or _grid_t <= 0.0:
		_grid_t = 2.0
		_build_grid(m)
	_path_t -= delta
	if _path_t <= 0.0 or _way == Vector2.INF or m.position.distance_to(_way) < 20.0:
		_path_t = 0.3
		_way = goal
		if not _room(m.position, goal, m):
			var path := _grid.get_point_path(_free_cell(m.position), _free_cell(goal), true)
			for i in range(mini(path.size() - 1, 9), 0, -1):
				if i <= 1 or _room(m.position, path[i], m):
					_way = path[i]
					break
	var to := _way - m.position
	if goal.distance_to(m.position) < near:
		_steer(m, m.rotation, 0.0)
		return
	_steer(m, to.angle(), to.length())


func _steer(m: Node2D, ang: float, dist: float) -> void:
	if back_off > 0.0:               # упёрся — сдаёт назад и доворачивает, как любой водитель
		back_off -= 1.0 / 60.0
		hands.hold("move_fwd", back_way)
		hands.hold("move_back", not back_way)
		hands.hold("turn_right", _side > 0.0)
		hands.hold("turn_left", _side < 0.0)
		return
	var diff := wrapf(ang - m.rotation, -PI, PI)
	var back := absf(diff) > 2.0 and dist < 260.0
	if back:
		diff = wrapf(diff + PI, -PI, PI)
	var tol := 0.12 if who == "strong" else (0.28 if who == "novice" else 0.18)
	var turn := 0.0 if absf(diff) < tol else signf(diff)
	if _swap > 0.0:
		turn = -turn
	if back:
		turn = -turn
	var go := dist > 4.0 and absf(diff) < 1.1
	hands.hold("move_fwd", go and not back)
	hands.hold("move_back", go and back)
	hands.hold("turn_right", turn > 0.0)
	hands.hold("turn_left", turn < 0.0)


# ---------- Бой ----------

func _play(m: Node2D, delta: float) -> void:
	_lapse -= delta
	_swap -= delta
	if randf() < float(p["wrong"]) * delta:
		_swap = randf_range(0.3, 0.7)
	if _lapse < -1.0 and randf() < float(p["lapse"]) * delta:
		_lapse = randf_range(0.6, 1.8)       # отвлёкся
	if _lapse > 0.0:
		hands.release()
		return
	var see: Array = _seen()
	var foe := _foe(m, see[1])
	var goal := _where(m, foe, see[1], delta)
	if goal == Vector2.INF:
		goal = _roam(m, delta)
	var esc := _threat(m, see[2])
	if esc != Vector2.INF:
		_steer(m, (esc - m.position).angle(), 200.0)
	else:
		_drive(m, goal, delta)
	_aim(m, foe, see[1], delta)
	_buttons(m, foe, see[1], delta)


func _sub() -> String:
	return game.arena.submode if game.mode == "arena" else game.sub_mode()


func _foe(m: Node2D, seen: Dictionary) -> int:
	var best := 0
	var bd := INF
	for id in seen:
		if game.same_team(id, m.peer_id) or not game.tanks.has(id):
			continue
		var d: float = m.position.distance_to(seen[id][0])
		if seen[id][3]:
			d += 400.0                       # защищён: мигает, стрелять бесполезно
		if who == "cheese":
			d += seen[id][2] * 4.0           # добивает раненых
		if not _los(m.position, seen[id][0]):
			d += 350.0
		if d < bd:
			bd = d
			best = id
	return best


func _roam(m: Node2D, delta: float) -> Vector2:
	_wander_t -= delta
	if _wander == Vector2.INF or _wander_t <= 0.0 or m.position.distance_to(_wander) < 60.0:
		_wander_t = 7.0
		var r: Rect2 = game.world_rect.grow(-90)
		_wander = Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
	return _wander


## Куда ехать: у каждого режима своя цель, которую игроку видно на экране или на миникарте.
func _where(m: Node2D, foe: int, seen: Dictionary, delta: float) -> Vector2:
	_side_t -= delta
	if _side_t <= 0.0:
		_side_t = randf_range(0.8, 2.6)
		_side = 1.0 if randf() < 0.5 else -1.0
	var sub := _sub()
	if game.race.on and game.mode == "duel":
		return _race_goal(m)
	if game.football.on and game.mode == "duel":
		return _ball_goal(m)
	if game.hill.on and game.mode == "duel":
		var c: Vector2 = game.world_rect.get_center()
		if who == "cheese" and foe != 0 and game.hill.holder != game.teams[m.peer_id]:
			return c + (m.position - c).normalized() * 260.0        # не лезет, выбивает издалека
		return c + Vector2(60, 0).rotated(_life * 0.6 * _side)
	if sub == "trek":
		var help: Variant = game.arena.trek.ai_goal(m.position, m.peer_id)
		if help != null and who != "novice":
			return help
	if sub == "siege":
		return _siege_goal(m, foe, seen)
	if game.mode == "arena" and game.arena.zone_active:
		var a: Node = game.arena
		if m.position.distance_to(a.zone_center) > a.zone_radius() - 90.0:
			return a.zone_center
	if game.mode == "duel" and game.zone.outside(m.position, 0.85):
		return game.zone.center
	var low: bool = m.hp < float(m.st["max_hp"]) * 0.35
	if foe != 0 and low and randf() > float(p["greed"]) and game.mode == "arena":
		var away: Vector2 = m.position + (m.position - seen[foe][0]).normalized() * 320.0
		return away.clamp(game.world_rect.position + Vector2(60, 60), game.world_rect.end - Vector2(60, 60))
	if sub == "poly":
		if foe != 0 and m.position.distance_to(seen[foe][0]) < 650.0:
			return _dance(m, seen[foe][0], 330.0)
		var s: Node2D = _near_shape(m, 1100.0)
		return s.position + (m.position - s.position).normalized() * 210.0 if s else Vector2.INF
	if game.mode == "arena":
		var orb := _orb(m)
		if foe != 0 and (who == "cheese" and seen[foe][2] < m.hp or who != "cheese" and m.position.distance_to(seen[foe][0]) < 600.0):
			if orb != Vector2.INF and randf() < float(p["greed"]) * 0.5 and m.position.distance_to(orb) < 130.0:
				return orb
			return _dance(m, seen[foe][0], 260.0)
		return orb
	if foe != 0:
		if who == "cheese" and seen.size() > 1 and game.is_ffa():
			var mid: Vector2 = seen.values()[0][0].lerp(seen.values()[1][0], 0.5)
			return (m.position + (m.position - mid).normalized() * 200.0).clamp(Vector2(60, 60), game.world_rect.end - Vector2(60, 60))
		return _dance(m, seen[foe][0], 280.0)
	return Vector2.INF


## Кружит около соперника на удобном расстоянии, а если его закрывает стена — выезжает.
func _dance(m: Node2D, at: Vector2, dist: float) -> Vector2:
	if not _los(m.position, at):
		return at
	var from := (m.position - at)
	var a := from.angle() + 0.55 * _side
	var q := at + Vector2.from_angle(a) * dist
	var r: Rect2 = game.world_rect.grow(-50)
	if not r.has_point(q):
		_side = -_side
		q = q.clamp(r.position, r.end)
	return q


func _near_shape(m: Node2D, far: float) -> Node2D:
	if _life > _shape_t or not is_instance_valid(_shape):
		_shape_t = _life + 0.3
		_shape = game.arena.poly.nearest_shape(m.position, 1100.0)
	return _shape if is_instance_valid(_shape) and m.position.distance_to(_shape.position) < far else null


func _orb(m: Node2D) -> Vector2:
	var best := Vector2.INF
	var bv := 0.0
	var on: Node = game.arena.orbs_node
	if on == null:
		return best
	for id in on.crates:
		var c: Vector2 = on.crates[id][0]
		if watch.on_screen(c):
			var v := 6.0 / (60.0 + m.position.distance_to(c))
			if v > bv:
				bv = v
				best = c
	for id in on.orbs:
		var o: Array = on.orbs[id]
		if watch.on_screen(o[0]):
			var v: float = float(o[1]) / (60.0 + m.position.distance_to(o[0]))
			if v > bv:
				bv = v
				best = o[0]
	return best


func _race_goal(m: Node2D) -> Vector2:
	var r: Node = game.race
	var id: int = m.peer_id
	r.ai_idx[id] = r.ai_idx.get(id, 1)       # середину трассы игрок видит сам
	var w: Array = r.wps()
	var i: int = r.ai_idx[id] % w.size()
	if m.position.distance_to(w[i]) < r.REACH * 0.8:
		r.ai_idx[id] = (i + 1) % w.size()
	var q: Vector2 = w[r.ai_idx[id] % w.size()]
	if r.held.get(id, []).is_empty():
		var bs: Array = r.cur()["boxes"]
		for bi in mini(bs.size(), r.boxes_on.size()):
			if r.boxes_on[bi] and m.position.distance_to(bs[bi]) < 330.0 and (bs[bi] - m.position).normalized().dot((q - m.position).normalized()) > 0.6:
				return bs[bi]
	return q


func _ball_goal(m: Node2D) -> Vector2:
	var f: Node = game.football
	var tm: int = game.teams[m.peer_id]
	var their: Vector2 = f.goal_pos(1 - f.side_of(tm))
	var ball: Vector2 = f.bpos + f.bvel * float(p["lead"]) * 0.3
	var push := (their - ball).normalized()
	var to: Vector2 = ball - m.position
	if to.normalized().dot(push) > 0.75:
		return ball + push * 60.0
	var o := push.orthogonal()
	if o.dot(-to) < 0.0:
		o = -o
	if to.normalized().dot(push) < 0.1 and to.length() < 230.0:
		return ball + o * 110.0 - push * 30.0
	return ball - push * 85.0


func _siege_goal(m: Node2D, foe: int, seen: Dictionary) -> Vector2:
	var s: Node = game.arena.siege
	var tm: int = game.teams[m.peer_id]
	var home: Vector2 = s.BASES[tm]
	for i in s.flags.size():
		if s.flags[i]["state"] == "carried" and int(s.flags[i]["carrier"]) == m.peer_id:
			return home
	if s.flags.size() > tm and s.flags[tm]["state"] == "dropped":
		return s.flags[tm]["pos"]
	var orb := _orb(m)
	if orb != Vector2.INF and m.position.distance_to(orb) < 90.0 + 240.0 * float(p["greed"]):
		return orb
	if foe != 0 and m.position.distance_to(seen[foe][0]) < 420.0 and m.hp > float(m.st["max_hp"]) * 0.4:
		return _dance(m, seen[foe][0], 300.0)
	for i in s.flags.size():
		if i != tm:
			return s.flags[i]["pos"]
	return Vector2.INF


## Замеченный снаряд летит в нас: решил уклониться — едет поперёк.
func _threat(m: Node2D, bullets: Array) -> Vector2:
	var late: float = p["react"]
	for b in bullets:
		if not _dodge.has(b[0]):
			_dodge[b[0]] = randf() < float(p["dodge"])
			if _dodge.size() > 300:
				_dodge.clear()
				return Vector2.INF
		if not _dodge[b[0]]:
			continue
		var v: Vector2 = b[2]
		var at: Vector2 = b[1] + v * late
		var rel := m.position - at
		var along := rel.dot(v.normalized())
		if along < 0.0 or along > v.length() * 0.7:
			continue
		var off := rel.cross(v.normalized())
		if absf(off) < m.radius + 16.0:
			var n := v.normalized().orthogonal()
			if n.dot(rel) < 0.0:
				n = -n
			return m.position + n * 100.0
	return Vector2.INF


func _aim(m: Node2D, foe: int, seen: Dictionary, delta: float) -> void:
	_err_t -= delta
	if _err_t <= 0.0:
		_err_t = randf_range(0.25, 0.7)
		_err = randfn(0.0, float(p["err"]))
	var at := Vector2.INF
	var fire := false
	var spd := float(m.st.get("bullet_speed", 560.0))
	if game.race.on and game.mode == "duel":
		hands.want = hands.to_window(m.position + Vector2.from_angle(m.rotation) * 200.0)
		return
	if game.football.on and game.mode == "duel":
		var f: Node = game.football
		var d: float = m.position.distance_to(f.bpos)
		var their: Vector2 = f.goal_pos(1 - f.side_of(game.teams[m.peer_id]))
		at = f.bpos + f.bvel * d / spd * float(p["lead"])
		fire = (at - m.position).normalized().dot((their - at).normalized()) > (0.2 if who == "novice" else 0.75)
		if foe != 0 and m.position.distance_to(seen[foe][0]) < d * 0.6:
			at = seen[foe][0]
			fire = true
	elif foe != 0:
		var d: float = m.position.distance_to(seen[foe][0])
		at = seen[foe][0] + seen[foe][1] * (d / spd + float(p["react"])) * float(p["lead"])
		fire = _los(m.position, seen[foe][0]) or who == "novice" and randf() < 0.3
		if seen[foe][3] and who != "novice":
			fire = false
	elif _sub() == "poly":
		var s: Node2D = _near_shape(m, 520.0)
		if s:
			at = s.position
			fire = true
	elif _sub() == "siege" and game.mode == "arena":
		pass
	if at == Vector2.INF:
		hands.want = hands.to_window(m.position + Vector2.from_angle(m.rotation) * 180.0)
		hands.hold("fire", false)
		return
	var v := at - m.position
	hands.want = hands.to_window(m.position + v.rotated(_err)).clamp(Vector2(4, 4), Vector2(1276, 716))
	var ready: bool = fire and hands.cursor.distance_to(hands.want) < 45.0
	_trig -= delta
	if _trig <= 0.0:
		_trig = randf_range(0.12, 0.3)
		if ready and m.reload_left > 0.3:
			watch.add("fire_empty")
		hands.hold("fire", ready)


func _buttons(m: Node2D, foe: int, seen: Dictionary, delta: float) -> void:
	_use_t -= delta
	if hands.held.has("ability"):
		hands.hold("ability", false)
	if game.race.on and game.mode == "duel":
		hands.hold("fire", false)
		if not game.race.held.get(m.peer_id, []).is_empty() and _use_t <= 0.0:
			if randf() < delta * (0.4 if who == "novice" else 1.2):
				hands.hold("fire", true)
				_use_t = 1.0
		return
	var near: bool = foe != 0 and m.position.distance_to(seen[foe][0]) < 420.0
	if near and _use_t <= 0.0 and randf() < delta * float(p["ability"]) * (3.0 if m.hp < float(m.st["max_hp"]) * 0.6 else 1.0):
		if m.ability_cd > 0.0:
			watch.add("ability_not_ready")
		hands.hold("ability", true)
		_use_t = 0.8
	if game.mode != "arena":
		return
	var low: bool = m.hp < float(m.st["max_hp"]) * 0.4
	hands.hold("boost", near and low and who != "novice")
	# выбрать накопленное: вспоминает не сразу и когда рядом спокойно
	if not game.arena.my_offers.is_empty():
		watch.add("t_offer_waits", delta)
		_tab_t += delta
		if _tab_t > (9.0 if who == "novice" else 3.0) and foe == 0 and not _busy:
			_tab_t = 0.0
			_busy = true
			hands.release()
			await hands.tap(game.ControlsScript.primary("cards"))
			await hands.wait(0.5)
			if not game.card_screen_open() and not game.arena.my_offers.is_empty():
				watch.note("Tab не открыл карточки", "")
			_busy = false
	if _sub() == "poly":
		_level_up(m)


## «Полигон»: план прокачки на матч; новичок раскидывает как попало.
func _level_up(m: Node2D) -> void:
	var po: Node = game.arena.poly
	if po.points_left(m.peer_id) <= 0 or _use_t > 0.0:
		return
	if _poly_plan.is_empty():
		_poly_plan = range(8)
		_poly_plan.shuffle()
		if who == "cheese":
			_poly_plan = [5, 6, 4, 3, 1, 0, 7, 2]
	_use_t = 0.5
	var lv: Array = po.stat_lv.get(m.peer_id, [])
	var i := randi() % 8
	if who != "novice":
		for k in _poly_plan:
			if lv[k] < po.STAT_MAX:
				i = k
				break
	var was: int = lv[i]
	hands.tap(KEY_1 + i)
	if was < po.STAT_MAX:
		get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if po.stat_lv.has(m.peer_id if is_instance_valid(m) else 0) and int(po.stat_lv[m.peer_id][i]) == was and not game.card_screen_open():
				watch.note("прокачка не сработала", i + 1))


# ---------- «Штурм»: стройка ----------

func _build(_delta: float) -> void:
	var s: Node = game.arena.siege
	hands.release()
	if _busy or _built == s.round_no or not game.siege_panel.visible:
		return
	_built = s.round_no
	_busy = true
	var id: int = game.multiplayer.get_unique_id()
	await hands.wait(randf_range(1.0, 2.5) if who != "novice" else 5.0)
	if game.countdown > 8.0 and not game.siege_btns["upgrade"].disabled and who != "cheese":
		await press(game.siege_btns["upgrade"], "Улучшить танк")
		await hands.wait(0.8)
		if game.card_screen_open():
			await hands.wait(2.0)
			if game.card_screen_open() and game.pick_row.get_child_count() > 0:
				await press(game.pick_row.get_child(_choose(game._cs_opts)), "карточка")
				await hands.wait(0.4)
				if game.pick_confirm.visible:
					await press(game.pick_confirm, "Взять")
				await hands.wait(0.5)
		else:
			watch.note("купил, а карточек нет", "")
	var base: Vector2 = s.BASES[game.teams[id]]
	for kind in ["turret", "mini", "wall", "wall"]:
		if not s.building or game.countdown < 5.0 or game.siege_btns[kind].disabled or game.card_screen_open():
			continue
		await press(game.siege_btns[kind], "постройка " + kind)
		await hands.wait(0.3)
		var had: int = s.structs.size()
		for tr_n in 3:
			var at := base + Vector2.from_angle(randf() * TAU) * randf_range(90.0, 230.0)
			var w: Vector2 = hands.to_window(at)
			if not Rect2(20, 20, 1240, 560).has_point(w):
				continue
			var under: String = await hands.click(w)
			await hands.wait(0.4)
			if s.structs.size() > had:
				break
			watch.note("постройка не встала", "%s: %s%s" % [kind, s.last_deny, "; под курсором " + under if under != "" else ""])
		if s.tool != "":
			await press(game.siege_btns[kind], "отмена постройки")
	if game.siege_btns["ready"].is_visible_in_tree() and not game.siege_btns["ready"].disabled:
		await press(game.siege_btns["ready"], "Готов")
	_busy = false


# ---------- «Канонада» ----------

## Прикидывает на глаз, стреляет, смотрит, куда упало, и поправляет — как человек.
func _cannon(_delta: float) -> void:
	var c: Node = game.cannon
	if not c.my_turn():
		return
	if _turn == c.turn_no * 100 + game.round_num or _busy:
		return
	_turn = c.turn_no * 100 + game.round_num
	_busy = true
	await hands.wait(randf_range(0.6, 1.6) + float(p["react"]))
	var m: Node2D = watch.me()
	var foe := 0
	var bd := INF
	for id in c.alive():
		if c._foe(m.peer_id, id) and absf(game.tanks[id].position.x - m.position.x) < bd:
			bd = absf(game.tanks[id].position.x - m.position.x)
			foe = id
	if foe != 0 and c.my_turn():
		var right: bool = game.tanks[foe].position.x > m.position.x
		var kinds: Array = c.ammo[m.peer_id].keys()
		var full: Array = kinds.filter(func(x): return c.has_ammo(m.peer_id, x))
		var k: String = "ball" if who == "cheese" or randf() < 0.3 else full[randi() % full.size()]
		if k != c.aim[m.peer_id]["k"]:
			await hands.tap(KEY_0 + posmod(kinds.find(k) + 1, 10))
			await hands.wait(0.3)
			if c.aim[m.peer_id]["k"] != k:
				watch.note("снаряд не выбрался", k)
		# верный выстрел портим ошибкой; с каждым выстрелом по той же цели она меньше
		var best := [INF, -PI / 4.0, 60.0]
		var wk := float(m.st.get("cn_wind", 1.0))
		for deg in [45.0, 58.0, 70.0]:
			var a := -deg_to_rad(deg) if right else -PI + deg_to_rad(deg)
			var from: Vector2 = Sim.muzzle(m.position.x, m.ground_y(), a)
			for pw in range(20, 101, 2):
				var d: float = Sim.trace(c.h, from, a, pw, k, c.wind, wk).distance_to(game.tanks[foe].position)
				if d < best[0]:
					best = [d, a, float(pw)]
		var tries: int = _aim_mem.get(foe, 0)
		_aim_mem[foe] = tries + 1
		var err: float = float(p["err"]) * pow(0.65, tries)
		var ang: float = best[1] + randfn(0.0, err)
		var pow_v := clampf(best[2] * (1.0 + randfn(0.0, err * 1.4)), 10.0, 100.0)
		var piv: Vector2 = c.pivot(m)
		await _drag_to(hands.to_window(piv + Vector2.from_angle(ang) * 40.0), hands.to_window(piv + Vector2.from_angle(ang) * c.DRAG_FULL * pow_v / 100.0))
		if c.my_turn():
			var got: Dictionary = c.aim[m.peer_id]
			if absf(got["p"] - pow_v) > 12.0:
				watch.note("прицел мышью не дотянулся", "сила %d вместо %d" % [got["p"], pow_v])
			await hands.wait(randf_range(0.2, 0.7))
			await hands.tap(game.ControlsScript.primary("fire"))
			await hands.wait(0.3)
			if c.my_turn():
				watch.note("выстрел не сработал", "")
		else:
			watch.note("не успел за ход", "")
	_busy = false


func _drag_to(a: Vector2, b: Vector2) -> void:
	var lim := Rect2(2, 2, 1276, 716)
	hands.want = a.clamp(lim.position, lim.end)
	await hands.wait(0.45)
	hands.held["fire"] = true
	hands.mouse(MOUSE_BUTTON_LEFT, true)
	await hands.wait(0.1)
	hands.want = b.clamp(lim.position, lim.end)
	await hands.wait(1.0 if who != "novice" else 1.8)
	hands.held.erase("fire")
	hands.mouse(MOUSE_BUTTON_LEFT, false)
	await hands.wait(0.05)
