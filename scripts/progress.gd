extends Node
const UiFit := preload("res://scripts/ui_fit.gd")
## Задания дня, достижения и статистика игрока (хранятся локально в профиле).
## Другие скрипты сообщают события: game.progress.event("kill"), record("best_wave", 7), match_end(won).

## [id, текст, событие, цель, опыт]
const QUESTS := [
	["q_kills", "Уничтожьте %d танков", "kill", 12, 60],
	["q_matches", "Сыграйте %d матча", "match", 3, 50],
	["q_win", "Победите в матче", "win", 1, 70],
	["q_cards", "Возьмите %d карточек", "card", 8, 50],
	["q_waves", "Отбейте %d волн в «Обороне»", "wave", 5, 60],
	["q_flag", "Доставьте флаг в «Штурме»", "flag", 1, 80],
	["q_build", "Поставьте %d построек в «Штурме»", "build", 10, 50],
	["q_coins", "Соберите %d монет в «Штурме»", "coin", 40, 50],
	["q_shapes", "Разбейте %d фигур в «Полигоне»", "shape", 60, 50],
	["q_ability", "Используйте способность %d раз", "ability", 15, 40],
]
## [id, название, описание, статистика, цель]
const ACHIEVEMENTS := [
	["a_win1", "Первая победа", "Выиграйте любой матч", "win", 1],
	["a_win10", "Ветеран", "10 побед в матчах", "win", 10],
	["a_kill50", "Охотник", "Уничтожьте 50 танков", "kill", 50],
	["a_kill300", "Гроза полей", "Уничтожьте 300 танков", "kill", 300],
	["a_match25", "Завсегдатай", "Сыграйте 25 матчей", "match", 25],
	["a_cards50", "Коллекционер", "Возьмите 50 карточек", "card", 50],
	["a_syn", "Синергия", "Возьмите карточку со ★", "synergy", 1],
	["a_wave10", "Стена", "Доживите до 10-й волны в «Обороне»", "best_wave", 10],
	["a_wave20", "Несокрушимые", "Доживите до 20-й волны", "best_wave", 20],
	["a_poly30", "Эволюция", "30 уровень в «Полигоне»", "best_poly", 30],
	["a_poly45", "Вершина", "45 уровень в «Полигоне»", "best_poly", 45],
	["a_flag1", "Похититель", "Доставьте флаг в «Штурме»", "flag", 1],
	["a_flag10", "Мастер штурма", "Доставьте 10 флагов", "flag", 10],
	["a_build50", "Строитель", "Поставьте 50 построек", "build", 50],
	["a_modes", "Всё перепробовал", "Сыграйте в 7 разных режимов", "modes", 7],
]
const ACH_XP := 40
const MODE_NAMES := {"duel": "Дуэль", "teams": "2 на 2", "ffa": "Раунды", "arena": "Арена", "coop": "Оборона", "poly": "Полигон", "siege": "Штурм", "football": "Футбол", "hill": "Царь горы", "cannon": "Канонада"}

var game: Node
var panel: ColorRect
var _quest_box: VBoxContainer
var _ach_box: VBoxContainer
var _stats_label: Label


func _ready() -> void:
	ensure_quests()


func today() -> String:
	return Time.get_date_string_from_system()


func ensure_quests() -> void:
	if Profile.quest_day == today() and Profile.quests.size() == 3:
		return
	Profile.quest_day = today()
	Profile.quests = _roll(3, [])
	Profile.save()


func _roll(n: int, exclude: Array) -> Array:
	var pool: Array = QUESTS.filter(func(q): return not exclude.has(q[0]))
	pool.shuffle()
	var out: Array = []
	for q in pool.slice(0, n):
		out.append({"id": q[0], "progress": 0, "done": false})
	return out


func _quest_def(id: String) -> Array:
	for q in QUESTS:
		if q[0] == id:
			return q
	return []


func quest_text(q: Dictionary) -> String:
	var d := _quest_def(q["id"])
	if d.is_empty():
		return "?"
	return (tr(d[1]) % d[3]) if "%d" in d[1] else tr(d[1])


