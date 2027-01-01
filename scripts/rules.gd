extends Node
## Свои правила матча: до какого момента играть, здоровье танков, какие карточки выключены.
## Хост меняет их в настройках режима; в матч они попадают одним RPC перед стартом.
## Предел матча и здоровье запоминаются для каждой группы режимов, список карточек общий.
## Здесь же продление матча («Продолжить») после того, как предел достигнут.

const TrekScript := preload("res://scripts/trek.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

## Пределы: [подпись плитки, варианты]. 0 — без конца.
const LIMITS := {
	"wins": ["Побед для матча", [1, 2, 3, 5, 7, 10, 0]],
	"fights": ["Боёв для победы в раунде", [1, 2, 3]],   # карточку берут после раунда, а не после каждого боя
	"time": ["Длина матча", [3, 5, 10, 15, 20, 0]],       # минуты
	"waves": ["Сколько волн", [5, 10, 15, 20, 30, 0]],
	"acts": ["Сколько актов", [1, 2, 3, 0]],
	"danger": ["Сложность похода", [1, 2, 3, 4, 5]],            # «Поход»; следующий уровень открывает победа (open_danger)
	"laps": ["Кругов в заезде", [1, 2, 3, 5, 8]],
	"tracks": ["Трасс в Гран-при", [3, 4, 5, 8]],
	"pts": ["Очков за раунд", [10, 20, 30, 50]],
	"turn": ["Время на ход, с", [10, 15, 20, 30, 45]],
	"start": ["Карточка в начале", [1, 0]],              # каждому по карточке перед первым боем, как в ROUNDS
	"picks": ["Карточек на выбор", [3, 5]],
	"zone": ["Зона в раунде", [45, 60, 90, 120, 0]],     # через сколько секунд боя сжимается поле; 0 — выключена
}
## Что можно менять в режиме: limits — пределы и их обычные значения,
## hp — здоровье, cards — какие разделы карточек там встречаются.
const COMMON := ["gun", "shell", "effect", "armor", "ability"]
const PICKS := 5
const GROUPS := {
	"duel": {"limits": {"wins": 3, "fights": 2, "start": 1, "picks": PICKS, "zone": 60}, "hp": true, "cards": COMMON + ["syn", "rare"]},
	"ffa": {"limits": {"time": 5, "wins": 2, "picks": PICKS}, "hp": true, "cards": COMMON + ["wagon", "class", "syn", "rare"]},
	"coop": {"limits": {"waves": 0, "picks": PICKS}, "hp": true, "cards": COMMON + ["wagon", "class", "syn", "rare"]},
	"trek": {"limits": {"acts": 3, "danger": 1, "picks": PICKS}, "hp": true, "cards": COMMON + ["class", "syn", "rare"]},
	"poly": {"limits": {"time": 5}, "hp": true, "cards": []},
	"siege": {"limits": {"wins": 2}, "hp": true, "cards": COMMON + ["syn"]},
	"race": {"limits": {"wins": 3, "laps": 2, "tracks": 4}, "hp": false, "cards": ["race"]},
	"football": {"limits": {"wins": 3, "picks": PICKS}, "hp": true, "cards": COMMON + ["syn", "rare"]},   # побед = голов
	"hill": {"limits": {"wins": 3, "pts": 20, "picks": PICKS}, "hp": true, "cards": COMMON + ["syn", "rare"]},
	"cannon": {"limits": {"wins": 3, "turn": 15}, "hp": true, "cards": ["cannon"]},
}
## Группа режима по его номеру в main.MENU_MODES.
const MODE_GROUPS := ["duel", "ffa", "coop", "duel", "duel", "poly", "siege", "race", "football", "hill", "cannon", "trek"]
const HP_CHOICES := [50, 75, 100, 150, 200, 300]
const MIN_CARDS := 3   # столько вариантов показывает экран выбора

const SECTIONS := [
	["gun", "Пушка и магазин"],
	["shell", "Полёт снаряда"],
	["effect", "Эффекты попадания"],
	["armor", "Броня и ход"],
	["ability", "Способности"],
	["wagon", "Вагончики"],
	["class", "Классы"],
	["syn", "Синергии"],
	["rare", "Редкие"],
	["race", "Гонки"],
	["cannon", "Канонада"],
]
## Раздел обычных карточек; остальные (способности, вагончики, …) узнаются по id.
const SECTION_CARDS := {
	"gun": ["twin", "rapid", "heavy", "mag", "loader", "stern", "glass", "overclock", "quickload", "rage", "scatter",
		"magnum", "minigun", "lucky", "execute", "lastshot", "charge"],
	"shell": ["rubber", "angry", "rail", "optics", "spring", "cannonball", "longbarrel", "bouncer", "deadeye", "frag",
		"jet", "scope", "phase", "homing"],
	"effect": ["vampire", "boom", "frost", "fire", "knock", "chain", "stun", "gravity", "poison", "toxic", "parasite", "sticky"],
	"armor": ["turbo", "armor", "shield", "drone", "tracks", "medkit", "barrier", "nova", "plate", "light", "nano",
		"anchor", "adrenaline", "glance", "firetrail"],
	"ability": ["tactician", "scavenger"],
}

var game: Node
var limits: Dictionary = {}    # пределы этого матча; ключа нет — как обычно в режиме, 0 — без конца
var match_id := 0              # один на весь матч вместе с продолжениями: итог засчитывается один раз
var locked := false            # хост: матч — часть турнира, продлевать и обрывать его нельзя
var forced_limits: Dictionary = {}   # хост: пределы от турнира; чего здесь нет — обычное для режима
var _step: Dictionary = {}     # хост: на сколько продлевать
var lobby_view: Dictionary = {}  # что показал хост: {mode, limits, hp, off}

var _guest_box: PanelContainer
var _guest_label: Label
var _guest_btn: Button
# окно карточек
var _win: Control
var _win_group := "duel"
var _win_readonly := false
var _win_off: Dictionary = {}
var _list: VBoxContainer
var _search: LineEdit
var _only_off: Button
var _info: Label
var _warn: Label
var _all_on: Button
var _section_ui: Dictionary = {}   # раздел -> {box, count, toggle, chips}


# ---------- Данные ----------

static func section_of(id: String) -> String:
	for pre in [["ab_", "ability"], ["wg_", "wagon"], ["cls_", "class"], ["syn_", "syn"], ["rc_", "race"], ["cn_", "cannon"], ["rr_", "rare"]]:
		if id.begins_with(pre[0]):
			return pre[1]
	if Cards.is_rare(id):
		return "rare"
	for s in SECTION_CARDS:
		if SECTION_CARDS[s].has(id):
			return s
	return "gun"  # новая карточка без раздела всё равно должна быть в списке


static func cards_in(section: String) -> Array:
	var out: Array = []
	for c in Cards.CARDS + Cards.CLASSES + Cards.SYNERGIES:
		if section_of(c["id"]) == section:
			out.append(c["id"])
	return out


static func group_of(mode_idx: int) -> String:
	return MODE_GROUPS[mode_idx] if mode_idx >= 0 and mode_idx < MODE_GROUPS.size() else ""


static func limit_for(group: String, key: String) -> int:
	var def: int = GROUPS[group]["limits"][key]
	var v := int(Profile.rules[key].get(group, def))
	if key == "danger":
		v = mini(v, open_danger())
	return v if LIMITS[key][1].has(v) else def


## До какой сложности «Поход» открыт этому игроку: на один уровень выше пройденного.
static func open_danger() -> int:
	return clampi(1 + int(Profile.stats.get("best_danger", 0)), 1, LIMITS["danger"][1].size())


static func limits_for(group: String) -> Dictionary:
	var out := {}
	for key in GROUPS.get(group, {}).get("limits", {}):
		out[key] = limit_for(group, key)
	return out


## Какие пределы показывать: у «Арены» одним матчем — время, у раундов — победы.
func shown_limits(group: String, rounds: bool) -> Array:
	if group == "ffa":
		return ["wins", "picks"] if rounds else ["time", "picks"]
	if group == "race" and game != null:
		return [["tracks", "laps"], ["wins", "laps"], []][clampi(game.race_kind, 0, 2)]   # на время — всегда 3 круга
	return GROUPS.get(group, {}).get("limits", {}).keys()


static func limit_text(key: String, v: int) -> String:
	if key == "zone":
		return "выключена" if v == 0 else TranslationServer.translate("через %d с") % v
	if key == "start":
		return "да" if v == 1 else "нет"
	if key == "danger":
		return TrekScript.DANGERS[clampi(v, 1, TrekScript.DANGERS.size()) - 1][0]
	if v == 0:
		return "без конца"
	return TranslationServer.translate("%d мин") % v if key == "time" else str(v)


static func limit_caption(group: String, key: String) -> String:
	return "Голов для победы" if group == "football" and key == "wins" else LIMITS[key][0]


static func hp_for(group: String) -> int:
	var v := int(Profile.rules["hp"].get(group, 100))
	return v if GROUPS.get(group, {}).get("hp", false) and HP_CHOICES.has(v) else 100


## Сколько выключенных карточек относится к этому режиму.
static func off_in(group: String, off: Array) -> Array:
	var secs: Array = GROUPS.get(group, {}).get("cards", [])
	return off.filter(func(id): return secs.has(section_of(str(id))))


## Правила из файла или из сети: только известные ключи и карточки.
static func clean(raw: Variant) -> Dictionary:
	var out := {"hp": {}, "off": []}
	for key in LIMITS:
		out[key] = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in LIMITS.keys() + ["hp"]:
		if typeof(raw.get(k)) == TYPE_DICTIONARY:
			for g in raw[k]:
				if GROUPS.has(g) and typeof(raw[k][g]) in [TYPE_INT, TYPE_FLOAT]:
					out[k][g] = int(raw[k][g])
	out["off"] = clean_off(raw.get("off"))
	return out


static func clean_off(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for id in raw:
			if not out.has(str(id)) and not Cards.get_card(str(id)).is_empty():
				out.append(str(id))
	return out


# ---------- Матч ----------

## Хост, перед стартом любого матча. allowed = false — обычные правила (обучение, быстрый онлайн).
func host_apply(group: String, allowed: bool = true) -> void:
	if not multiplayer.is_server():
		return
	_step = limits_for(group) if allowed and forced_limits.is_empty() else GROUPS[group]["limits"].duplicate()
	_step.merge(forced_limits, true)
	game.rejoin.waiting.clear()
	var id := randi_range(1, 0x7fffffff)
	if allowed:
		rpc_match_rules.rpc(_step.duplicate(), hp_for(group), Profile.rules["off"], id)
	else:
		rpc_match_rules.rpc(_step.duplicate(), 100, [], id)


@rpc("authority", "call_local", "reliable")
func rpc_match_rules(p_limits: Dictionary, hp: int, off: Array, p_id: int = 0) -> void:
	limits = p_limits
	match_id = p_id
	Cards.hp_k = clampi(hp, 10, 1000) / 100.0
	Cards.off = {}
	for id in off:
		Cards.off[str(id)] = true
	if game.autotest:
		print("[rules] %s hp=%d off=%d" % [limits, hp, off.size()])


## Предел этого матча (0 — без конца).
func lim(key: String, def: int) -> int:
	return int(limits.get(key, def))


## Хост: предел достигнут, но играем дальше — сдвигаем его ещё на столько же от reached.
func host_extend(key: String, reached: int) -> void:
	var step := int(_step.get(key, 0))
	if step == 0:
		return
	var next := limits.duplicate()
	next[key] = step if key == "time" else reached + step
	rpc_match_rules.rpc(next, roundi(Cards.hp_k * 100.0), Cards.off.keys(), match_id)


## Каким станет предел после продления.
func next_limit(key: String, reached: int) -> int:
	return int(_step.get(key, 0)) + (0 if key == "time" else reached)


func reset() -> void:
	limits = {}
	match_id = 0
	locked = false
	forced_limits = {}
	Cards.hp_k = 1.0
	Cards.off = {}
	lobby_view = {}
	close()
	_refresh_guest()


# ---------- Лобби: показать правила гостям ----------

func broadcast() -> void:
	if not is_inside_tree() or game.quick or game.phase != game.Phase.WAITING or not multiplayer.is_server():
		return
	if multiplayer.get_peers().is_empty():
		return
	var g := group_of(game.lobby_mode)
	var shown := {}
	for key in shown_limits(g, game.arena_format > 0):
		shown[key] = limit_for(g, key)
	rpc_lobby_rules.rpc(game.lobby_mode, shown, hp_for(g), Profile.rules["off"])


@rpc("authority", "reliable")
func rpc_lobby_rules(mode_idx: int, p_limits: Dictionary, hp: int, off: Array) -> void:
	lobby_view = {"mode": clampi(mode_idx, 0, game.MENU_MODES.size() - 1), "limits": p_limits, "hp": hp, "off": clean_off(off)}
	_refresh_guest()
	if _win != null and _win.visible and _win_readonly:
		_show_cards(group_of(lobby_view["mode"]), lobby_view["off"], true)


func build_guest_box(parent: Control) -> void:
	_guest_box = PanelContainer.new()
	_guest_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_guest_box.custom_minimum_size = Vector2(760, 0)
	parent.add_child(_guest_box)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_guest_box.add_child(box)
	_guest_label = Label.new()
	_guest_label.add_theme_font_size_override("font_size", 18)
	_guest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guest_label.custom_minimum_size = Vector2(700, 0)
	box.add_child(_guest_label)
	_guest_btn = Button.new()
	_guest_btn.text = "Посмотреть карточки"
	_guest_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_guest_btn.focus_mode = Control.FOCUS_NONE
	_guest_btn.pressed.connect(func() -> void: _show_cards(group_of(lobby_view["mode"]), lobby_view["off"], true))
	box.add_child(_guest_btn)
	_guest_box.visible = false


func _refresh_guest() -> void:
	if _guest_box == null:
		return
	_guest_box.visible = not lobby_view.is_empty()
	if lobby_view.is_empty():
		return
	var g := group_of(lobby_view["mode"])
	var info: Dictionary = GROUPS.get(g, {})
	var lines: Array = [tr("Режим: %s") % tr(game.MENU_MODES[lobby_view["mode"]][0])]
	var parts: Array = []
	for key in lobby_view["limits"]:
		if LIMITS.has(key):
			parts.append("%s: %s" % [tr(limit_caption(g, key)).to_lower(), tr(limit_text(key, int(lobby_view["limits"][key])))])
	if info.get("hp", false):
		parts.append(tr("здоровье танков: %d") % lobby_view["hp"])
	var off := off_in(g, lobby_view["off"])
	if not info.get("cards", []).is_empty():
		parts.append(tr("карточки: все") if off.is_empty() else tr("выключено карточек: %d") % off.size())
	lines.append("   ·   ".join(parts))
	if not off.is_empty():
		var nm: Array = off.slice(0, 10).map(func(id): return tr(str(Cards.get_card(id)["name"])))
		lines.append(tr("Не выпадут: %s") % ", ".join(nm) + (tr(" и ещё %d") % (off.size() - 10) if off.size() > 10 else ""))
	_guest_label.text = "\n".join(lines)
	_guest_btn.visible = not off.is_empty()


# ---------- Плитки в настройках режима ----------

## Второй ряд плиток под настройками режима. Возвращает кнопки для refresh_tiles.
## Если parent — FlowContainer, плитки встают прямо в него (общая сетка с настройками режима).
func build_tiles(parent: Control, on_change: Callable, current_mode: Callable, tile_w := 210.0) -> Dictionary:
	var row: Control = parent
	if not parent is FlowContainer:
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 14)
		parent.add_child(hb)
		row = hb
	var set := {"row": row if row != parent else null, "tiles": {}, "btns": {}, "caps": {}}
	var list: Array = LIMITS.keys().map(func(k): return [k, LIMITS[k][0]])
	for t in list + [["hp", "Здоровье танков"], ["cards", "Карточки"]]:
		var key: String = t[0]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		var cap := Label.new()
		cap.text = t[1]
		cap.add_theme_font_size_override("font_size", 14)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.modulate = Color(1, 1, 1, 0.6)
		box.add_child(cap)
		var b := Button.new()
		b.custom_minimum_size = Vector2(tile_w, 42)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 17)
		b.draw.connect(preload("res://scripts/ui_fit.gd").fit_font.bind(b))
		b.pressed.connect(func() -> void:
			var g := group_of(current_mode.call())
			if key == "cards":
				_show_cards(g, Profile.rules["off"], false)
				return
			var choices: Array = HP_CHOICES if key == "hp" else LIMITS[key][1]
			if key == "danger":
				choices = choices.slice(0, open_danger())
			var cur: int = hp_for(g) if key == "hp" else limit_for(g, key)
			Profile.rules[key][g] = choices[(choices.find(cur) + 1) % choices.size()]
			Profile.save()
			on_change.call())
		box.add_child(b)
		row.add_child(box)
		set["tiles"][key] = box
		set["caps"][key] = cap
		set["btns"][key] = b
	set["btns"]["hp"].tooltip_text = "Обычно 100. Действует на танки игроков и ботов-соперников,\nно не на врагов и боссов «Обороны» и не на турели.\nЕсли мутатор недели меняет здоровье, он умножает это число."
	return set


