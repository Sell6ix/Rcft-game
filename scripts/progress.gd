extends Node
const UiFit := preload("res://scripts/ui_fit.gd")
## Задания дня, достижения и статистика игрока (хранятся локально в профиле).
## Другие скрипты сообщают события: game.progress.event("kill"), record("best_wave", 7), match_end(won).

## [id, текст, событие, цель, опыт, режим]. Режим "" — задание выполняется почти в любом режиме.
## В тройку дня попадает хотя бы одно такое и не больше одного задания на режим, см. _roll.
const QUESTS := [
	["q_kills", "Уничтожьте %d танков", "kill", 12, 60, ""],
	["q_matches", "Сыграйте %d матча", "match", 3, 50, ""],
	["q_win", "Победите в матче", "win", 1, 70, ""],
	["q_cards", "Возьмите %d карточек", "card", 8, 50, ""],
	["q_ability", "Используйте способность %d раз", "ability", 15, 40, ""],
	["q_waves", "Отбейте %d волн в «Обороне»", "wave", 5, 60, "coop"],
	["q_trek", "Выиграйте %d боёв в «Походе»", "trek_fight", 6, 60, "trek"],
	["q_trek_boss", "Победите босса в «Походе»", "trek_boss", 1, 80, "trek"],
	["q_flag", "Доставьте флаг в «Штурме»", "flag", 1, 80, "siege"],
	["q_build", "Поставьте %d построек в «Штурме»", "build", 10, 50, "siege"],
	["q_coins", "Соберите %d монет в «Штурме»", "coin", 40, 50, "siege"],
	["q_shapes", "Разбейте %d фигур в «Полигоне»", "shape", 60, 50, "poly"],
	["q_goal", "Забейте %d гола в «Футболе»", "goal", 3, 60, "football"],
	["q_goal_push", "«Футбол»: закатите гол корпусом, а не выстрелом", "goal_push", 1, 60, "football"],
	["q_save", "«Футбол»: отбейте %d мяча, летящих в ваши ворота", "save", 3, 60, "football"],
	["q_hill", "«Царь горы»: наберите %d очков на горе", "hill", 40, 60, "hill"],
	["q_hill_kill", "«Царь горы»: уничтожьте %d врагов, пока они на горе", "hill_kill", 12, 60, "hill"],
	["q_cn_hit", "Попадите по врагу %d раз в «Канонаде»", "cn_hit", 8, 60, "cannon"],
	["q_cn_behind", "«Канонада»: попадите %d раза по врагу, спрятанному за высоким холмом", "cn_behind", 3, 70, "cannon"],
	["q_race", "Выиграйте %d заезда в «Гонках»", "race_win", 2, 60, "race"],
	["q_race_hit", "«Гонки»: оглушите соперников предметами %d раз", "race_hit", 6, 60, "race"],
	["q_tour", "Доиграйте до конца турнир из трёх или более матчей", "tour", 1, 90, "tour"],
]
## Картинка режима в списке заданий.
const QUEST_ICONS := {"": "deadeye", "coop": "barrier", "trek": "mode_trek", "siege": "cls_mortar", "poly": "cls_buckshot", "football": "mode_football", "hill": "mode_hill",
	"cannon": "mode_cannon", "race": "turbo", "tour": "ach_tour"}