## Событие от игры (только для своего танка).
func event(kind: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	ensure_quests()
	Profile.stats[kind] = int(Profile.stats.get(kind, 0)) + amount
	for q in Profile.quests:
		var d := _quest_def(q["id"])
		if d.is_empty() or q["done"] or d[2] != kind:
			continue
		q["progress"] = mini(int(d[3]), int(q["progress"]) + amount)
		if int(q["progress"]) >= int(d[3]):
			q["done"] = true
			Profile.add_xp(int(d[4]))
			_toast(tr("Задание выполнено: %s  (+%d опыта)") % [quest_text(q), int(d[4])])
	_check_achievements()
	Profile.save()


## Рекорд (максимум): лучшая волна, лучший уровень и т. п.
func record(kind: String, value: int) -> void:
	if value > int(Profile.stats.get(kind, 0)):
		Profile.stats[kind] = value
		_check_achievements()
		Profile.save()


## rated = false — ничья или матч без соперников: рейтинг не меняется.
func match_end(won: bool, rated: bool = true) -> void:
	var key := mode_key()
	event("match")
	if won:
		event("win")
	var played: Dictionary = Profile.stats.get("by_mode", {})
	played[key] = int(played.get(key, 0)) + 1
	Profile.stats["by_mode"] = played
	Profile.stats["modes"] = played.size()
	if rated:
		_rate_match(won)
	_check_achievements()
	Profile.save()


# ---------- Рейтинг и друзья ----------
## Рейтинг по системе Эло (старт 1000) меняется только в матчах против живых игроков.
## Каждый считает свой рейтинг сам по рейтингам соперников из лобби.
const K_FACTOR := 32.0


func _rate_match(won: bool) -> void:
	var me := game.multiplayer.get_unique_id()
	var my_team: int = int(game.teams.get(me, -999))
	var opp: Array = []
	var mates: Array = []
	for id in game.players:
		var pid := int(id)
		if pid <= 0 or pid == me or not game.profiles.has(pid):
			continue
		var same: bool = my_team != -999 and int(game.teams.get(pid, -998)) == my_team
		if game.mode == "arena" and game.arena.submode == "coop":
			same = true
		(mates if same else opp).append(pid)
	for pid in opp + mates:
		_remember(pid, won if opp.has(pid) else null)
	if opp.is_empty():
		return
	var sum := 0.0
	for pid in opp:
		sum += clampf(float(game.profiles[pid].get("rt", 1000)), 100.0, 4000.0)
	var opp_rt := sum / opp.size()
	var e := 1.0 / (1.0 + pow(10.0, (opp_rt - Profile.rating) / 400.0))
	var before := int(round(Profile.rating))
	Profile.rating = maxf(100.0, Profile.rating + K_FACTOR * ((1.0 if won else 0.0) - e))
	var after := int(round(Profile.rating))
	Profile.stats["rated"] = int(Profile.stats.get("rated", 0)) + 1
	_toast(tr("Рейтинг: %d → %d (%s%d)") % [before, after, "+" if after >= before else "", after - before])


## Запоминаем друга: его статистику из лобби и наш общий счёт.
func _remember(pid: int, i_won: Variant) -> void:
	var p: Dictionary = game.profiles[pid]
	var n: String = str(p.get("name", "?")).left(24)
	var f: Dictionary = Profile.friends.get(n, {})
	var st: Dictionary = p.get("st", {}) if typeof(p.get("st", {})) == TYPE_DICTIONARY else {}
	f["rt"] = clampi(int(p.get("rt", 1000)), 100, 4000)
	f["m"] = maxi(0, int(st.get("m", 0))) + 1
	f["w"] = maxi(0, int(st.get("w", 0)))
	f["k"] = maxi(0, int(st.get("k", 0)))
	f["lv"] = clampi(int(st.get("lv", 1)), 1, 999)
	f["seen"] = today()
	f["together"] = int(f.get("together", 0)) + 1
	if i_won != null:
		if i_won:
			f["beat"] = int(f.get("beat", 0)) + 1
		else:
			f["lost"] = int(f.get("lost", 0)) + 1
	Profile.friends[n] = f


func friends_rows() -> Array:
	var rows: Array = [{"name": Profile.nickname + " (вы)", "rt": int(round(Profile.rating)), "m": int(Profile.stats.get("match", 0)),
		"w": int(Profile.stats.get("win", 0)), "k": int(Profile.stats.get("kill", 0)), "lv": Profile.level(), "me": true}]
	for n in Profile.friends:
		var f: Dictionary = Profile.friends[n]
		var r := f.duplicate()
		r["name"] = n
		rows.append(r)
	rows.sort_custom(func(a, b): return int(a["rt"]) > int(b["rt"]))
	return rows


func mode_key() -> String:
	if game.mode == "arena":
		return "arena" if game.arena.submode == "ffa" else game.arena.submode
	if game.football.on:
		return "football"
	if game.hill.on:
		return "hill"
	if game.cannon.on:
		return "cannon"
	if game.is_ffa():
		return "ffa"
	return "teams" if game.players.size() > 2 else "duel"


func _check_achievements() -> void:
	for a in ACHIEVEMENTS:
		if Profile.achievements.has(a[0]):
			continue
		if int(Profile.stats.get(a[3], 0)) >= int(a[4]):
			Profile.achievements.append(a[0])
			Profile.add_xp(ACH_XP)
			Net.steam_achievement(a[0])
			_toast(tr("Достижение: «%s»  (+%d опыта)") % [tr(a[1]), ACH_XP])


func _toast(t: String) -> void:
	if game == null:
		return
	if game.autotest:
		print("[progress] ", t)
	game.flash_text(t, 2.5)
	Sfx.play("level", null, -4.0)


func quests_done() -> int:
	ensure_quests()
	return Profile.quests.filter(func(q): return q["done"]).size()


# ---------- Окно ----------

func open() -> void:
	if panel == null:
		_build()
	ensure_quests()
	_refresh()
	panel.visible = true
	panel.move_to_front()


func _build() -> void:
	panel = ColorRect.new()
	panel.color = Color(0.04, 0.05, 0.08, 0.97)
	panel.size = Vector2(1280, 720)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	game.ui.add_child(panel)
	var title := Label.new()
	title.text = "Задания, достижения, статистика"
	title.add_theme_font_size_override("font_size", 32)
	title.size = Vector2(1280, 44)
	title.position = Vector2(0, 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)
	_quest_box = _column(Vector2(40, 90), 380, "Задания дня")
	_ach_box = _column(Vector2(450, 90), 420, "Достижения")
	var sbox := _column(Vector2(900, 90), 340, "Статистика")
	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 14)
	sbox.add_child(_stats_label)
	var close := Button.new()
	close.text = "Назад"
	close.position = Vector2(540, 650)
	close.size = Vector2(200, 48)
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_font_size_override("font_size", 20)
	close.pressed.connect(func() -> void:
		panel.visible = false
		game.refresh_progress_btn())
	panel.add_child(close)
	var fr := Button.new()
	fr.text = "Рейтинг друзей"
	fr.position = Vector2(900, 650)
	fr.size = Vector2(240, 48)
	fr.focus_mode = Control.FOCUS_NONE
	fr.add_theme_font_size_override("font_size", 20)
	fr.pressed.connect(open_friends)
	panel.add_child(fr)
	UiFit.frame(panel)