func refresh_tiles(set: Dictionary, mode_idx: int) -> void:
	var g := group_of(mode_idx)
	var info: Dictionary = GROUPS.get(g, {})
	var has_cards: bool = not info.get("cards", []).is_empty()
	if set["row"] != null:
		set["row"].visible = not info.is_empty()
	elif info.is_empty():
		for k in set["tiles"]:
			set["tiles"][k].visible = false
		return
	var shown := shown_limits(g, game.arena_format > 0)
	for key in LIMITS:
		set["tiles"][key].visible = shown.has(key)
		if shown.has(key):
			var v := limit_for(g, key)
			set["caps"][key].text = limit_caption(g, key)
			var txt := limit_text(key, v)
			if key == "danger":
				set["btns"][key].tooltip_text = danger_hint()
			_set_tile(set["btns"][key], txt, v != int(info["limits"][key]))
	set["tiles"]["hp"].visible = info.get("hp", false)
	set["tiles"]["cards"].visible = has_cards and not (g == "race" and game.race_kind == 2)   # на время карточек нет
	var n := off_in(g, Profile.rules["off"]).size()
	_set_tile(set["btns"]["hp"], str(hp_for(g)), hp_for(g) != 100)
	_set_tile(set["btns"]["cards"], tr("все") if n == 0 else tr("выключено: %d") % n, n > 0)


