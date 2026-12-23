extends Node2D
## Зона в раундах «на выживание»: если бой затянулся, поле сжимается, и прятаться нельзя.
## Когда начинать, решает правило хоста «Зона в раунде» (rules.gd, "zone"; 0 — выключена).
## Круг считается у каждого из часов боя, урон наносит только хост.

const WARN := 5.0       # за сколько секунд предупредить
const SHRINK := 25.0    # сжатие до небольшого круга
const SMALL := 150.0
const CLOSE := 20.0     # потом круг закрывается совсем: раунд обязательно кончится
const DPS := 12.0
const CLOSED_K := 2.0   # круга больше нет — урон сильнее
const TICK := 0.5
const HURRY := 4.0      # во столько раз быстрее, когда живых людей не осталось

var game: Node
var hurried := false    # людей не осталось: сжимаем быстро, чтобы не ждать ботов
var on := false         # в этом раунде зона возможна
var clock := 0.0        # сколько идёт бой, с
var start_at := 0.0
var center := Vector2.ZERO
var _acc := 0.0


func stop() -> void:
	on = false
	queue_redraw()


func begin(walls: Array) -> void:
	start_at = float(game.rules.lim("zone", 0))
	on = start_at > 0.0 and not game.tutorial.on
	clock = 0.0
	hurried = false
	_acc = 0.0
	center = _find_center(walls)
	queue_redraw()


## Центр — на оси между сторонами, чтобы никому не было ближе; по возможности не в стене.
func _find_center(walls: Array) -> Vector2:
	var c: Vector2 = game.DUEL_RECT.get_center()
	for d in range(0, 241, 20):
		for y in [c.y - d, c.y + d]:
			var p := Vector2(c.x, y)
			if not walls.any(func(w): return w.grow(50.0).has_point(p)):
				return p
	return c


## Из живых остались только боты: круг сходится за несколько секунд, где бы он сейчас ни был.
func hurry() -> void:
	if hurried or game.tutorial.on:
		return
	hurried = true
	on = true
	if not active():
		start_at = clock
	queue_redraw()


func active() -> bool:
	return on and clock >= start_at


func radius() -> float:
	var t := clock - start_at
	var full: float = game.DUEL_RECT.size.length() / 2.0 + center.distance_to(game.DUEL_RECT.get_center())
	if t < SHRINK:
		return lerpf(full, SMALL, clampf(t / SHRINK, 0.0, 1.0))
	return lerpf(SMALL, 0.0, clampf((t - SHRINK) / CLOSE, 0.0, 1.0))


func outside(p: Vector2, k: float = 1.0) -> bool:
	return active() and p.distance_to(center) > radius() * k


func _physics_process(delta: float) -> void:
	if not on or game.mode != "duel" or game.phase != game.Phase.FIGHT:
		return
	var before := clock
	clock += delta * (HURRY if hurried else 1.0)
	if hurried:
		before = clock
	if before < start_at - WARN and clock >= start_at - WARN:
		game.flash_text(tr("Через %d с поле начнёт сжиматься") % int(WARN), 2.0)
	if before < start_at and clock >= start_at:
		game.flash_text("Зона сужается!", 2.0)
		Sfx.play("level", null, -6.0)
	if not active():
		return
	queue_redraw()
	if not multiplayer.is_server():
		return
	_acc += delta
	if _acc < TICK:
		return
	_acc -= TICK
	var r := radius()
	var ids: Array = game.tanks.keys()
	ids.shuffle()   # если здоровья поровну, выживает не всегда один и тот же
	for id in ids:
		if game.round_over_sent:
			return
		var t: Node2D = game.tanks[id]
		if not t.dead and t.position.distance_to(center) > r:
			game.host_damage(id, DPS * TICK * (CLOSED_K if r <= 0.0 else 1.0) * (3.0 if hurried else 1.0), id, true)


func _draw() -> void:
	if not active() or game.mode != "duel":
		return
	var r := radius()
	draw_arc(center, r + 1000.0, 0, TAU, 128, Color(0.35, 0.1, 0.6, 0.3), 2000.0)
	if r > 1.0:
		draw_arc(center, r, 0, TAU, 128, Color(0.6, 0.3, 1.0, 0.9), 5.0)