## [id, название, описание, статистика, цель, картинка]
const ACHIEVEMENTS := [
	["a_win1", "Первая победа", "Выиграйте любой матч", "win", 1, "ach_win1"],
	["a_win10", "Ветеран", "10 побед в матчах", "win", 10, "ach_win10"],
	["a_kill50", "Охотник", "Уничтожьте 50 танков", "kill", 50, "deadeye"],
	["a_kill300", "Гроза полей", "Уничтожьте 300 танков", "kill", 300, "execute"],
	["a_match25", "Завсегдатай", "Сыграйте 25 матчей", "match", 25, "ach_match25"],
	["a_cards50", "Коллекционер", "Возьмите 50 карточек", "card", 50, "ach_cards50"],
	["a_syn", "Синергия", "Возьмите карточку со ★", "synergy", 1, "ach_syn"],
	["a_modes", "Всё перепробовал", "Сыграйте в 7 разных режимов", "modes", 7, "ach_modes"],
	["a_modes_all", "Мастер на все руки", "Сыграйте во все 12 режимов", "modes", 12, "ach_modes_all"],
	["a_goal10", "Бомбардир", "Забейте 10 голов в «Футболе»", "goal", 10, "ach_goal"],
	["a_goal_far", "Пушечный удар", "Забейте 3 гола выстрелом со своей половины поля", "goal_far", 3, "ach_goal_far"],
	["a_hat", "Хет-трик", "Забейте три гола подряд, пока никто другой не забил", "best_goal_row", 3, "ach_hat"],
	["a_save", "Вратарь", "Отбейте 25 мячей, летящих в ваши ворота", "save", 25, "ach_save"],
	["a_hill", "Хозяин горы", "Наберите 500 очков в «Царе горы»", "hill", 500, "ach_hill"],
	["a_hold", "Не сдвинуть", "Продержитесь на горе одни 10 секунд подряд", "best_hold", 10, "ach_hold"],
	["a_hill_kill", "Долой с трона", "Уничтожьте 100 врагов, пока они на горе", "hill_kill", 100, "ach_hill_kill"],
	["a_cn_behind", "Из-за бугра", "«Канонада»: 30 раз попадите по врагу за высоким холмом", "cn_behind", 30, "ach_cn_behind"],
	["a_cn_kinds", "Весь арсенал", "«Канонада»: раньте врагов 15 разными видами оружия", "cn_kinds", 15, "ach_cn_kinds"],
	["a_cn_fall", "Земля ушла из-под ног", "«Канонада»: 10 раз раньте врага падением", "cn_fall", 10, "ach_cn_fall"],
	["a_race10", "Гонщик", "Выиграйте 10 заездов", "race_win", 10, "ach_race"],
	["a_race_tail", "Из хвоста в чемпионы", "Уйдите на последний круг последним и выиграйте заезд", "race_tail", 1, "ach_race_tail"],
	["a_tour", "Кубок ваш", "Победите в турнире из трёх или более матчей", "tour_win", 1, "ach_tour"],
	["a_tour_clean", "Без осечек", "Будьте первым в каждом матче турнира", "tour_clean", 1, "ach_tour_clean"],
	["a_wave10", "Стена", "Доживите до 10-й волны в «Обороне»", "best_wave", 10, "armor"],
	["a_wave20", "Несокрушимые", "Доживите до 20-й волны", "best_wave", 20, "barrier"],
	["a_trek", "Дошли до конца", "Пройдите поход из трёх актов", "trek_win", 1, "ach_trek"],
	["a_trek_solo", "Один в поле воин", "Пройдите три акта «Похода» в одиночку", "trek_solo", 1, "ach_trek_solo"],
	["a_trek_clean", "Все вернулись", "Пройдите три акта «Похода», не потеряв ни одного танка", "trek_clean", 1, "ach_trek_clean"],
	["a_trek_hard", "Крепкий орешек", "Пройдите «Поход» на суровой сложности", "best_danger", 3, "ach_trek_hard"],
	["a_trek_mad", "Безумству храбрых", "Пройдите «Поход» на безумной сложности", "best_danger", 5, "ach_trek_mad"],
	["a_poly30", "Эволюция", "30 уровень в «Полигоне»", "best_poly", 30, "pc_star"],
	["a_poly45", "Вершина", "45 уровень в «Полигоне»", "best_poly", 45, "pc_titan"],
	["a_flag1", "Похититель", "Доставьте флаг в «Штурме»", "flag", 1, "ach_flag1"],
	["a_flag10", "Мастер штурма", "Доставьте 10 флагов", "flag", 10, "ach_flag10"],
	["a_build50", "Строитель", "Поставьте 50 построек", "build", 50, "ab_wall"],
]
const ACH_XP := 40
const MODE_NAMES := {"duel": "Дуэль", "teams": "2 на 2", "ffa": "Раунды", "arena": "Арена", "coop": "Оборона", "poly": "Полигон", "siege": "Штурм", "race": "Гонки", "football": "Футбол", "hill": "Царь горы", "cannon": "Канонада", "trek": "Поход"}

const SAVE_EVERY := 3.0

var game: Node
var _save_in := 0.0
var panel: ColorRect
var _quest_box: VBoxContainer
var _ach_box: VBoxContainer
var _ach_head: Label
var _stats_label: Label


func _ready() -> void:
	ensure_quests()


func _process(delta: float) -> void:
	if _save_in > 0.0:
		_save_in -= delta
		if _save_in <= 0.0:
			Profile.save()


func _exit_tree() -> void:
	_flush()


## Очки на горе, монеты и фигуры капают каждую секунду: пишем файл не чаще раза в SAVE_EVERY.
func _save_soon() -> void:
	if _save_in <= 0.0:
		_save_in = SAVE_EVERY


func _flush() -> void:
	if _save_in > 0.0:
		_save_in = 0.0
		Profile.save()


func today() -> String:
	return Time.get_date_string_from_system()


func ensure_quests() -> void:
	if Profile.quest_day == today() and Profile.quests.size() == 3:
		return
	Profile.quest_day = today()
	Profile.quests = _roll(3, [])
	Profile.save()


