extends Node
## Что бесит (--human, см. human_player.gd): смотрит на матч глазами одного игрока и записывает
## неприятное — смерть, которую нельзя было увидеть, оглушения подряд, ожидание, кнопки без ответа,
## надписи, которые не успеть прочитать, разгром без шансов. Само в игру не вмешивается.

const READ_CPS := 14.0        # знаков в секунду: быстрое чтение с экрана, когда заняты руки
const EVENTS_MAX := 400

var game: Node
var player: Node
var t := 0.0
var ev: Array = []            # [время, что, подробности]
var n := {}                   # счётчики
var _bul := {}                # снаряд → [сколько на экране, хозяин, где был]
var _hits: Array = []         # [когда, урон, причина, видел ли стрелка, сколько видел снаряд]
var _hp := -1.0
var _was_dead := true
var _spawn_t := 0.0
var _dead_t := 0.0
var _noact := 0.0
var _stun: Array = []
var _spin := false
var _slow := false
var _lab := {}                # надпись → [текст, показана, с какого времени]
var _lab_t := 0.0
var _over_t := 0.0
var _over_seen := {}
var _push_t := 0.0
var _push_from := Vector2.ZERO
var _phase := -1
var _score_t := 0.0
var _leads: Array = []        # [время, мой счёт, лучший чужой]
var _seen_foe := 0.0
var _idle := 0.0
var _foe_gap := 0.0
var _ball_v := Vector2.ZERO
var _ball_ric := false


func add(what: String, amount := 1.0) -> void:
	n[what] = float(n.get(what, 0.0)) + amount


func note(what: String, info: Variant = "") -> void:
	add(what)
	if ev.size() < EVENTS_MAX:
		ev.append([snappedf(t, 0.1), what, info])


func reset() -> void:
	t = 0.0
	ev = []
	n = {}
	_hits.clear()
	_stun.clear()
	_leads.clear()
	_hp = -1.0
	_was_dead = true
	_over_seen.clear()
	_foe_gap = 0.0


func me() -> Node2D:
	var k: Variant = game.tanks.get(game.multiplayer.get_unique_id())
	return k if is_instance_valid(k) else null


func on_screen(p: Vector2, pad := 10.0) -> bool:
	return get_viewport().get_visible_rect().grow(pad).has_point(get_viewport().get_canvas_transform() * p)


func _physics_process(delta: float) -> void:
	if game == null or game.phase == game.Phase.MENU or game.phase == game.Phase.WAITING:
		return
	t += delta
	add("t_" + str(game.Phase.keys()[game.phase]).to_lower(), delta)
	if game.killcam.active:
		add("t_killcam", delta)
		var mt := me()
		if mt and not mt.dead and game.phase == game.Phase.FIGHT:
			add("t_blind", delta)          # танк уже в бою, а экран закрыт повтором
	_labels(delta)
	_overlaps(delta)
	if game.phase != _phase:
		_phase = game.phase
	if game.cannon.on and game.mode == "duel":
		_cannon(delta)
		return
	_bullets(delta)
	if game.football.on:
		_ball()
	_body(delta)
	_score(delta)


## Мяч дёрнулся от снаряда: летел тот прямо или уже отскочил от стены, куда никто не целился.
func _ball() -> void:
	var f: Node = game.football
	if f.bvel.distance_to(_ball_v) > 90.0 and f.by_shot:
		add("ball_shot")
		if _ball_ric:
			add("ball_ricochet")
	_ball_v = f.bvel
	_ball_ric = false
	for b in game.bullet_layer.get_children():
		if b.get_script() == game.BulletScript and b.bounces_done > 0 and b.position.distance_to(f.bpos) < 80.0:
			_ball_ric = true


## Что из надписей и кнопок боя видно сейчас (чтобы заметить оставшееся от прошлого режима).
func hud_now() -> Dictionary:
	var out := {}
	for c in game.hud.find_children("*", "", true, false):
		if (c is Label or c is Button) and c.is_visible_in_tree() and plain(c.text).strip_edges().length() > 3:
			out[c] = plain(c.text)
	return out


