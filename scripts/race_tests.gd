extends Node
## Отладка: `--race-bots-test` — как боты в «Гонках» объезжают мины: доля подрывов по сложности и время круга.
## Быстро: `godot --headless --fixed-fps 60 -- --race-bots-test --time-scale=1`.

const RUNS := 2          # заездов на трассу
const LIMIT := 7200      # кадров на заезд, дольше — бот застрял
var game: Node
var fails := 0


func check(what: String, ok: bool, info: Variant = "") -> void:
	print("[racebots] %s %s %s" % ["OK  " if ok else "FAIL", what, info])
	if not ok:
		fails += 1


## Один бот едет один круг; мины лежат на его пути. Возвращает [время круга, подрывов, мин].
func lap(track: int, skill: int, with_mines: bool) -> Array:
	var r: Node2D = game.race
	var b: int = game.BOT_ID
	game.bot_skill = skill
	game._host_next_round()
	Cards.mutator = ""
	for id in game.tanks.keys():
		game.tanks[id].free()
	game.tanks.clear()
	r.build_round(0, track)
	for i in r.boxes_on.size():
		r.boxes_on[i] = false   # без предметов: нитро мешало бы замеру
	game.tanks[1].dead = true
	game.countdown = 0.05
	while game.phase != game.Phase.FIGHT:
		await get_tree().physics_frame
	var w: Array = r.wps()
	var n := 0
	if with_mines:
		for i in range(1, w.size()):
			var p: Vector2 = w[i].lerp(w[(i + 1) % w.size()], randf_range(0.35, 0.65))
			if r._room_at(p, 30.0, ""):
				n += 1
				r.mines["T%d" % i] = {"pos": p, "owner": 1}
	var f := 0
	while int(r.lap[b]) < 1 and f < LIMIT:
		await get_tree().physics_frame
		f += 1
	if f >= LIMIT:
		print("[racebots] застрял: трасса %d, место %s, точка пути %d" % [track, game.tanks[b].position, r.ai_idx[b]])
	var gone: int = n - r.mines.size()
	return [f / 60.0, gone, n]


func run() -> void:
	var b: int = game.BOT_ID
	game.names = {1: "A", b: "B"}
	game._start_duel([1, b], {1: 0, b: 1}, true)
	var share: Array = []
	var stuck := 0
	for sk in 3:
		var hit := 0
		var all := 0
		var tm := 0.0
		for tr_i in game.race.TRACKS.size():
			for k in RUNS:
				var a: Array = await lap(tr_i, sk, true)
				tm += a[0]
				hit += a[1]
				all += a[2]
				if a[0] >= LIMIT / 60.0:
					stuck += 1
		share.append(100.0 * hit / all)
		print("[racebots] сложность %d: подрывов %d из %d, круг в среднем %.1f с" % [sk, hit, all, tm / RUNS / game.race.TRACKS.size()])
	var clean := 0.0
	for tr_i in game.race.TRACKS.size():
		clean += (await lap(tr_i, 1, false))[0]
	print("[racebots] круг без мин: в среднем %.1f с" % (clean / game.race.TRACKS.size()))
	check("чем сложнее бот, тем реже подрывается", share[2] < share[1] and share[1] < share[0], "лёгкие %.0f%%, обычные %.0f%%, сложные %.0f%%" % share)
	check("иногда попадаются все, даже сложные", share[2] > 3.0)
	check("объезжают даже лёгкие", share[0] < 90.0)
	check("никто не застрял", stuck == 0)
	print("[racebots] DONE fails=%d" % fails)
	get_tree().quit()