## n новых заданий к уже имеющимся keep. exclude — эти id не выдавать.
func _roll(n: int, exclude: Array, keep: Array = []) -> Array:
	var pool: Array = QUESTS.filter(func(q): return not exclude.has(q[0]))
	pool.shuffle()
	var modes: Array = keep.map(func(q): return _quest_mode(q["id"]))
	var out: Array = []
	while out.size() < n:
		# последнее место — для общего задания, если его ещё нет: иначе день целиком из режимов, которые сегодня не играют
		var general: bool = out.size() == n - 1 and not modes.has("")
		var fit: Array = pool.filter(func(q): return q[5] == "" if general else (q[5] == "" or not modes.has(q[5])))
		if fit.is_empty():
			break
		pool.erase(fit[0])
		modes.append(fit[0][5])
		out.append({"id": fit[0][0], "progress": 0, "done": false})
	return out


func _quest_mode(id: String) -> String:
	var d := _quest_def(id)
	return "" if d.is_empty() else str(d[5])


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
			Profile.tokens += int(d[4])
			Profile.add_xp(int(d[4]))
			_toast(tr("Задание выполнено: %s  (+%d опыта и жетонов)") % [quest_text(q), int(d[4])])
	_check_achievements()
	_save_soon()


## Хост: событие, которое может решить только он, достаётся игроку id (ботам и вышедшим — нет).
func give(id: int, kind: String) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or game.takeover.has(id):
		return
	if id == multiplayer.get_unique_id():
		event(kind)
	elif multiplayer.get_peers().has(id):
		rpc_give.rpc_id(id, kind)


@rpc("authority", "call_remote", "reliable")
func rpc_give(kind: String) -> void:
	event(kind)


## Коллекция: сколько разных what набралось за всё время.
func collect(kind: String, what: String) -> void:
	var got: Array = Profile.stats.get(kind + "_list", [])
	if got.has(what):
		return
	got.append(what)
	Profile.stats[kind + "_list"] = got
	record(kind, got.size())


## Рекорд (максимум): лучшая волна, лучший уровень и т. п.
func record(kind: String, value: int) -> void:
	if value > int(Profile.stats.get(kind, 0)):
		Profile.stats[kind] = value
		_check_achievements()
		_save_soon()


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
		_tune_bots(key, won)
	if game.autotest:
		print("[progress] статистика ", Profile.stats)
	_check_achievements()
	_save_in = 0.0
	Profile.save()


# ---------- Сложность ботов «авто» ----------
## Новичок начинает с лёгких. Две победы подряд — боты сильнее, два поражения подряд — слабее; у каждого режима свой счёт.
## «Оборона» и «Поход» всегда кончаются гибелью или пройденной картой, поэтому по их итогам сложность не меняется.
const NEWBIE := 5   # столько матчей игрок считается новичком


func bot_level(key: String) -> int:
	return clampi(int(Profile.bot_lv.get(key, {}).get("lv", 0 if int(Profile.stats.get("match", 0)) < NEWBIE else 1)), 0, 2)


func _tune_bots(key: String, won: bool) -> void:
	if not game.bot_auto or game.autotest or not game.multiplayer.is_server() or not game._solo_match():
		return
	if key in ["coop", "trek"] or not game.players.any(func(id): return int(id) < 0):
		return
	var was: int = game.bot_skill   # на этой сложности матч и сыгран
	var run := int(Profile.bot_lv.get(key, {}).get("run", 0))
	run = maxi(run, 0) + 1 if won else mini(run, 0) - 1
	var lv := was
	if absi(run) >= 2:
		lv = clampi(was + signi(run), 0, 2)
		run = 0
	Profile.bot_lv[key] = {"lv": lv, "run": run}
	if lv != was:
		_toast(tr("Боты в этом режиме станут сильнее") if lv > was else tr("Боты в этом режиме станут слабее"))


## Поход пройден. Короткий (меньше трёх актов) достижений не даёт.
func trek_done(acts: int, solo: bool, clean: bool, danger := 1) -> void:
	if acts < 3:
		return
	event("trek_win")
	if solo:
		event("trek_solo")
	if clean:
		event("trek_clean")
	record("best_danger", danger)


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
		if game.mode == "arena" and game.arena.pve():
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
	if game.race.on:
		return "race"
	if game.is_ffa():
		return "ffa"
	return "teams" if game.players.size() > 2 else "duel"


func _check_achievements() -> void:
	for a in ACHIEVEMENTS:
		if Profile.achievements.has(a[0]):
			continue
		if int(Profile.stats.get(a[3], 0)) >= int(a[4]):
			Profile.achievements.append(a[0])
			Profile.tokens += ACH_XP
			Profile.add_xp(ACH_XP)
			Net.steam_achievement(a[0])
			_toast(tr("Достижение: «%s»  (+%d опыта и жетонов)") % [tr(a[1]), ACH_XP])