## Что значит каждый уровень «Похода» и какие ещё закрыты.
func danger_hint() -> String:
	var out: Array = [tr("Каждый уровень добавляет правило к прежним. Следующий открывается, когда пройдёте три акта.")]
	for i in range(1, TrekScript.DANGERS.size()):
		var d: Array = TrekScript.DANGERS[i]
		out.append("%d. %s: %s%s" % [i + 1, tr(d[0]), tr(d[1]), "" if i < open_danger() else tr(" (закрыто)")])
	return "\n".join(out)


## Изменённое правило подсвечено жёлтым.
func _set_tile(b: Button, text: String, changed: bool) -> void:
	b.text = text
	if changed:
		b.add_theme_color_override("font_color", UiTheme.ACCENT)
	else:
		b.remove_theme_color_override("font_color")


# ---------- Окно карточек ----------

func close() -> void:
	if _win != null:
		_win.visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	if _win != null and _win.visible and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _show_cards(group: String, off: Array, readonly: bool) -> void:
	if _win == null:
		_build_window()
	var fresh := not _win.visible
	_win_group = group
	_win_readonly = readonly
	_win_off = {}
	for id in off:
		_win_off[id] = true
	if fresh:
		_search.text = ""
		_only_off.set_pressed_no_signal(readonly)
	_all_on.visible = not readonly
	_info.text = "Хост выключил перечёркнутые карточки." if readonly else "Нажмите на карточку, чтобы выключить её. Список общий для всех режимов и запоминается."
	_win.move_to_front()
	_win.visible = true
	_refresh_window()


