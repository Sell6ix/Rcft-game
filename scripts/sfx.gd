extends Node
## Звуки: файлы из art/audio/sfx (если есть), иначе синтез в коде. Плюс фоновая музыка.
## Sfx.play("shot", world_pos) — громкость падает с расстоянием до камеры.

const RATE := 22050
const VOICES := 24
## Сколько одинаковых звуков может звучать разом: лишние не играют, а каждый следующий
## в пачке тише, чтобы 10 выстрелов подряд не забивали музыку и не хрипели.
const MAX_SAME := {"shot": 4, "wagon": 3, "hit": 4, "boom": 4, "bounce": 3, "shot_hive": 3, "pickup": 3}
const SAME_WINDOW := 0.09   # сек: звуки ближе по времени считаются одной пачкой
const SFX_DIR := "res://art/audio/sfx/"
const MUSIC_DIR := "res://art/audio/music/"
const FILE_SOUNDS := ["boom", "boost", "bounce", "card_pick", "crate", "death", "defeat", "engine_loop", "hit", "level",
	"pickup", "ram", "round_start", "shot", "shot_hive", "shot_mortar", "shot_sniper", "ui_click", "ui_hover", "victory", "wagon"]

var music: AudioStreamPlayer
var _music_name := ""

var sounds: Dictionary = {}
var variants: Dictionary = {}   # имя -> [вариант 2, вариант 3, ...] (shot_2.wav, shot_3.wav)
var _recent: Dictionary = {}    # имя -> [время запуска, ...] за последние SAME_WINDOW*4 сек
var players: Array = []
var listener_pos := Vector2.ZERO
var enabled := true
var _next := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		enabled = false
		return
	var r := RandomNumberGenerator.new()
	r.seed = 7
	sounds["shot"] = _make(0.14, func(t: float, k: float) -> float:
		return (r.randf_range(-1, 1) * 0.6 + sin(t * TAU * lerpf(420.0, 90.0, k)) * 0.5) * pow(1.0 - k, 2.0))
	sounds["wagon"] = _make(0.08, func(t: float, k: float) -> float:
		return sin(t * TAU * lerpf(900.0, 300.0, k)) * 0.5 * (1.0 - k))
	sounds["bounce"] = _make(0.05, func(t: float, k: float) -> float:
		return sin(t * TAU * 1400.0) * 0.35 * (1.0 - k))
	sounds["hit"] = _make(0.12, func(t: float, k: float) -> float:
		return (r.randf_range(-1, 1) * 0.7 + sin(t * TAU * 180.0) * 0.5) * (1.0 - k))
	var lp := [0.0]
	sounds["boom"] = _make(0.7, func(t: float, k: float) -> float:
		lp[0] = lerpf(lp[0], r.randf_range(-1, 1), 0.08)
		return (lp[0] * 2.5 + sin(t * TAU * lerpf(70.0, 30.0, k)) * 0.6) * pow(1.0 - k, 1.6))
	sounds["pickup"] = _make(0.07, func(t: float, k: float) -> float:
		return sin(t * TAU * lerpf(700.0, 1300.0, k)) * 0.25 * (1.0 - k))
	sounds["level"] = _make(0.45, func(t: float, k: float) -> float:
		var notes := [523.0, 659.0, 784.0, 1046.0]
		var f: float = notes[mini(int(k * 4.0), 3)]
		return sin(t * TAU * f) * 0.35 * (1.0 - k * 0.6))
	sounds["crate"] = _make(0.3, func(t: float, k: float) -> float:
		return sin(t * TAU * lerpf(300.0, 900.0, k)) * 0.35 * (1.0 - k))
	sounds["death"] = _make(1.0, func(t: float, k: float) -> float:
		lp[0] = lerpf(lp[0], r.randf_range(-1, 1), 0.05)
		return (lp[0] * 3.0 + sin(t * TAU * lerpf(90.0, 25.0, k))) * 0.6 * pow(1.0 - k, 1.3))
	# рулетка режимов: деревянный щелчок и аккорд, когда режим выпал
	sounds["reel_tick"] = _make(0.035, func(t: float, k: float) -> float:
		return (sin(t * TAU * 1150.0) * 0.4 + r.randf_range(-1, 1) * 0.25) * pow(1.0 - k, 3.0))
	sounds["reel_win"] = _make(1.1, func(t: float, k: float) -> float:
		var v := 0.0
		for i in 4:
			var t0 := i * 0.07
			if t > t0:
				v += sin((t - t0) * TAU * [523.0, 659.0, 784.0, 1046.0][i]) * exp(-(t - t0) * 3.5)
		return v * 0.28 * minf(1.0, (1.0 - k) * 6.0))
	# шины громкости: Master / Music / SFX (настраиваются в «Настройках»)
	for bn in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bn) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bn)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_setup_bus_effects()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		players.append(p)
	# готовые звуки из Blender-набора заменяют синтезированные
	for n in FILE_SOUNDS:
		var path: String = SFX_DIR + n + ".wav"
		if ResourceLoader.exists(path):
			sounds[n] = load(path)
			var vs: Array = []
			for k in range(2, 5):
				var vp: String = SFX_DIR + n + "_%d.wav" % k
				if ResourceLoader.exists(vp):
					vs.append(load(vp))
			if not vs.is_empty():
				variants[n] = vs
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	music.volume_db = MUSIC_DB
	add_child(music)
	# звук клика для всех кнопок
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is BaseButton:
			n.pressed.connect(func() -> void: play("ui_click", null, -10.0)))


