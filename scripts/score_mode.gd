extends Node2D
## Общая часть режимов «Танковый футбол» и «Царь горы»: вариант раундов (mode "duel"),
## где раунд решает счёт, а не последний выживший. Уничтоженный танк возвращается через несколько
## секунд, карточки — между раундами, как обычно. Счёт и возрождения ведёт хост.

const RESPAWN := 3.0
const PROTECT := 2.5   # успеть отъехать и прицелиться: при 1.5 с погибали сразу после появления
const WORLD := Rect2(0, 0, 1600, 900)
const ZOOM := 0.8           # поле 1600×900 целиком помещается в экран 1280×720

var game: Node
var on := false
var clock := 0.0                 # время боя в этом раунде, с
var respawn_at: Dictionary = {}  # id → когда вернётся (по clock)


func stop() -> void:
	on = false
	reset_round()
	queue_redraw()


func reset_round() -> void:
	clock = 0.0
	respawn_at.clear()


func is_host() -> bool:
	return multiplayer.has_multiplayer_peer() and multiplayer.is_server()


## Идёт ли сейчас игра (счёт меняется только в бою и пока раунд не решён).
func live() -> bool:
	return on and game.phase == game.Phase.FIGHT


func set_camera() -> void:
	game.camera.zoom = Vector2(ZOOM, ZOOM)


func tick(delta: float) -> void:
	clock += delta
	if not is_host() or game.round_over_sent:
		return
	for id in respawn_at.keys():
		if clock >= float(respawn_at[id]) and game.tanks.has(id):
			var p := spawn_point(id)
			respawn_at.erase(id)
			rpc_respawn.rpc(id, p, (WORLD.get_center() - p).angle())


func host_on_death(id: int) -> void:
	rpc_wait_respawn.rpc(id, clock + RESPAWN)


@rpc("authority", "call_local", "reliable")
func rpc_wait_respawn(id: int, at: float) -> void:
	respawn_at[id] = at


@rpc("authority", "call_local", "reliable")
func rpc_respawn(id: int, pos: Vector2, rot: float) -> void:
	respawn_at.erase(id)
	if not game.tanks.has(id):
		return
	game.clear_effects(id)
	var t: Node2D = game.tanks[id]
	t.reset_state(game.stats[id], pos, rot)   # «Феникс» остаётся потраченным: он раз за раунд
	t.protect_left = PROTECT
	t.reset_physics_interpolation()
	game.spawn_fx(pos, 40.0, t.color, 0.35, false)
	Sfx.play("pickup", pos, -6.0)


## Строка «вернётесь через N» для уничтоженного игрока.
func death_text() -> String:
	var me: int = multiplayer.get_unique_id()
	if not live() or not game.tanks.has(me) or not game.tanks[me].dead:
		return ""
	return tr("Танк уничтожен — вернётесь через %d с") % maxi(1, int(ceil(float(respawn_at.get(me, clock + RESPAWN)) - clock)))


static func clock_text(sec: float) -> String:
	var s := maxi(0, int(ceil(sec)))
	return "%d:%02d" % [s / 60, s % 60]


## Есть ли под этим прямоугольником экрана что-то важное (свой танк; в футболе — ещё и мяч).
func under_hud(r: Rect2) -> bool:
	var me: Node2D = game.tanks.get(multiplayer.get_unique_id())
	return me != null and not me.dead and r.has_point(_to_screen(me.position))


func _to_screen(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * p


# ---------- Переопределяют режимы ----------

func mode_name() -> String:
	return ""


func hint_key() -> String:
	return ""


func wins_needed() -> int:
	return 3


func build_round(_rnum: int, _seed: int) -> void:
	pass


func spawn_point(_id: int) -> Vector2:
	return WORLD.get_center()


func hud_text() -> String:
	return ""


func result_text(_winner: int) -> String:
	return ""


func pick_title() -> String:
	return "Раунд проигран — выберите карточку"