func new_mode(name: String, was: Dictionary, was_name: String) -> void:
	var now := hud_now()
	for c in now:
		if was.has(c) and was[c] == now[c]:
			_once("осталось от прошлого режима", "%s → %s: %s" % [was_name, name, str(now[c]).left(50).replace("\n", " / ")])


# ---------- Свой танк ----------

func _bullets(delta: float) -> void:
	var now := {}
	for b in game.bullet_layer.get_children():
		if b.get_script() != game.BulletScript or b.dead:
			continue
		var k: int = b.get_instance_id()
		var old: Array = _bul.get(k, [0.0, b.owner_id, b.position])
		now[k] = [old[0] + (delta if on_screen(b.position) else 0.0), b.owner_id, b.position]
	for k in _bul:
		if not now.has(k) and _bul[k].size() < 4:
			var o: Array = _bul[k].duplicate()
			o.append(1)        # пропал в этот кадр: мог попасть
			now[k] = o
	_bul = now


func _cause(m: Node2D, lost: float) -> Array:
	var best: Array = []
	var bd: float = m.radius + 60.0
	for k in _bul:
		var b: Array = _bul[k]
		var d: float = m.position.distance_to(b[2])
		if d < bd and b[1] != m.peer_id:
			bd = d
			best = b
	if lost > 3.0 and not best.is_empty():
		var sh: Variant = game.tanks.get(best[1])
		return ["снаряд", is_instance_valid(sh) and on_screen(sh.position), best[0]]
	if m.poison_left > 0.0 and lost < 12.0:
		return ["яд", true, 9.0]
	if m.burn_left > 0.0 and lost < 6.0:
		return ["огонь", true, 9.0]
	var a: Node = game.arena
	if game.mode == "arena" and a.zone_active and m.position.distance_to(a.zone_center) > a.zone_radius():
		return ["зона", true, 9.0]
	if game.mode == "duel" and game.zone.outside(m.position) and lost < 9.0:
		return ["зона", true, 9.0]
	if m.push.length() > 100.0:
		return ["взрыв или таран", true, 1.0]
	return ["другое", true, 1.0]


func _body(delta: float) -> void:
	var m := me()
	if m == null:
		return
	if m.dead:
		if not _was_dead:
			_died(m)
		_was_dead = true
		_dead_t += delta
		add("t_dead", delta)
		if game.phase == game.Phase.FIGHT:
			add("t_dead_fight", delta)
		return
	if _was_dead:
		if _dead_t > 0.2:
			var w := snappedf(_dead_t, 0.1)
			if w > 12.0:
				note("долго ждал после гибели", w)
			add("waits")
			add("wait_sum", _dead_t)
		_was_dead = false
		_dead_t = 0.0
		_spawn_t = 0.0
		_noact = 0.0
		_hp = m.hp
		_hits.clear()
		_foe_gap = 0.0
	if game.phase != game.Phase.FIGHT:
		_hp = m.hp
		return
	add("t_alive", delta)
	_spawn_t += delta
	if m.hp < _hp - 0.4:
		var lost: float = _hp - m.hp
		var c := _cause(m, lost)
		_hits.append([t, lost, c[0], c[1], c[2]])
		add("dmg_" + c[0], lost)
		if not c[1]:
			add("dmg_offscreen", lost)
		if _spawn_t < 1.0:
			note("ранен сразу после появления", c[0])
	_hp = m.hp
	# оглушение и замедление
	if m.spin_left > 0.0:
		add("t_stun", delta)
		if not _spin:
			_stun.append(t)
			add("stuns")
			_stun = _stun.filter(func(x): return t - x < 12.0)
			if _stun.size() >= 3:
				note("оглушили 3 раза за 12 секунд")
				_stun.clear()
	_spin = m.spin_left > 0.0
	if m.slow_left > 0.0:
		add("t_slow", delta)
	# упёрся: газ нажат, а танк стоит
	var pushing: bool = player.hands.held.has("move_fwd") or player.hands.held.has("move_back")
	if pushing and game.can_act() and m.spin_left <= 0.0:
		if _push_t == 0.0:
			_push_from = m.position
		_push_t += delta
		if _push_t > 1.0:
			if m.position.distance_to(_push_from) < 25.0:
				add("t_stuck", _push_t)
				note("застрял", _at(m.position))
				player.back_off = randf_range(0.35, 0.7)
				player.back_way = player.hands.held.has("move_back")
			_push_t = 0.0
	else:
		_push_t = 0.0
	# враг на экране
	var foe := false
	for id in game.tanks:
		var o: Variant = game.tanks[id]
		if is_instance_valid(o) and id != m.peer_id and not o.dead and not game.same_team(id, m.peer_id) and on_screen(o.position):
			foe = true
			break
	if foe:
		_foe_gap = 0.0
		_seen_foe += delta
	else:
		_foe_gap += delta
		add("t_no_foe", delta)
		if _foe_gap > 20.0:
			note("20 секунд никого не видно")
			_foe_gap = 0.0