func _toast(t: String) -> void:
	if game == null:
		return
	if game.autotest:
		print("[progress] ", t)
	game.toast(t)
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
	panel = preload("res://scripts/backdrop.gd").new()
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
	_quest_box = _column(Vector2(40, 90), 360, "Задания дня")
	_ach_head = _column(Vector2(430, 90), 470, "").get_child(0)
	var sc := ScrollContainer.new()
	sc.position = Vector2(430, 126)
	sc.size = Vector2(480, 508)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(sc)
	_ach_box = VBoxContainer.new()
	_ach_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_box.add_theme_constant_override("separation", 6)
	sc.add_child(_ach_box)
	var sbox := _column(Vector2(940, 90), 310, "Статистика")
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
	fr.position = Vector2(940, 650)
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
		_fpanel = preload("res://scripts/backdrop.gd").new()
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


## Картинка слева, содержимое справа. В «классике» картинок нет.
func _with_icon(icon: String, size: int, body: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var pic := TextureRect.new()
	pic.texture = Art.icon(icon)
	pic.visible = pic.texture != null
	pic.custom_minimum_size = Vector2(size, size)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(body)
	return row


func _bar(value: float, top: float, w: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = top
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(w, 8)
	return bar


func _got_count() -> int:
	return ACHIEVEMENTS.filter(func(a): return Profile.achievements.has(a[0])).size()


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
	for c in _quest_box.get_children().slice(1) + _ach_box.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	for q in Profile.quests:
		var d := _quest_def(q["id"])
		if d.is_empty():
			continue
		var l := Label.new()
		l.text = tr("%s %s\n   %d / %d   · награда: %d опыта и жетонов") % ["✓" if q["done"] else "•", quest_text(q), int(q["progress"]), int(d[3]), int(d[4])]
		l.add_theme_font_size_override("font_size", 16)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.modulate = Color(0.6, 1, 0.6) if q["done"] else Color.WHITE
		_quest_box.add_child(_with_icon(QUEST_ICONS[d[5]], 40, l))
		_quest_box.add_child(_bar(float(q["progress"]), float(d[3]), 360))
	var rr := Button.new()
	rr.text = "Заменить невыполненные (раз в день)"
	rr.focus_mode = Control.FOCUS_NONE
	rr.disabled = Profile.reroll_day == today()
	rr.pressed.connect(func() -> void:
		var keep: Array = Profile.quests.filter(func(q): return q["done"])
		var ids: Array = Profile.quests.map(func(q): return q["id"])
		Profile.quests = keep + _roll(3 - keep.size(), ids, keep)
		Profile.reroll_day = today()
		Profile.save()
		_refresh())
	_quest_box.add_child(rr)
	var note := Label.new()
	note.text = "Новые задания — каждый день."
	note.modulate = Color(1, 1, 1, 0.55)
	_quest_box.add_child(note)
	_ach_head.text = tr("Достижений: %d из %d") % [_got_count(), ACHIEVEMENTS.size()]
	for a in ACHIEVEMENTS:
		var got: bool = Profile.achievements.has(a[0])
		var cur: int = mini(int(Profile.stats.get(a[3], 0)), int(a[4]))
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 0)
		var name_l := _cell(("★ " if got else "") + tr(a[1]) + ("" if got or int(a[4]) == 1 else "   %d / %d" % [cur, int(a[4])]), 17, Color(1, 0.9, 0.4) if got else Color(1, 1, 1, 0.85))
		info.add_child(name_l)
		var desc := _cell(tr(a[2]), 13, Color(1, 1, 1, 0.75 if got else 0.55))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc)
		if not got and int(a[4]) > 1 and cur > 0:
			info.add_child(_bar(cur, a[4], 200))
		var row := _with_icon(a[5], 44, info)
		row.get_child(0).modulate = Color(1, 0.85, 0.35) if got else Color(1, 1, 1, 0.35)
		_ach_box.add_child(row)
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
		tr("Построек: %d") % int(s.get("build", 0)) + "   ·   " + tr("Монет собрано: %d") % int(s.get("coin", 0)),
		tr("Голов: %d   ·   заездов выиграно: %d") % [int(s.get("goal", 0)), int(s.get("race_win", 0))],
		tr("Турниров: %d, из них выиграно: %d") % [int(s.get("tour", 0)), int(s.get("tour_win", 0))],
		tr("Сыграно по режимам:"),
	]
	var bm: Dictionary = s.get("by_mode", {})
	# режимы — по два в строке, чтобы колонка влезала в 720 px по высоте
	var ks: Array = MODE_NAMES.keys()
	for i in range(0, ks.size(), 2):
		var part: Array = []
		for k in ks.slice(i, i + 2):
			part.append("%s — %d" % [tr(MODE_NAMES[k]), int(bm.get(k, 0))])
		lines.append("  " + "   ·   ".join(part))
	_stats_label.text = "\n".join(lines)
