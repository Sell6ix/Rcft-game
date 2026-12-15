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
	"cards": ["Карточки / выбор", KEY_TAB, []],
	"ping": ["Метка (и колёсико)", KEY_G, []],
}
const PAD_HINT := "Геймпад: стики — езда и прицел, RT — огонь, LT — способность, A — ускорение, X — перезарядка, Y — карточки, крестовина — выбор, Start — пауза, R3 — метка, Back — сеть. F3 — таблица сети."

static var _primary: Dictionary = {}   # действие -> клавиша, что сейчас стоит основной


static func setup() -> void:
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
	_add_button("card_1", JOY_BUTTON_DPAD_LEFT)
	_add_button("card_2", JOY_BUTTON_DPAD_UP)
	_add_button("card_3", JOY_BUTTON_DPAD_RIGHT)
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
	for dev in Input.get_connected_joypads():
		var v := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
		if v.length() > 0.35:
			return v
	return Vector2.ZERO
