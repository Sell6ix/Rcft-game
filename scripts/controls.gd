extends RefCounted
## Управление: клавиши по умолчанию, геймпад и переназначение основной клавиши (Profile.binds).

## действие -> [название, основная клавиша, доп. клавиши]
const ACTIONS := {
	"move_fwd": ["Вперёд", KEY_W, [KEY_UP]],
	"move_back": ["Назад", KEY_S, [KEY_DOWN]],
	"turn_left": ["Поворот влево", KEY_A, [KEY_LEFT]],
	"turn_right": ["Поворот вправо", KEY_D, [KEY_RIGHT]],
	"fire": ["Огонь (и ЛКМ)", KEY_SPACE, []],
	"ability": ["Способность (и ПКМ)", KEY_E, []],
	"reload": ["Перезарядка", KEY_R, []],
	"boost": ["Ускорение", KEY_SHIFT, []],
	"cards": ["Таблица (держать) / карточки", KEY_TAB, []],
	"ping": ["Метка (и колёсико)", KEY_G, []],
	"emote": ["Фразы (держать)", KEY_T, []],
}
const PAD_HINT := "Геймпад: стики — езда и прицел, RT — огонь, LT — способность, A — ускорение, X — перезарядка, Y — карточки, держать Y — таблица матча, Start — пауза, R3 — метка, B — фразы и смайлики, Back — таблица сети. В меню: крестовина или левый стик — выбор, A — нажать, B — назад, LB/RB — вкладки, правый стик — прокрутка, X — фразы."

const SPARE_KEYS := [KEY_Y, KEY_H, KEY_V, KEY_B, KEY_N, KEY_J]

static var _primary: Dictionary = {}   # действие -> клавиша, что сейчас стоит основной