var _fpanel: ColorRect
var _fgrid: GridContainer


func open_friends() -> void:
	if panel == null:
		_build()
	if _fpanel == null:
		_fpanel = ColorRect.new()
		_fpanel.color = Color(0.04, 0.05, 0.08, 0.98)
		_fpanel.size = Vector2(1280, 720)
		_fpanel.mouse_filter = Control.MOUSE_FILTER_STOP
		game.ui.add_child(_fpanel)
		var t := Label.new()
		t.text = "Рейтинг друзей"
		t.add_theme_font_size_override("font_size", 32)
		t.size = Vector2(1280, 44)
		t.position = Vector2(0, 20)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_fpanel.add_child(t)
		var sub := Label.new()
		sub.text = "Рейтинг растёт за победы над живыми игроками (против сильных — больше). Друзья попадают сюда после общего матча."
		sub.modulate = Color(1, 1, 1, 0.6)
		sub.size = Vector2(1280, 24)
		sub.position = Vector2(0, 68)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_fpanel.add_child(sub)
		var sc := ScrollContainer.new()
		sc.position = Vector2(60, 110)
		sc.size = Vector2(1160, 520)
		_fpanel.add_child(sc)
		_fgrid = GridContainer.new()
		_fgrid.columns = 9
		_fgrid.add_theme_constant_override("h_separation", 26)
		_fgrid.add_theme_constant_override("v_separation", 8)
		sc.add_child(_fgrid)
		var back := Button.new()
		back.text = "Назад"
		back.position = Vector2(540, 650)
		back.size = Vector2(200, 48)
		back.focus_mode = Control.FOCUS_NONE
		back.add_theme_font_size_override("font_size", 20)
		back.pressed.connect(func() -> void: _fpanel.visible = false)
		_fpanel.add_child(back)
		UiFit.frame(_fpanel)
	for c in _fgrid.get_children():
		c.queue_free()
	var heads := ["#", "Игрок", "Рейтинг", "Уровень", "Матчей", "Побед", "Уничтожил", "Сыграли вместе", "Ваш счёт с ним"]
	for h in heads:
		_fgrid.add_child(_cell(h, 15, Color(1, 1, 1, 0.55)))
	var rows := friends_rows()
	for i in rows.size():
		var r: Dictionary = rows[i]
		var me: bool = r.get("me", false)
		var col := Color(0.6, 1.0, 0.8) if me else Color.WHITE
		var medal: String = ["🥇", "🥈", "🥉"][i] if i < 3 else str(i + 1)
		var vals := [medal, str(r["name"]), str(int(r["rt"])), str(int(r.get("lv", 1))), str(int(r.get("m", 0))), str(int(r.get("w", 0))), str(int(r.get("k", 0))),
			"—" if me else str(int(r.get("together", 0))), "—" if me else "%d : %d" % [int(r.get("beat", 0)), int(r.get("lost", 0))]]
		for v in vals:
			_fgrid.add_child(_cell(v, 18, col))
	if rows.size() == 1:
		var l := _cell("Пока только вы. Сыграйте с друзьями через Steam или по IP — они появятся здесь.", 16, Color(1, 1, 1, 0.6))
		var holder := Control.new()  # длинная строка не должна растягивать первую колонку
		holder.add_child(l)
		_fgrid.add_child(holder)
	_fpanel.visible = true
	_fpanel.move_to_front()


