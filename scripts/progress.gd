extends Node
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
	["a_modes", "Всё перепробовал", "Сыграйте во все 7 режимов", "modes", 7],
]
const ACH_XP := 40
const MODE_NAMES := {"duel": "Дуэль", "teams": "2 на 2", "ffa": "Раунды", "arena": "Арена", "coop": "Оборона", "poly": "Полигон", "siege": "Штурм"}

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
	return (d[1] % d[3]) if "%d" in d[1] else d[1]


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
			_toast("Задание выполнено: %s  (+%d опыта)" % [quest_text(q), int(d[4])])
	_check_achievements()
	Profile.save()


## Рекорд (максимум): лучшая волна, лучший уровень и т. п.
func record(kind: String, value: int) -> void:
	if value > int(Profile.stats.get(kind, 0)):
		Profile.stats[kind] = value
		_check_achievements()
		Profile.save()


func match_end(won: bool) -> void:
	var key := mode_key()
	event("match")
	if won:
		event("win")
	var played: Dictionary = Profile.stats.get("by_mode", {})
	played[key] = int(played.get(key, 0)) + 1
	Profile.stats["by_mode"] = played
	Profile.stats["modes"] = played.size()
	_check_achievements()
	Profile.save()


func mode_key() -> String:
	if game.mode == "arena":
		return "arena" if game.arena.submode == "ffa" else game.arena.submode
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
			_toast("Достижение: «%s»  (+%d опыта)" % [a[1], ACH_XP])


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
		l.text = "%s %s\n   %d / %d   · награда %d опыта" % ["✓" if q["done"] else "•", quest_text(q), int(q["progress"]), int(d[3]), int(d[4])]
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
		l2.text = "%s %s — %s%s" % ["★" if got else "☆", a[1], a[2], "" if got else "  (%d/%d)" % [cur, int(a[4])]]
		l2.add_theme_font_size_override("font_size", 15)
		l2.modulate = Color(1, 0.9, 0.4) if got else Color(1, 1, 1, 0.6)
		_ach_box.add_child(l2)
	var s: Dictionary = Profile.stats
	var kills := int(s.get("kill", 0))
	var deaths := int(s.get("death", 0))
	var lines: Array = [
		"Матчей: %d" % int(s.get("match", 0)),
		"Побед: %d" % int(s.get("win", 0)),
		"Уничтожено: %d" % kills,
		"Потеряно танков: %d" % deaths,
		"Соотношение: %.2f" % (float(kills) / maxf(1.0, float(deaths))),
		"Карточек взято: %d" % int(s.get("card", 0)),
		"Способностей применено: %d" % int(s.get("ability", 0)),
		"Лучшая волна: %d" % int(s.get("best_wave", 0)),
		"Лучший уровень в «Полигоне»: %d" % int(s.get("best_poly", 0)),
		"Флагов доставлено: %d" % int(s.get("flag", 0)),
		"Построек: %d" % int(s.get("build", 0)),
		"Монет собрано: %d" % int(s.get("coin", 0)),
		"",
		"Сыграно по режимам:",
	]
	var bm: Dictionary = s.get("by_mode", {})
	for k in MODE_NAMES:
		lines.append("  %s — %d" % [MODE_NAMES[k], int(bm.get(k, 0))])
	lines.append("")
	lines.append("Достижений: %d из %d" % [Profile.achievements.size(), ACHIEVEMENTS.size()])
	_stats_label.text = "\n".join(lines)