static func setup() -> void:
	touch = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var keys: Array = [ACTIONS[action][1]] + ACTIONS[action][2]
		for k in keys:
			_add_key(action, k)
		_primary[action] = ACTIONS[action][1]
	for i in 4:
		var a := "card_%d" % (i + 1)
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		_add_key(a, KEY_1 + i)
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause")
	_add_key("pause", KEY_ESCAPE)
	# мышь
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", mb)
	var rb := InputEventMouseButton.new()
	rb.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("ability", rb)
	var mmb := InputEventMouseButton.new()
	mmb.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event("ping", mmb)
	# геймпад
	_add_axis("move_fwd", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_add_axis("turn_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis("turn_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis("fire", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_button("fire", JOY_BUTTON_RIGHT_SHOULDER)
	_add_axis("ability", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_button("ability", JOY_BUTTON_LEFT_SHOULDER)
	_add_button("boost", JOY_BUTTON_A)
	_add_button("boost", JOY_BUTTON_LEFT_STICK)
	_add_button("reload", JOY_BUTTON_X)
	_add_button("cards", JOY_BUTTON_Y)
	_add_button("pause", JOY_BUTTON_START)
	_add_button("ping", JOY_BUTTON_RIGHT_STICK)
	apply_binds()


static func _add_key(action: String, k: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	InputMap.action_add_event(action, ev)


static func _add_axis(action: String, axis: int, dir: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = dir
	InputMap.action_add_event(action, ev)
	InputMap.action_set_deadzone(action, 0.3)


static func _add_button(action: String, b: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	InputMap.action_add_event(action, ev)


## Ставит основные клавиши из профиля (доп. клавиши, мышь и геймпад не трогаем).
static func apply_binds() -> void:
	for action in ACTIONS:
		var want: int = int(Profile.binds.get(action, ACTIONS[action][1]))
		# действие появилось в новой версии, а его клавишу игрок уже занял другим — берём свободную
		if not Profile.binds.has(action) and want in Profile.binds.values():
			for k in SPARE_KEYS:
				if not k in Profile.binds.values():
					want = k
					break
		set_primary(action, want)


static func set_primary(action: String, key: int) -> void:
	var cur: int = int(_primary.get(action, ACTIONS[action][1]))
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ev.physical_keycode == cur:
			InputMap.action_erase_event(action, ev)
	_add_key(action, key)
	_primary[action] = key


static func primary(action: String) -> int:
	return int(_primary.get(action, ACTIONS[action][1]))


static func key_name(k: int) -> String:
	return OS.get_keycode_string(k) if k != 0 else "—"


## Переназначить: если клавиша уже занята другим действием — меняем их местами.
static func rebind(action: String, key: int) -> void:
	for other in ACTIONS:
		if other != action and primary(other) == key:
			var old := primary(action)
			set_primary(other, old)
			Profile.binds[other] = old
	set_primary(action, key)
	Profile.binds[action] = key
	Profile.save()


static func reset() -> void:
	Profile.binds = {}
	apply_binds()
	Profile.save()


## Правый стик геймпада: направление прицела (или Vector2.ZERO, если стик отпущен).
static func pad_aim() -> Vector2:
	return pad_stick if pad_stick.length() > 0.35 and not pad_wheel else Vector2.ZERO


static var pad := false                  # играют с геймпада (последним трогали его); ведёт pad_nav.gd
static var pad_stick := Vector2.ZERO     # правый стик
static var pad_wheel := false            # стиком выбирают фразу — прицел стоит

## Подсказки написаны про клавиатуру и мышь; для геймпада меняем названия кнопок (по порядку).
const PAD_WORDS := {
	"ru": [
		["Shift в повороте", "A в повороте"],
		["WASD — езда · мышь — прицел · ЛКМ/пробел — огонь · ПКМ/E — способность · R — перезарядка · Shift — ускорение (арена) · Tab — таблица",
			"Левый стик — езда · правый — прицел · RT — огонь · LT — способность · X — перезарядка · A — ускорение (арена) · Y — таблица · Start — пауза"],
		["WASD — езда, мышь — прицел, ЛКМ — огонь", "Левый стик — езда, правый — прицел, RT — огонь"],
		["W / S — вперёд и назад, A / D — поворот.", "Левый стик: вверх и вниз — езда, в стороны — поворот."],
		["Цельтесь мышью и стреляйте ЛКМ (или пробелом)", "Цельтесь правым стиком и стреляйте RT"],
		["Выберите одну мышью", "Выберите одну крестовиной и нажмите A"],
		["Нажмите R —", "Нажмите X —"],
		["ставьте ЛКМ на своей базе (ПКМ или R — повернуть стену)", "ставьте на своей базе (левый стик — место, A — поставить, X — повернуть стену)"],
		["ЛКМ — поставить на своей базе (в кругу), ПКМ или R — повернуть стену, ещё раз на кнопку — отмена",
			"левый стик — место, A — поставить, X — повернуть стену, B — отмена"],
		["Колёсико мыши (G) — метка: нажать — «Сюда/Враг», держать — меню.", "R3 — метка «Сюда» или «Враг»."],
		["Колёсико мыши (G)", "R3"], ["Колёсико (G)", "R3"],
		["Клавиши 1–8 или панель слева — прокачка", "Крестовина (вверх/вниз — выбор, вправо — вложить очко) — прокачка"],
		["(клавиши 1–8)", "(крестовина)"],
		["ПКМ / E", "LT"], ["ПКМ или E", "LT"], ["(ПКМ)", "(LT)"], ["[ПКМ]", "[LT]"],
		["ЛКМ / E", "RT"], ["ЛКМ или E", "RT"], ["ЛКМ / Пробел", "RT"],
		["быстрый клик", "быстрое нажатие"], ["нажмите Tab", "нажмите Y"], ["Tab", "Y"], ["Shift —", "A —"],
		["Esc → «", "Start → «"], ["F3 — скрыть", "Back — скрыть"],
		["Продолжить (Esc)", "Продолжить (Start)"],
		["«Канонада»: зажмите ЛКМ и тяните от танка — направление и сила. Пробел — огонь.\nКолёсико — выбор снаряда, A / D — проехать.",
			"«Канонада»: правый стик — направление, левый вверх и вниз — сила, RT — огонь.\nLB / RB — выбор снаряда, левый стик вбок — проехать."],
		["поставьте ЛКМ на своей базе", "поставьте на своей базе (левый стик — место, A — поставить)"],
		["ЛКМ — огонь", "RT — огонь"],
		["Пробел", "RT"],
		["Нажмите на звёздочку на карточке режима", "Нажмите Y на карточке режима"],
		["Тяните мышью от танка: направление и сила.", "Правый стик — направление, левый — сила."],
	],
	"en": [
		["Shift in a turn", "A in a turn"],
		["WASD — drive · mouse — aim · LMB/space — fire · RMB/E — ability · R — reload · Shift — boost (arena) · Tab — scoreboard",
			"Left stick — drive · right stick — aim · RT — fire · LT — ability · X — reload · A — boost (arena) · Y — scoreboard · Start — pause"],
		["WASD — drive, mouse — aim, LMB — fire", "Left stick — drive, right stick — aim, RT — fire"],
		["W / S — forward and back, A / D — turn.", "Left stick: up and down — drive, sideways — turn."],
		["Aim with the mouse and fire with LMB (or space)", "Aim with the right stick and fire with RT"],
		["Pick one with the mouse", "Pick one with the D-pad and press A"],
		["Press R to", "Press X to"],
		["place it with LMB on your base (RMB or R — rotate wall)", "place it on your base (left stick — move, A — place, X — rotate wall)"],
		["LMB — place on your base (in the circle), RMB or R — rotate wall, click the button again — cancel",
			"left stick — move, A — place, X — rotate wall, B — cancel"],
		["Mouse wheel (G) — ping: tap — «Here/Enemy», hold — menu.", "R3 — ping «Here» or «Enemy»."],
		["Mouse wheel (G)", "R3"], ["Wheel (G)", "R3"],
		["Keys 1–8 or the left panel — upgrade", "D-pad (up/down — select, right — spend a point) — upgrade"],
		["(keys 1–8)", "(D-pad)"],
		["RMB / E", "LT"], ["RMB or E", "LT"], ["(RMB)", "(LT)"], ["[RMB]", "[LT]"],
		["LMB / E", "RT"], ["LMB or E", "RT"], ["LMB / Space", "RT"],
		["quick click", "quick press"], ["Tab", "Y"], ["Shift —", "A —"],
		["Esc → «", "Start → «"], ["F3 — hide", "Back — hide"],
		["Resume (Esc)", "Resume (Start)"],
		["Cannonade: hold LMB and drag away from the tank — direction and power. Space — fire.\nMouse wheel — choose a shell, A / D — move.",
			"Cannonade: right stick — direction, left stick up and down — power, RT — fire.\nLB / RB — choose a shell, left stick sideways — move."],
		["place it on your base with LMB", "place it on your base (left stick — move, A — place)"],
		["LMB to fire", "RT to fire"],
		["Space", "RT"],
		["Click the star on a mode card", "Press Y on a mode card"],
		["Drag the mouse from your tank to set direction and power.", "Right stick — direction, left stick — power."],
	],
}


static var touch := false                # играют пальцами: телефон или флаг --touch

## То же самое для телефона: вместо клавиш — кнопки на экране (touch.gd).
const TOUCH_WORDS := {
	"ru": [
		["ЛКМ — огонь, ПКМ или E — щит", "правый палец — огонь, кнопка со значком — щит"],
		["\nКолёсико мыши (G) — метка для напарника.", ""],
		["(Tab или после гибели)", "(кнопка со списком вверху или после гибели)"],
		["Shift — ускорение.", "Кнопка со стрелками — ускорение."],
		["применить — ЛКМ или E", "применить — большая кнопка справа"],
		["Shift в повороте — занос: отпустите", "Кнопка «Занос» в повороте: отпустите"],
		["Shift в повороте — занос с рывком", "Кнопка «Занос» в повороте даёт рывок"],
		["«Канонада»: зажмите ЛКМ и тяните от танка — направление и сила. Пробел — огонь.\nКолёсико — выбор снаряда, A / D — проехать.", "«Канонада»: ведите пальцем от танка — направление и сила. Огонь — красная кнопка внизу.\nСнаряд выбирают внизу, стрелки слева — проехать."],
		["Выберите постройку внизу", "Выберите постройку вверху"],
		["поставьте ЛКМ на своей базе", "ведите пальцем по своей базе и отпустите, где строить"],
		["быстрый клик", "быстрое касание"],
		["WASD — езда · мышь — прицел · ЛКМ/пробел — огонь · ПКМ/E — способность · R — перезарядка · Shift — ускорение (арена) · Tab — таблица",
			"Левый палец — езда · правый — прицел, дотянуть до края — огонь · кнопки справа — способность, перезарядка, ускорение"],
		["Нет предмета · Shift в повороте — занос", "Нет предмета"],
		["Shift в повороте — занос, заносы дают ускорение", "Заносы в поворотах дают ускорение"],
		["Наведите на любую", "Коснитесь любой"],
		["WASD — езда, мышь — прицел, ЛКМ — огонь", "Левый палец — езда, правый — прицел и огонь"],
		["W / S — вперёд и назад, A / D — поворот.", "Ведите левым пальцем: танк едет туда, куда показывает стик."],
		["Цельтесь мышью и стреляйте ЛКМ (или пробелом)", "Цельтесь правым стиком и дотяните его до края — танк стреляет"],
		["Выберите одну мышью", "Коснитесь одной и нажмите «Взять»"],
		["Нажмите R —", "Нажмите кнопку со стрелкой по кругу —"],
		["ставьте ЛКМ на своей базе (ПКМ или R — повернуть стену)", "ведите пальцем по своей базе и отпустите, где строить"],
		["ЛКМ — поставить на своей базе (в кругу), ПКМ или R — повернуть стену, ещё раз на кнопку — отмена", "ведите пальцем по своей базе и отпустите, где строить; ещё раз на кнопку — отмена"],
		[" Колёсико мыши (G) — метка: нажать — «Сюда/Враг», держать — меню.", ""],
		[" Колёсико мыши (G) — метка для союзников.", ""],
		[" Колёсико (G) — метка союзникам.", ""],
		["Клавиши 1–8 или панель слева — прокачка", "Панель слева — прокачка"],
		[" (клавиши 1–8)", ""],
		["(выбор — Tab или после гибели)", "(выбор — кнопка со списком вверху или после гибели)"],
		["новый класс (Tab)", "новый класс (кнопка со списком вверху)"],
		["Shift — рывок", "Кнопка со стрелками — рывок"],
		["Shift — ускорение за энергию", "Кнопка со стрелками — ускорение за энергию"],
		["Держите Tab — таблица: счёт и карточки всех игроков.", "Держите кнопку со списком вверху — таблица: счёт и карточки всех игроков."],
		["ПКМ или E — способность.", "Кнопка со значком — способность."],
		["ПКМ / E — ", ""],
		[" (ПКМ / E)", ""],
		[" (ПКМ)", ""],
		["ПКМ или E — способность танка", "Кнопка со значком справа — способность танка"],
		["способность с карточки: ПКМ или E", "способность с карточки: та же кнопка со значком"],
		["[ПКМ] ", ""],
		["ЛКМ / E — ", ""],
		["ЛКМ / Пробел — следующий", "коснитесь экрана — следующий"],
		["нажмите Tab коротко", "коснитесь кнопки со списком"],
		["нажмите Tab", "кнопка со списком вверху"],
		["(или Tab)", "(или кнопка со списком вверху)"],
		["Улучшение ждёт выбора — Tab", "Улучшение ждёт выбора — кнопка со списком вверху"],
		["Продолжить (Esc)", "Продолжить"],
		["F3 — скрыть", ""],
		["Тяните мышью от танка: направление и сила.", "Ведите пальцем от танка: направление и сила."],
		["Нажмите на звёздочку на карточке режима", "Коснитесь звёздочки на карточке режима"],
		["(ПКМ)", ""],
		["Пробел", ""],
	],
	"en": [
		["LMB to fire, RMB or E for the shield", "right finger to fire, the icon button for the shield"],
		["\nMouse wheel (G) — a mark for your teammate.", ""],
		["(Tab or after death)", "(the list button at the top or after death)"],
		["Shift — boost.", "The arrows button — boost."],
		["use them with LMB or E", "use them with the big button on the right"],
		["Shift in a turn — drift: release it", "The Drift button in a turn: release it"],
		["Shift in a turn — a drift with a boost", "The Drift button in a turn gives a boost"],
		["Cannonade: hold LMB and drag away from the tank — direction and power. Space — fire.\nMouse wheel — choose a shell, A / D — move.", "Cannonade: drag your finger away from the tank — direction and power. The red button below — fire.\nChoose a shell at the bottom, arrows on the left — move."],
		["Choose a building below", "Choose a building at the top"],
		["place it on your base with LMB", "drag over your base and release where to build"],
		["quick click", "quick tap"],
		["WASD — drive · mouse — aim · LMB/space — fire · RMB/E — ability · R — reload · Shift — boost (arena) · Tab — scoreboard",
			"Left thumb — drive · right thumb — aim, pull to the edge — fire · buttons on the right — ability, reload, boost"],
		["No item · Shift in a turn = drift", "No item"],
		["Shift in a turn — drift, drifts give a boost", "Drifting in turns gives a boost"],
		["Hover over any stop", "Tap any stop"],
		["WASD — drive, mouse — aim, LMB — fire", "Left thumb — drive, right thumb — aim and fire"],
		["W / S — forward and back, A / D — turn.", "Slide your left thumb: the tank drives where the stick points."],
		["Aim with the mouse and fire with LMB (or space)", "Aim with the right stick and pull it to the edge to fire"],
		["Pick one with the mouse", "Tap one and press Take"],
		["Press R to", "Tap the round arrow button to"],
		["place it with LMB on your base (RMB or R — rotate wall)", "drag on your base and release where to build"],
		["LMB — place on your base (in the circle), RMB or R — rotate wall, click the button again — cancel", "drag on your base and release where to build; tap the button again — cancel"],
		[" Mouse wheel (G) — ping: tap — «Here/Enemy», hold — menu.", ""],
		["Keys 1–8 or the left panel — upgrade", "Left panel — upgrade"],
		[" (keys 1–8)", ""],
		["RMB / E — ", ""],
		[" (RMB / E)", ""],
		[" (RMB)", ""],
		["[RMB] ", ""],
		["LMB / E — ", ""],
		["LMB / Space", "tap the screen"],
		["RMB or E", "the icon button"],
		["LMB or E", "the big button on the right"],
		["Resume (Esc)", "Resume"],
		["F3 — hide", ""],
		["Tab", "the list button"],
		["Shift", "the arrows button"],
		["Drag the mouse from your tank to set direction and power.", "Drag from your tank to set direction and power."],
		["Click the star on a mode card", "Tap the star on a mode card"],
		["hold the left mouse button and drag away from the tank: direction and power. Space — fire.\nArrows — fine aim, A / D — drive a little on your turn, wheel or 1–9 and 0 — shell.", "touch the field and drag away from the tank: direction and power. Fire is the red button below.\nAngle and Power buttons — fine aim, arrows on the left — drive a little on your turn, pick a shell below."],
		["(RMB)", ""],
		["Space", ""],
	],
}


## Телефон с автоприцелом: поверх TOUCH_WORDS (и по-русски, и по-английски).
const AUTO_WORDS := [
	["правый палец — огонь", "красная кнопка — огонь"],
	["правый — прицел, дотянуть до края — огонь", "красная кнопка — огонь, танк целится сам"],
	["правый — прицел и огонь", "красная кнопка — огонь"],
	["Целься правым стиком и дотяни его до края — танк стреляет", "Держи красную кнопку: танк целится сам. Поведи палец в сторону — целишься ты"],
	["right finger to fire", "the red button to fire"],
	["right thumb — aim, pull to the edge — fire", "red button — fire, the tank aims itself"],
	["right thumb — aim and fire", "red button — fire"],
	["Aim with the right stick and pull it to the edge to fire", "Hold the red button: the tank aims itself. Slide your finger to aim yourself"],
]


## Перевод подсказки с названиями кнопок под то, чем сейчас играют.
static func kt(text: String) -> String:
	var t := str(TranslationServer.translate(text))
	if not pad and not touch:
		return t
	var words: Dictionary = PAD_WORDS if pad else TOUCH_WORDS
	for w in words["en" if TranslationServer.get_locale().begins_with("en") else "ru"]:
		t = t.replace(w[0], w[1])
	if not pad and Profile.aim_auto:
		for w in AUTO_WORDS:
			t = t.replace(w[0], w[1])
	return t
