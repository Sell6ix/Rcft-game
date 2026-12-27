extends Node
## Замер (--perf[=СЕКУНДЫ]): раз в столько секунд игры — сколько стоит кадр, сколько узлов, памяти и команд рисования.
## С --fixed-fps кадры идут без пауз, поэтому время между ними и есть расчёт. --perf-hitches — ещё и каждый рывок.
## --perf-cards=N — всем по N карточек в каждом бою. --perf-style=neon — в каком стиле, --perf-low — простые эффекты, как на телефоне.

var game: Node
var every := 30.0
var give := 0
var _t := 0.0
var _last := 0
var _times := PackedFloat32Array()
var _draws := 0
var _bul := 0
var _given := -1
var _total := 0.0
var _hitches := OS.get_cmdline_user_args().has("--perf-hitches")


func _ready() -> void:
	process_priority = 1000
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perf="):
			every = float(a.substr(7))
		elif a.begins_with("--perf-cards="):
			give = int(a.substr(13))
		elif a.begins_with("--perf-style="):
			Profile.persist = false
			game.set_gfx_style(a.substr(13))
		elif a == "--perf-low":
			Profile.persist = false
			Profile.fx_low = true
			game.apply_graphics()


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last > 0 and now - _last > 15000 and _hitches:
		print("[perf] рывок %.0f мс: %.1f с, фаза %d, %s волна %d раунд %d" % [(now - _last) / 1000.0, _total, game.phase, game.mode, game.arena.wave, game.arena.siege.round_no])
	if _last > 0 and game.phase != game.Phase.MENU:
		_times.append((now - _last) / 1000.0)
	_last = now
	_total += delta
	_draws = maxi(_draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	_bul = maxi(_bul, game.bullet_layer.get_child_count())
	if give > 0 and game.phase == game.Phase.FIGHT and _given != game.world_gen:
		_given = game.world_gen
		for id in game.tanks.keys():
			if not game.stats.has(id) or game.cards_taken.get(id, []).size() >= give:
				continue
			for i in give:
				var o: Array = Cards.random_options(1, game.rng, game.cards_taken.get(id, []), game.card_pool_for(id))
				if o.is_empty():
					break
				if game.mode == "arena":
					game.arena.rpc_arena_card.rpc(id, o[0])
				else:
					game.rpc_card_applied.rpc(id, o[0])
	_t += delta
	if _t < every or _times.is_empty():
		return
	_t = 0.0
	_times.sort()
	var sum := 0.0
	for x in _times:
		sum += x
	var n := _times.size()
	print("[perf] %4.0f с | кадр мс: среднее %.2f, 99%% %.2f, худший %.1f | узлов %d | объектов %d | %.1f МБ | снарядов до %d | рисований до %d | раунд %d" % [_total, sum / n,
		_times[int(n * 0.99)], _times[n - 1], int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, _bul, _draws, game.round_num])
	_times.clear()
	_draws = 0
	_bul = 0