func _at(p: Vector2) -> String:
	return "%d,%d" % [int(p.x), int(p.y)]


func _died(m: Node2D) -> void:
	var cause := {}
	var hid := 0.0
	var fast := 0.0
	var all := 0.0
	var first := t
	for h in _hits:
		if t - h[0] > 3.5:
			continue
		first = minf(first, h[0])
		all += h[1]
		cause[h[2]] = float(cause.get(h[2], 0.0)) + h[1]
		if not h[3]:
			hid += h[1]
		if h[4] < player.p["react"]:
			fast += h[1]
	var top := ""
	for k in cause:
		if top == "" or cause[k] > cause[top]:
			top = k
	var burst := t - first
	var info := {"after_spawn": snappedf(_spawn_t, 0.1), "burst": snappedf(burst, 0.1), "by": top, "hp": snappedf(_hp, 1.0), "max": snappedf(float(m.st["max_hp"]), 1.0), "at": _at(m.position)}
	note("погиб", info)
	if _hp > float(m.st["max_hp"]) * 0.85 and all <= 0.0:
		note("убит одним попаданием с полного здоровья", info)
	if all > 0.0 and hid > all * 0.5:
		note("убит из-за края экрана", info)
	if all > 0.0 and fast > all * 0.7 and burst < 1.0:
		note("убит мгновенно, без шанса", info)
	if _spawn_t < 5.0 and game.mode == "arena" or _spawn_t < 3.5 and game.score_mode() != null:
		note("убит сразу после появления", info)
	_push_t = 0.0


# ---------- Счёт: разгром и отыгрыш ----------

func standing() -> Array:
	var id: int = game.multiplayer.get_unique_id()
	var mine := 0.0
	var best := 0.0
	if game.mode == "arena":
		var a: Node = game.arena
		if a.submode == "siege":
			for tm in a.siege.team_wins.size():
				if tm == int(game.teams.get(id, 0)):
					mine = a.siege.team_wins[tm]
				else:
					best = maxf(best, a.siege.team_wins[tm])
		elif a.submode != "coop":
			var s: Dictionary = a.poly.total if a.submode == "poly" else a.score
			for k in s:
				if k == id:
					mine = s[k]
				elif not game.same_team(k, id):
					best = maxf(best, s[k])
	else:
		var tm: int = game.teams.get(id, 0)
		for k in game.wins:
			if k == tm:
				mine = game.wins[k]
			elif game.team_ids().has(k):
				best = maxf(best, game.wins[k])
	return [mine, best]


func _score(delta: float) -> void:
	_score_t -= delta
	if _score_t > 0.0:
		return
	_score_t = 5.0
	var s := standing()
	_leads.append([snappedf(t, 1), s[0], s[1]])


# ---------- Экран ----------

static func plain(s: String) -> String:
	var out := ""
	for ch in s:
		if not ch in "0123456789.,:":
			out += ch
	return out