func apply_volumes() -> void:
	var vals := {"Master": Profile.vol_master, "Music": Profile.vol_music, "SFX": Profile.vol_sfx}
	for bn in vals:
		var idx := AudioServer.get_bus_index(bn)
		if idx >= 0:
			var v: float = clampf(float(vals[bn]), 0.0, 1.0)
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
			AudioServer.set_bus_mute(idx, v <= 0.001)


## Шина SFX: мягкий компрессор (пачка взрывов не перекрывает музыку),
## Master: лимитер, чтобы сумма никогда не хрипела. Громкость из «Настроек» ставится
## на сами шины и от эффектов не зависит.
func _setup_bus_effects() -> void:
	var sfx_i := AudioServer.get_bus_index("SFX")
	if sfx_i >= 0 and AudioServer.get_bus_effect_count(sfx_i) == 0:
		var c := AudioEffectCompressor.new()
		c.threshold = -14.0
		c.ratio = 4.0
		c.attack_us = 1500.0
		c.release_ms = 160.0
		c.gain = 1.5
		AudioServer.add_bus_effect(sfx_i, c)
	var m_i := AudioServer.get_bus_index("Master")
	if m_i >= 0 and AudioServer.get_bus_effect_count(m_i) == 0:
		var l := AudioEffectHardLimiter.new()
		l.ceiling_db = -1.0
		l.release = 0.1
		AudioServer.add_bus_effect(m_i, l)


## Фоновая музыка: имя темы (файл art/audio/music/<имя>_loop.ogg); "" — тишина.
## Темы режимов: menu, battle (раунды, дуэль, 2×2), arena, coop («Оборона»), boss, poly,
## siege, race, sport («Футбол», «Царь горы»), cannon, expedition («Поход»), grandprix.
## Если файла темы нет, играет battle.
const MUSIC_DB := -14.0
var wanted_music := ""
var _fade: Tween


func play_music(name: String) -> void:
	wanted_music = name
	if not enabled:
		return
	if not Profile.music_on:
		name = ""
	if name == _music_name and (name == "" or music.playing):
		return
	_music_name = name
	music.stop()
	if name == "":
		return
	var path := MUSIC_DIR + name + "_loop.ogg"
	if not ResourceLoader.exists(path):
		path = MUSIC_DIR + "battle_loop.ogg"
		if name == "menu" or not ResourceLoader.exists(path):
			return
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis:
		st.loop = true
	music.stream = st
	if "--music-log" in OS.get_cmdline_user_args():
		print("[music] ", name, " -> ", path)
	# короткое нарастание, чтобы смена темы не обрывалась щелчком
	if _fade and _fade.is_valid():
		_fade.kill()
	music.volume_db = MUSIC_DB - 24.0
	music.play()
	_fade = create_tween()
	_fade.tween_property(music, "volume_db", MUSIC_DB, 0.6)


func _make(dur: float, fn: Callable) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var v := clampf(fn.call(t, float(i) / n), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


func play(sound: String, pos: Variant = null, volume_db: float = 0.0) -> void:
	if not enabled or not sounds.has(sound):
		return
	var vol := volume_db
	if pos != null:
		var d: float = listener_pos.distance_to(pos)
		if d > 1400.0:
			return
		vol += -d / 70.0
	# пачка одинаковых звуков: каждый следующий тише, сверх лимита — не играем
	var now := Time.get_ticks_msec() / 1000.0
	var rec: Array = _recent.get(sound, [])
	while not rec.is_empty() and now - float(rec[0]) > SAME_WINDOW * 4.0:
		rec.pop_front()
	var close := 0
	for tt in rec:
		if now - float(tt) < SAME_WINDOW:
			close += 1
	if close >= int(MAX_SAME.get(sound, 6)):
		return
	vol -= 3.0 * close + 0.8 * maxi(0, rec.size() - close)
	rec.append(now)
	_recent[sound] = rec
	var p: AudioStreamPlayer = players[_next]
	_next = (_next + 1) % VOICES
	var st: AudioStream = sounds[sound]
	if variants.has(sound):
		var k: int = randi() % (variants[sound].size() + 1)
		if k > 0:
			st = variants[sound][k - 1]
	p.stream = st
	p.volume_db = vol - 6.0
	p.pitch_scale = randf_range(0.92, 1.08)
	p.play()