func _cell(text: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.modulate = col
	return l


func _column(pos: Vector2, w: float, head: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.position = pos
	box.size = Vector2(w, 540)
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var l := Label.new()
	l.text = head
	l.add_theme_font_size_override("font_size", 21)
	l.modulate = Color(1, 0.85, 0.5)
	box.add_child(l)
	return box


func _refresh() -> void:
	for box in [_quest_box, _ach_box]:
		for i in range(box.get_child_count() - 1, 0, -1):
			var c: Node = box.get_child(i)
			box.remove_child(c)
			c.queue_free()
	for q in Profile.quests:
		var d := _quest_def(q["id"])
		if d.is_empty():
			continue
		var l := Label.new()
		l.text = tr("%s %s\n   %d / %d   · награда %d опыта") % ["✓" if q["done"] else "•", quest_text(q), int(q["progress"]), int(d[3]), int(d[4])]
		l.add_theme_font_size_override("font_size", 16)
		l.modulate = Color(0.6, 1, 0.6) if q["done"] else Color.WHITE
		_quest_box.add_child(l)
		var bar := ProgressBar.new()
		bar.max_value = float(d[3])
		bar.value = float(q["progress"])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(360, 8)
		_quest_box.add_child(bar)
	var rr := Button.new()
	rr.text = "Заменить невыполненные (раз в день)"
	rr.focus_mode = Control.FOCUS_NONE
	rr.disabled = Profile.reroll_day == today()
	rr.pressed.connect(func() -> void:
		var keep: Array = Profile.quests.filter(func(q): return q["done"])
		var ids: Array = Profile.quests.map(func(q): return q["id"])
		Profile.quests = keep + _roll(3 - keep.size(), ids)
		Profile.reroll_day = today()
		Profile.save()
		_refresh())
	_quest_box.add_child(rr)
	var note := Label.new()
	note.text = "Новые задания — каждый день."
	note.modulate = Color(1, 1, 1, 0.55)
	_quest_box.add_child(note)
	for a in ACHIEVEMENTS:
		var got: bool = Profile.achievements.has(a[0])
		var l2 := Label.new()
		var cur: int = mini(int(Profile.stats.get(a[3], 0)), int(a[4]))
		l2.text = "%s %s — %s%s" % ["★" if got else "☆", tr(a[1]), tr(a[2]), "" if got else "  (%d/%d)" % [cur, int(a[4])]]
		l2.add_theme_font_size_override("font_size", 15)
		l2.modulate = Color(1, 0.9, 0.4) if got else Color(1, 1, 1, 0.6)
		_ach_box.add_child(l2)
	var s: Dictionary = Profile.stats
	var kills := int(s.get("kill", 0))
	var deaths := int(s.get("death", 0))
	var lines: Array = [
		tr("Матчей: %d") % int(s.get("match", 0)),
		tr("Побед: %d") % int(s.get("win", 0)),
		tr("Уничтожено: %d") % kills,
		tr("Потеряно танков: %d") % deaths,
		tr("Соотношение: %.2f") % (float(kills) / maxf(1.0, float(deaths))),
		tr("Рейтинг: %d (матчей с людьми: %d)") % [int(round(Profile.rating)), int(s.get("rated", 0))],
		tr("Карточек взято: %d") % int(s.get("card", 0)),
		tr("Способностей применено: %d") % int(s.get("ability", 0)),
		tr("Лучшая волна: %d") % int(s.get("best_wave", 0)),
		tr("Лучший уровень в «Полигоне»: %d") % int(s.get("best_poly", 0)),
		tr("Флагов доставлено: %d") % int(s.get("flag", 0)),
		tr("Построек: %d") % int(s.get("build", 0)),
		tr("Монет собрано: %d") % int(s.get("coin", 0)),
		"",
		"Сыграно по режимам:",
	]
	var bm: Dictionary = s.get("by_mode", {})
	# режимы — по два в строке, чтобы колонка влезала в 720 px по высоте
	var ks: Array = MODE_NAMES.keys()
	for i in range(0, ks.size(), 2):
		var part: Array = []
		for k in ks.slice(i, i + 2):
			part.append("%s — %d" % [tr(MODE_NAMES[k]), int(bm.get(k, 0))])
		lines.append("  " + "   ·   ".join(part))
	lines.insert(0, tr("Достижений: %d из %d") % [Profile.achievements.size(), ACHIEVEMENTS.size()])
	_stats_label.text = "\n".join(lines)