func _build_window() -> void:
	_win = game._overlay(1.0)
	_win.visible = false
	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_bottom = 1.0
	box.offset_left = -610
	box.offset_right = 610
	box.offset_top = 14
	box.offset_bottom = -14
	box.add_theme_constant_override("separation", 8)
	_win.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	box.add_child(head)
	var title := UiTheme.section("Какие карточки выпадают", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_only_off = Button.new()
	_only_off.toggle_mode = true
	_only_off.text = "Только выключенные"
	_only_off.focus_mode = Control.FOCUS_NONE
	_only_off.toggled.connect(func(_on: bool) -> void: _refresh_window())
	head.add_child(_only_off)
	_search = LineEdit.new()
	_search.placeholder_text = "Найти карточку"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(220, 0)
	_search.text_changed.connect(func(_t: String) -> void: _refresh_window())
	head.add_child(_search)
	_all_on = Button.new()
	_all_on.text = "Включить все"
	_all_on.focus_mode = Control.FOCUS_NONE
	_all_on.pressed.connect(func() -> void:
		for s in GROUPS[_win_group]["cards"]:
			_set_section(s, true))
	head.add_child(_all_on)
	var done := Button.new()
	done.text = "Готово"
	done.custom_minimum_size = Vector2(120, 0)
	done.focus_mode = Control.FOCUS_NONE
	game._style_bar(done, Color("3fae5a"))
	done.pressed.connect(close)
	head.add_child(done)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 14)
	scroll.add_child(_list)
	for s in SECTIONS:
		_build_section(s[0], s[1])

	_warn = Label.new()
	_warn.add_theme_color_override("font_color", Color(1, 0.7, 0.4))
	box.add_child(_warn)
	_info = Label.new()
	_info.clip_text = true
	_info.custom_minimum_size = Vector2(0, 24)
	box.add_child(_info)


