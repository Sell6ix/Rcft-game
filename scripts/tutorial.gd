extends Node
## Обучение: короткая тренировка против мишени (2 раунда), шаги с подсказками
## и кнопка «Пропустить обучение» в любой момент.

var game: Node
var on := false
var step := 0
var _moved := 0.0
var _last_pos := Vector2.ZERO
var _shots := 0
var _last_ammo := -1
var _wait := 0.0
var _step_t := 0.0
var panel: PanelContainer
var title_lbl: Label
var text_lbl: Label
var skip_btn: Button

# [заголовок, текст]; шаги проверяются в _process
const STEPS := [
	["Езда", "W / S — вперёд и назад, A / D — поворот.\nПроедьте немного по арене."],
	["Огонь", "Цельтесь мышью и стреляйте ЛКМ (или пробелом).\nСделайте 3 выстрела."],
	["Перезарядка", "Патроны видны у танка. Нажмите R — перезарядка раньше времени."],
	["Способность", "ПКМ или E — способность танка. Сейчас это «Щит»: пару секунд снаряды не проходят."],
	["Бой", "Теперь уничтожьте мишень. Снаряды отскакивают от стен — можно бить рикошетом."],
	["Карточки", "Между раундами берут карточку-улучшение (в игре её берёт проигравший раунд).\nВыберите одну мышью — например, новую способность."],
	["Новая способность", "Попробуйте способность с карточки: ПКМ или E."],
	["Финал", "Уничтожьте мишень ещё раз — и обучение пройдено."],
]


func _ready() -> void:
	set_process(false)


func build_ui(parent: Node) -> void:
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.9)
	sb.border_color = Color(0.45, 0.9, 1.0, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(290, 70)
	panel.custom_minimum_size = Vector2(700, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	title_lbl = Label.new()
	title_lbl.add_theme_font_size_override("font_size", 22)
	title_lbl.modulate = Color(0.55, 0.95, 1.0)
	box.add_child(title_lbl)
	text_lbl = Label.new()
	text_lbl.add_theme_font_size_override("font_size", 17)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_lbl.custom_minimum_size = Vector2(676, 0)
	box.add_child(text_lbl)
	panel.visible = false
	parent.add_child(panel)
	skip_btn = Button.new()
	skip_btn.text = "Пропустить обучение"
	skip_btn.add_theme_font_size_override("font_size", 16)
	skip_btn.position = Vector2(1040, 70)
	skip_btn.custom_minimum_size = Vector2(220, 40)
	skip_btn.pressed.connect(skip)
	skip_btn.visible = false
	parent.add_child(skip_btn)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = 0
	panel.offset_right = 0
	panel.offset_top = 70
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	skip_btn.anchor_left = 1.0
	skip_btn.anchor_right = 1.0
	skip_btn.offset_left = -240
	skip_btn.offset_right = -20
	skip_btn.offset_top = 70
	skip_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN


func start() -> void:
	on = true
	step = 0
	_moved = 0.0
	_shots = 0
	_last_ammo = -1
	_last_pos = Vector2.ZERO
	_wait = 0.0
	set_process(true)
	_show_step()


func stop() -> void:
	on = false
	set_process(false)
	if panel:
		panel.visible = false
		skip_btn.visible = false


func skip() -> void:
	_mark_done()
	stop()
	game.call_deferred("_show_menu", "Обучение пропущено. Его можно пройти в меню: «Обучение».")


func _mark_done() -> void:
	if not Profile.tutorial_done:
		Profile.tutorial_done = true
		Profile.save()


func _show_step() -> void:
	if panel == null:
		return
	var s: Array = STEPS[mini(step, STEPS.size() - 1)]
	title_lbl.text = tr("Обучение · шаг %d из %d · %s") % [step + 1, STEPS.size(), s[0]]
	text_lbl.text = game.ControlsScript.kt(s[1])
	panel.visible = true
	skip_btn.visible = true
	panel.move_to_front()
	skip_btn.move_to_front()
	if game.autotest:
		print(tr("[tutorial] шаг %d: %s") % [step + 1, s[0]])


## Сменили клавиатуру на геймпад или обратно — переписать текущий шаг.
func refresh_text() -> void:
	if on and step < STEPS.size():
		text_lbl.text = game.ControlsScript.kt(STEPS[step][1])


func _next() -> void:
	step += 1
	_step_t = 0.0
	_wait = 0.4
	Sfx.play("card_pick")
	_show_step()


## Мишень: стоит, не стреляет; в финале медленно катается.
func ai(t: Node2D, _delta: float) -> Array:
	if step >= 7:
		var w := 0.6 if int(Time.get_ticks_msec() / 2500) % 2 == 0 else -0.6
		return [0.35, w, false, false, false]
	return [0.0, 0.0, false, false, false]


## Мишень нельзя уничтожить раньше шага «Бой».
func can_hurt(victim: int) -> bool:
	return victim > 0 or step == 4 or step >= 7


func wins_needed() -> int:
	return 2


## Выигранный раунд обучения: карточку получает игрок, варианты — способности.
func pick_options() -> Array:
	return ["ab_volley", "ab_dash", "ab_shield"]


func on_pick_done() -> void:
	if step == 5:
		_next()


func on_round_won() -> void:
	if game.autotest:
		print(tr("[tutorial] раунд выигран, шаг %d, победы %s") % [step + 1, game.wins])
	if step == 4:
		_next()


func on_match_over() -> void:
	_mark_done()
	step = STEPS.size()
	title_lbl.text = "Обучение пройдено!"
	text_lbl.text = "Это всё, что нужно для боя. Первые боты будут лёгкими, а если побеждаете —\nстанут сильнее. Позвать друзей можно из меню: «Играть онлайн»."
	skip_btn.visible = false
	set_process(false)


func _process(delta: float) -> void:
	if not on:
		return
	if _wait > 0.0:
		_wait -= delta
		return
	var me: Node2D = game.tanks.get(multiplayer.get_unique_id())
	if me == null or me.dead:
		return
	panel.visible = not game.card_screen_open()
	skip_btn.visible = panel.visible
	_step_t += delta
	if game.autotest and _step_t > 3.0 and step in [0, 1, 2, 3, 6]:
		_next()  # автотест: бот-пилот не жмёт нужные клавиши
		return
	match step:
		0:
			if _last_pos != Vector2.ZERO:
				_moved += me.position.distance_to(_last_pos)
			_last_pos = me.position
			if _moved > 260.0:
				_next()
		1:
			if _last_ammo >= 0 and me.ammo < _last_ammo:
				_shots += _last_ammo - me.ammo
			_last_ammo = me.ammo
			if _shots >= 3 or (game.autotest and _shots >= 1):
				_next()
		2:
			if Input.is_action_just_pressed("reload") or me.reload_left > 0.0:
				_next()
		3, 6:
			if Input.is_action_just_pressed("ability") or me.ability_cd > 0.0:
				_next()