func _labels(delta: float) -> void:
	_lab_t -= delta
	if _lab_t > 0.0:
		return
	_lab_t = 0.1
	var now := {}
	for l in game.ui.find_children("*", "Label", true, false):
		if not l.is_visible_in_tree() or l.modulate.a < 0.2:
			continue
		var s := plain(l.text).strip_edges()
		if s.length() < 6:
			continue
		var k: int = l.get_instance_id()
		var old: Array = _lab.get(k, [])
		now[k] = [s, old[1], l.text] if not old.is_empty() and old[0] == s else [s, t, l.text]
	for k in _lab:
		var o: Array = _lab[k]
		# строка состояния просто обновилась — это не пропавшее сообщение
		if now.has(k) and (now[k][0] == o[0] or now[k][0].similarity(o[0]) > 0.5) or o[0].begins_with("Вы «"):
			continue
		var shown: float = t - o[1]
		var need: float = str(o[2]).length() / READ_CPS + 0.3
		var by_me: bool = t - player.last_click < 0.6
		if shown < need * 0.75 and shown > 0.0 and not by_me:
			var key: String = "текст:" + str(o[0]).left(60)
			if not _over_seen.has(key):
				_over_seen[key] = true
				note("не успеть прочитать", "%.1f с из %.1f: %s" % [shown, need, str(o[2]).left(90).replace("\n", " / ")])
	_lab = now


func _text_rect(l: Label) -> Rect2:
	var f := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var sz := f.get_multiline_string_size(tr(l.text), HORIZONTAL_ALIGNMENT_LEFT, l.size.x if l.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0, fs)
	var r := l.get_global_rect()
	var x := r.position.x
	match l.horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER: x += (r.size.x - sz.x) / 2.0
		HORIZONTAL_ALIGNMENT_RIGHT: x += r.size.x - sz.x
	var y := r.position.y
	match l.vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER: y += (r.size.y - sz.y) / 2.0
		VERTICAL_ALIGNMENT_BOTTOM: y += r.size.y - sz.y
	return Rect2(x, y, sz.x, sz.y)


## Надписи поверх надписей и за краем экрана.
func _overlaps(delta: float) -> void:
	_over_t -= delta
	if _over_t > 0.0:
		return
	_over_t = 0.7
	var list: Array = []
	var scr := get_viewport().get_visible_rect()
	for l in game.hud.find_children("*", "Label", true, false) + ([game.hint_panel.get_meta("label")] if is_instance_valid(game.hint_panel) else []):
		if l.is_visible_in_tree() and l.modulate.a > 0.5 and l.text.strip_edges() != "":
			var r := _text_rect(l)
			list.append([l, r])
			if not scr.grow(4.0).encloses(r):
				_once("текст за краем экрана", "%s | %s" % [l.text.left(60).replace("\n", " / "), r])
	if game.pick_panel.visible or game.pause_open or game.over_panel.visible:
		return
	for i in list.size():
		for j in range(i + 1, list.size()):
			var x: Rect2 = list[i][1].intersection(list[j][1])
			var small: float = minf(list[i][1].get_area(), list[j][1].get_area())
			if x.get_area() > small * 0.25 and x.size.y > 6.0:
				_once("надпись на надписи", "%s | %s" % [list[i][0].text.left(50).replace("\n", " / "), list[j][0].text.left(50).replace("\n", " / ")])


func _once(what: String, info: String) -> void:
	var key: String = what + plain(info).left(80)
	if not _over_seen.has(key):
		_over_seen[key] = true
		note(what, info)


# ---------- «Канонада» ----------

func _cannon(delta: float) -> void:
	var c: Node = game.cannon
	var m := me()
	if m == null or game.phase != game.Phase.FIGHT:
		return
	if m.dead:
		add("t_dead_fight", delta)
	elif not c.my_turn():
		add("t_not_my_turn", delta)
	else:
		add("t_my_turn", delta)


func report() -> Dictionary:
	var out := {}
	for k in n:
		out[k] = snappedf(n[k], 0.1)
	if game.mode == "arena" and game.arena.submode == "poly":
		var id: int = game.multiplayer.get_unique_id()
		out["level"] = int(game.arena.level.get(id, 0))
		out["stats"] = str(game.arena.poly.stat_lv.get(id, []))
		out["levels"] = str(game.arena.level)
	return {"sec": snappedf(t, 0.1), "n": out, "ev": ev, "score": _leads, "final": standing()}