func _build_section(key: String, title: String) -> void:
	var sec := VBoxContainer.new()
	sec.add_theme_constant_override("separation", 6)
	_list.add_child(sec)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	sec.add_child(row)
	row.add_child(UiTheme.section(title, 18))
	var count := Label.new()
	count.add_theme_font_size_override("font_size", 15)
	count.modulate = Color(1, 1, 1, 0.6)
	row.add_child(count)
	var toggle := Button.new()
	toggle.focus_mode = Control.FOCUS_NONE
	UiTheme.compact(toggle, 14)
	toggle.pressed.connect(func() -> void:
		_set_section(key, cards_in(key).any(func(id): return _win_off.has(id))))
	row.add_child(toggle)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	sec.add_child(grid)
	var chips := {}
	for id in cards_in(key):
		var chip := _make_chip(id)
		grid.add_child(chip)
		chips[id] = chip
	_section_ui[key] = {"box": sec, "count": count, "toggle": toggle, "chips": chips}


func _make_chip(id: String) -> Button:
	var card: Dictionary = Cards.get_card(id)
	var b := Button.new()
	b.text = card["name"]
	b.custom_minimum_size = Vector2(234, 46)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	b.icon = Art.icon(id)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 32)
	b.mouse_entered.connect(func() -> void: _info.text = _describe(id))
	b.pressed.connect(func() -> void:
		if not _win_readonly:
			_set_cards([id], _win_off.has(id)))
	# выключенная карточка перечёркнута: состояние видно не только по цвету
	b.draw.connect(func() -> void:
		if _win_off.has(id):
			var y := b.size.y / 2.0
			b.draw_line(Vector2(12, y + 14), Vector2(42, y - 14), Color(1, 0.35, 0.3), 4.0, true))
	return b


func _describe(id: String) -> String:
	var card: Dictionary = Cards.get_card(id)
	var t := "%s — %s" % [tr(card["name"]), tr(card["desc"]).replace("\n", " ")]
	if card.has("needs"):
		var needs: Array = card["needs"].map(func(n): return tr(str(Cards.get_card(n)["name"])))
		t += tr("   (нужны «%s» и «%s»)") % needs
	return t


## Синергия не выпадет, если выключена хотя бы одна из её карточек.
func _syn_blocked(id: String) -> bool:
	return Cards.get_card(id).get("needs", []).any(func(n): return _win_off.has(n))


func _set_section(key: String, on: bool) -> void:
	_set_cards(cards_in(key), on)


func _set_cards(ids: Array, on: bool) -> void:
	for id in ids:
		if on:
			_win_off.erase(id)
		else:
			_win_off[id] = true
	Profile.rules["off"] = _win_off.keys()
	Profile.save()
	_refresh_window()
	game._refresh_settings()


func _refresh_window() -> void:
	var secs: Array = GROUPS[_win_group]["cards"]
	var q := _search.text.strip_edges().to_lower()
	var pickable := 0
	for key in _section_ui:
		var u: Dictionary = _section_ui[key]
		if not secs.has(key):
			u["box"].visible = false
			continue
		var on := 0
		var shown := 0
		for id in u["chips"]:
			var b: Button = u["chips"][id]
			var card: Dictionary = Cards.get_card(id)
			var off: bool = _win_off.has(id)
			if not off:
				on += 1
			b.modulate = Color(1, 1, 1, 0.45) if off or _syn_blocked(id) else Color.WHITE
			b.visible = (off or not _only_off.button_pressed) and (q == "" or (tr(card["name"]) + " " + tr(card["desc"]).replace("\n", " ")).to_lower().contains(q))
			b.queue_redraw()
			if b.visible:
				shown += 1
		if key not in ["class", "syn", "rare"]:
			pickable += on
		u["box"].visible = shown > 0
		u["count"].text = tr("включено %d из %d") % [on, u["chips"].size()]
		u["toggle"].text = "Выключить раздел" if on == u["chips"].size() else "Включить раздел"
		u["toggle"].visible = not _win_readonly
	_warn.visible = pickable < MIN_CARDS
	_warn.text = tr("Для выбора нужно хотя бы %d карточки. Недостающие игра возьмёт из выключенных.") % MIN_CARDS
