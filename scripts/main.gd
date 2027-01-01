extends Node2D
## Главная сцена: меню, лобби, арена, раунды дуэли, выбор карточек.
## Хост (peer 1) — источник истины: начинает раунды, считает урон и победы.
## Режимы: «Дуэль» (раунды 1 на 1) и «Арена» (scripts/arena.gd).

const BOT_ID := -1000  # боты имеют отрицательные id, у игроков id всегда положительные
const WINS_TO_WIN := 3
const MAX_PLAYERS := 3
const TankScript := preload("res://scripts/tank.gd")
const BulletScript := preload("res://scripts/bullet.gd")
const FxScript := preload("res://scripts/fx.gd")
const MineScript := preload("res://scripts/mine.gd")
const CloudScript := preload("res://scripts/cloud.gd")
const BombScript := preload("res://scripts/bomb.gd")
const LiveMapScript := preload("res://scripts/live_map.gd")
const ZoneScript := preload("res://scripts/round_zone.gd")
const MINE_RADIUS := 75.0
const MINE_DAMAGE := 65.0
const MINE_TRIGGER := 24.0    # зазор до корпуса, при котором мина срабатывает
const MINE_ROW := 3           # мин за одно применение
const MINE_GAP := 80.0        # расстояние между ними: взрыв одной гасит соседних
const MINE_MAX := 6           # на танк; старые исчезают
var debug_god := false
const FxTextScript := preload("res://scripts/fx_text.gd")
const TracksScript := preload("res://scripts/tracks.gd")
const PropScript := preload("res://scripts/prop.gd")
const BARREL_DMG := 45.0
const BARREL_RADIUS := 95.0
const ArenaScript := preload("res://scripts/arena.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const HudPlates := preload("res://scripts/hud_plates.gd")
const PreviewScript := preload("res://scripts/garage_preview.gd")
const GarageScript := preload("res://scripts/garage.gd")
const ShopScript := preload("res://scripts/shop.gd")
const TokenTag := preload("res://scripts/token_tag.gd")
const LookScript := preload("res://scripts/look.gd")
const LookWinScript := preload("res://scripts/look_win.gd")
const WinnersScript := preload("res://scripts/winners.gd")
const LookFxScript := preload("res://scripts/look_fx.gd")
const BackdropScript := preload("res://scripts/backdrop.gd")
const HomeScript := preload("res://scripts/home.gd")
const ModeMenuScript := preload("res://scripts/mode_menu.gd")
## Режимы для карточек меню: название, описание, иконка, цвет, запуск с ботами, запуск в лобби.
const MENU_MODES := [
	["Раунды", "каждый сам за себя,\nкарточки после\nкаждого раунда", "cls_sniper", Color("ff8a3d"), "_start_bot_ffa", "_lobby_start_ffa"],
	["Арена", "растите, собирайте\nвагоны и уровни,\nсобытия и босс", "cls_hive", Color("a3ff6b"), "_start_bot_arena", "_lobby_start_arena"],
	["Оборона", "вместе против волн\nврагов и боссов", "barrier", Color("5ad1ff"), "_start_bot_coop", "_lobby_start_coop"],
	["Дуэль", "1 на 1,\nпроигравший раунд\nберёт карточку", "twin", Color("ff6b6b"), "_start_bot_match", "_lobby_start_duel"],
	["2 на 2", "командные раунды,\nботы добирают\nсостав", "armor", Color("c9a0ff"), "_start_bot_teams", "_lobby_start_teams"],
	["Полигон", "стреляйте по фигурам,\nкачайте танк\nи классы до 45 ур.", "cls_buckshot", Color("ffd84a"), "_start_bot_poly", "_lobby_start_poly"],
	["Штурм", "стройте базу,\nукрадите флаг врага,\nкачайте танк", "cls_mortar", Color("7ee081"), "_start_bot_siege", "_lobby_start_siege"],
	["Гонки", "трасса и круги,\nпредметы из капсул,\nкарточки после заезда", "turbo", Color("ffb000"), "_start_bot_race", "_lobby_start_race"],
	["Футбол", "толкайте мяч корпусом\nи выстрелами в ворота,\nкарточки после гола", "mode_football", Color("5fd06a"), "_start_bot_football", "_lobby_start_football"],
	["Царь горы", "держите центр карты\nв одиночку — очко\nза каждую секунду", "mode_hill", Color("ffd84a"), "_start_bot_hill", "_lobby_start_hill"],
	["Канонада", "вид сбоку, холмы, ходы:\nугол, сила и ветер,\nвзрывы роют землю", "mode_cannon", Color("ff9a6b"), "_start_bot_cannon", "_lobby_start_cannon"],
	["Поход", "вместе по карте\nс развилками: бои,\nсундуки, магазин, босс", "mode_trek", Color("e8a04a"), "_start_bot_trek", "_lobby_start_trek"],
]
const FootballScript := preload("res://scripts/football.gd")
const HillScript := preload("res://scripts/hill.gd")
const CannonScript := preload("res://scripts/cannon.gd")
const CannonTankScript := preload("res://scripts/cannon_tank.gd")
const CannonHudScript := preload("res://scripts/cannon_hud.gd")
const BallScript := preload("res://scripts/ball.gd")
const RaceScript := preload("res://scripts/race.gd")
const RulesScript := preload("res://scripts/rules.gd")
const UiFit := preload("res://scripts/ui_fit.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const UpdaterScript = preload("res://scripts/updater.gd")
const BugScript = preload("res://scripts/bugreport.gd")
const MarketScript = preload("res://scripts/market.gd")
const TutorialScript = preload("res://scripts/tutorial.gd")
const RecapScript := preload("res://scripts/recap.gd")
var recap: Node
var recap_panel: Control
const ScoreboardScript := preload("res://scripts/scoreboard.gd")
var scoreboard: Control         # таблица матча (держать Tab)
var tutorial: Node
var market: Control
var updater: Control
const OnlineView = preload("res://scripts/online_view.gd")
var online_view: ColorRect
const HostWait = preload("res://scripts/host_wait.gd")
var host_wait: Node
const Invite = preload("res://scripts/invite.gd")
var invite: Node
var share_btn: Button
var bugreport: Control
var mutator_btn: Button
var recap_box: VBoxContainer
var race: Node2D
var live: Node2D            # порталы, движущиеся стены, конвейеры (карты LiveMapScript.MAPS)
var zone: Node2D            # зона в затянувшихся раундах
var live_maps := true       # брать ли живые карты в случайный выбор
var debug_layouts: Array = []   # отладка: --layout=N[,N]
var football: Node2D
var hill: Node2D
var cannon: Node2D          # «Канонада»: вид сбоку, ходы (cannon.gd)
var cannon_salvo := false   # настройка: все целятся и стреляют вместе
var race_kind := 0          # «Гонки»: 0 — Гран-при, 1 — заезды до побед, 2 — заезд на время (один)
var tt_track := 0           # заезд на время: какая трасса
const RACE_KINDS := ["Гран-при", "Заезды до побед", "На время"]
const MapEditorScript := preload("res://scripts/editor.gd")
const ControlsScript := preload("res://scripts/controls.gd")
const SettingsScript := preload("res://scripts/settings.gd")
const ProgressScript := preload("res://scripts/progress.gd")
const TouchScript := preload("res://scripts/touch.gd")
const PhoneUi := preload("res://scripts/phone_ui.gd")
const PadNavScript := preload("res://scripts/pad_nav.gd")
const NetDiagScript := preload("res://scripts/net_diag.gd")
const PingsScript := preload("res://scripts/pings.gd")
const EmotesScript := preload("res://scripts/emotes.gd")
const RejoinScript := preload("res://scripts/rejoin.gd")
const TourScript := preload("res://scripts/tournament.gd")
var rejoin: Node
var tour: Node                # турнир: несколько режимов подряд с общим счётом
var rejoin_btn: Button
var pings: Node2D
var emotes: Node2D           # быстрые фразы и смайлики (T)
var diag: Node
const CardButtonScript := preload("res://scripts/card_button.gd")
const PLAYER_COLORS := [Color("ff8a3d"), Color("3dd6ff"), Color("a3ff6b"), Color("ff5ad1"),
	Color("ffe066"), Color("c9a0ff"), Color("ff6b6b"), Color("9ad0c2")]
const DUEL_RECT := Rect2(0, 0, 1280, 720)
const WALL := 20.0
const WALL_COLOR := Color("2b3240")

## Карты дуэли: стены внутри арены + точки появления двух игроков.
const LAYOUTS := [
	{"walls": [Rect2(600, 260, 80, 200), Rect2(300, 140, 40, 180), Rect2(940, 400, 40, 180)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)]},
	{"walls": [Rect2(620, 120, 40, 480), Rect2(420, 340, 440, 40), Rect2(200, 200, 120, 30), Rect2(960, 490, 120, 30)],
	 "spawns": [Vector2(110, 600), Vector2(1170, 120)]},
	{"walls": [Rect2(320, 20, 40, 300), Rect2(920, 400, 40, 300), Rect2(560, 300, 160, 120)],
	 "spawns": [Vector2(110, 110), Vector2(1170, 610)]},
	{"walls": [Rect2(340, 170, 90, 90), Rect2(850, 170, 90, 90), Rect2(340, 460, 90, 90), Rect2(850, 460, 90, 90), Rect2(610, 330, 60, 60)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)]},
	{"walls": [Rect2(200, 120, 880, 30), Rect2(200, 570, 880, 30), Rect2(625, 240, 30, 240)],
	 "spawns": [Vector2(110, 360), Vector2(1170, 360)]},
]

enum Phase { MENU, WAITING, COUNTDOWN, FIGHT, ROUND_END, PICK, MATCH_OVER }

var phase: int = Phase.MENU
var mode := "duel"
var players: Array = []
var names: Dictionary = {}     # id -> имя (для лобби и подписей)
var profiles: Dictionary = {}  # id -> {name, color, skin, cards, classes} — профили людей
var wins: Dictionary = {}
var fights: Dictionary = {}     # команда -> выигранных боёв в этом раунде, см. fights_to_win()
var stats: Dictionary = {}
var cards_taken: Dictionary = {}
var tanks: Dictionary = {}
var round_num := 0
var countdown := 0.0
var shot_counter := 0
var round_over_sent := false
var pending_picks: Dictionary = {}   # дуэль: id -> варианты карточек
var pick_view: Dictionary = {}       # чужой выбор после раунда: id -> [варианты, что взял]
var teams: Dictionary = {}           # id -> номер команды (0/1); нет записи — каждый сам за себя
var autopilot := false
var autotest := false
var autostart_mode := ""
var balance: Node = null
var takeover: Dictionary = {}   # id вышедших игроков, их танки ведёт бот хоста
var _kick_reason := ""
var autostart_players := 0
var world_rect := DUEL_RECT
var rng := RandomNumberGenerator.new()

var arena: Node
var progress: Node
var camera: Camera2D
var world: Node2D
var wall_layer: Node2D
var tank_layer: Node2D
var bullet_layer: Node2D
var fx_layer: Node2D
var cloud_layer: Node2D   # ядовитые облака и мины: на земле, под танками и ящиками
var tracks: Node2D
var prop_layer: Node2D
var props: Dictionary = {}
var shake_amount := 0.0
var hurt_overlay: ColorRect

# интерфейс
var ui: Control           # корень интерфейса (масштабируется настройкой «Размер интерфейса»)
var ui_layer: CanvasLayer
var menu_panel: Control
var home: Control             # главный экран (home.gd)
var modes_panel: Control      # страница выбора режима
var friends_panel: Control    # «С друзьями»: онлайн, Steam, IP
var more_panel: Control       # «Ещё»
var design_pick: Control      # выбор дизайна (design_pick.gd)
var status_label: Label
var ip_edit: LineEdit
var steam_host_btn: Button
var ip_panel: ColorRect
var phone_ui: Node           # только при управлении пальцами
var lobby_panel: Control
var lobby_label: Label          # мутатор недели в левой колонке лобби
var lobby_players: VBoxContainer
var lobby_players_head: Label
var lobby_tools: HBoxContainer
var lobby_player_rows: Dictionary = {}   # id игрока -> строка в лобби (для пузырей фраз)
var lobby_status: Label
var poly_panel: VBoxContainer
var siege_panel: Control
var siege_btns: Dictionary = {}
var siege_hint: Label
var poly_rows: Array = []
var lobby_wait_label: Label
var invite_btn: Button
var hud: Control
var score_label: Label
var center_label: Label
var cards_left: Label
var cards_right: Label
var board_label: Label
var minimap: Control
var level_label: Label
var offer_row: HBoxContainer
var pick_panel: Control
var pick_title: Label
var pick_hint: Label
var pick_owned: Label
var pick_confirm: Button
var _cs_sel := -1
var _cs_gen := 0
var _cs_ready := false
var pick_row: HBoxContainer
var over_panel: Control
var recap_show: Control           # танки победителей в итогах матча
var match_winners: Array = []
const OVER_FONT := 30
var pause_panel: Control
var settings_panel: Control
var pad_nav: Node
var touch: Control            # управление пальцами (touch.gd), на компьютере выключено
var help_label: Label         # строка управления внизу меню
var pad_aiming := false   # прицел правым стиком; движение мыши возвращает прицел мышью
var hint_panel: Control
var round_panel: Control
var round_title: Label
var round_label: Label
var round_cards: HBoxContainer
var round_status: Label
var round_next_btn: Button
var round_finish_btn: Button
var round_waiting: Array = []
var pause_open := false
var pause_music_btn: Button
var pause_resume_btn: Button
var death_label: Label
var offer_hint: Label
var garage_panel: Control
var editor: Control
var custom_map: Dictionary = {}   # своя карта для раундов (пусто — случайные)
var map_btns: Array = []
# настройки лобби (решает хост)
var bot_setting := -1            # -1 — авто (добить до полного состава), иначе ровно столько ботов
## 0 лёгкие, 1 обычные, 2 сложные (ИИ считается у хоста). Выбрали сами или задал тест — подбор «авто» выключается.
var bot_skill := 1:
	set(v):
		bot_skill = v
		bot_auto = false
var bot_auto := true             # сложность подбирается под игрока, см. auto_skill()
var arena_format := 3            # 0 один матч, 1 раунды на время, 2/3/4 раунды на 1/3/5 жизней
const ARENA_LIVES := [0, 0, 1, 3, 5]
var lobby_modes: Control      # выбор режима в лобби (mode_menu.gd)
var lobby_mode := 0            # режим, выбранный хостом в лобби (индекс MENU_MODES)
var lobby_opts: Dictionary = {}
var rules: Node               # свои правила хоста: победы, здоровье, карточки
var lobby_start_btn: Button
var setup_fav_btn: Button
var setup_panel: Control       # окно «Режим» в меню
var setup_mode := 0
var setup_title: Label
var setup_desc: Label
var setup_opts: Dictionary = {}
var setup_play_btn: Button
var menu_modes: Control       # он же в главном меню
const SKILL_NAMES := ["лёгкие", "обычные", "сложные"]
var garage_info: Label
var garage_tokens: Control     # жетоны в углу картинки с танком
var shop: Node
var garage: Node
var look_demo := false
var garage_rows: VBoxContainer
var over_label: Label
var rematch_btn: Button
var first_btn: Button
var continue_btn: Button
var over_wait: Label
var pause_finish_btn: Button
var _due_winner := -1          # хост: раунд сыгран, а карточки проигравшим ещё не предложены
var _round_tok := 0            # хост: растёт, когда матч остановлен или продолжен, — старые паузы не срабатывают
var lobby_back_btn: Button
var round_lobby_btn: Button
var pause_lobby_btn: Button
var relobby_mode := ""   # отладка: после матча вернуться в лобби и запустить этот режим
var _flash_id := 0


func _ready() -> void:
	rng.randomize()
	_setup_input()
	Sfx.apply_volumes()
	shop = ShopScript.new()
	shop.game = self
	add_child(shop)
	progress = ProgressScript.new()
	progress.name = "Progress"
	progress.game = self
	add_child(progress)
	diag = NetDiagScript.new()
	diag.name = "NetDiag"
	diag.game = self
	add_child(diag)
	arena = ArenaScript.new()
	arena.name = "ArenaMode"
	arena.game = self
	add_child(arena)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	_build_world()
	var pres := Timer.new()
	pres.wait_time = 3.0
	pres.autostart = true
	pres.timeout.connect(_update_presence)
	add_child(pres)
	Net.call_deferred("sync_achievements")
	tutorial = TutorialScript.new()
	tutorial.name = "Tutorial"
	tutorial.game = self
	add_child(tutorial)
	recap = RecapScript.new()
	recap.name = "Recap"
	recap.game = self
	add_child(recap)
	tour = TourScript.new()
	tour.name = "Tour"
	tour.game = self
	add_child(tour)
	race = RaceScript.new()
	race.name = "Race"
	race.game = self
	world.add_child(race)
	world.move_child(race, tank_layer.get_index())
	pad_nav = PadNavScript.new()
	pad_nav.name = "PadNav"
	pad_nav.game = self
	rules = RulesScript.new()
	rules.name = "Rules"
	rules.game = self
	add_child(rules)
	# поле и гора — на земле, под следами и минами; мяч — над ними, но под танками
	football = FootballScript.new()
	football.name = "Football"
	hill = HillScript.new()
	hill.name = "Hill"
	cannon = CannonScript.new()
	cannon.name = "Cannon"
	for sm in [football, hill, cannon]:
		sm.game = self
		sm.set_meta("keep", true)
		world.add_child(sm)
		world.move_child(sm, tracks.get_index())
	var ball: Node2D = BallScript.new()
	ball.name = "Ball"
	ball.football = football
	ball.visible = false
	ball.set_meta("keep", true)
	football.ball = ball
	world.add_child(ball)
	world.move_child(ball, tank_layer.get_index())
	_build_ui()
	add_child(pad_nav)
	host_wait = HostWait.new()
	host_wait.name = "HostWait"
	host_wait.game = self
	add_child(host_wait)
	pad_nav.device_changed.connect(func(_pad: bool) -> void: refresh_key_hints())
	pings = PingsScript.new()
	pings.name = "Pings"
	pings.game = self
	add_child(pings)
	emotes = EmotesScript.new()
	emotes.name = "Emotes"
	emotes.game = self
	add_child(emotes)
	rejoin = RejoinScript.new()
	rejoin.name = "Rejoin"
	rejoin.game = self
	add_child(rejoin)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	Net.status.connect(func(t: String) -> void:
		status_label.text = t
		lobby_status.text = t)
	Net.hosting_started.connect(_on_hosting_started)
	Net.invited.connect(_on_invited)
	if ControlsScript.touch:
		refresh_key_hints()
	_handle_cmdline()
	_show_menu("")
	invite = Invite.new()
	invite.name = "Invite"
	invite.game = self
	add_child(invite)


func _handle_cmdline() -> void:
	# Автотесты: --autotest (дуэль с ботом), --autotest-arena (арена с ботами),
	# --test-host=duel|arena:N (ждёт N игроков), --test-join=IP, --shot=путь.png:сек
	if Invite.plain_start():
		get_tree().create_timer(1.5).timeout.connect(func() -> void: updater.check())
	if Invite.plain_start():   # первый вход: сначала дизайн, потом обучение
		if not Profile.design_offered:
			get_tree().create_timer(0.4).timeout.connect(func() -> void:
				open_design(func() -> void:
					if not Profile.tutorial_done:
						_offer_tutorial()))
		elif not Profile.tutorial_done:
			get_tree().create_timer(0.6).timeout.connect(_offer_tutorial)
	start_cards = not Array(OS.get_cmdline_user_args()).any(func(a): return a.ends_with("-test") or a.contains("-test="))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soak"):
			# отладка: гоняем все режимы подряд и печатаем число нод/объектов/память между ними
			autotest = true
			autopilot = true
			Profile.persist = false
			Engine.time_scale = 4.0
			var cyc := int(a.substr(7)) if a.length() > 7 else 2
			for i in cyc:
				soak_list.append_array(["duel", "arena", "coop", "poly", "siege", "race", "football", "hill", "cannon", "salvo", "teams", "ffa", "rounds", "trek"])
			call_deferred("_soak_next")
			continue
		if a in ["--autotest", "--autotest-arena", "--autotest-coop", "--autotest-trek", "--autotest-teams", "--autotest-rounds", "--autotest-ffa", "--autotest-poly", "--autotest-siege", "--autotest-race", "--autotest-football", "--autotest-hill", "--autotest-cannon", "--autotest-tutorial", "--autotest-tour", "--autotest-roulette"]:
			autotest = true
			autopilot = true
			Profile.persist = false
			Engine.time_scale = 4.0
			match a:
				"--autotest-arena":
					arena.match_time = 60.0
					for la in OS.get_cmdline_user_args():
						if la.begins_with("--arena-len="):
							arena.match_time = float(la.substr(12))
					call_deferred("_start_bot_arena")
				"--autotest-rounds":
					arena.round_time = 30.0
					arena.rounds_mode = true
					for la in OS.get_cmdline_user_args():
						if la.begins_with("--lives="):
							arena.lives_per_round = int(la.substr(8))
					call_deferred("_start_bot_arena")
				"--autotest-coop": call_deferred("_start_bot_coop")
				"--autotest-trek": call_deferred("_start_bot_trek")
				"--autotest-siege":
					arena.match_time = 60.0
					call_deferred("_start_bot_siege")
				"--autotest-ffa": call_deferred("_start_bot_ffa")
				"--autotest-race": call_deferred("_start_bot_race")
				"--autotest-football": call_deferred("_start_bot_football")
				"--autotest-hill": call_deferred("_start_bot_hill")
				"--autotest-cannon": call_deferred("_start_bot_cannon")
				"--autotest-tour": tour.call_deferred("start_solo")
				"--autotest-roulette": tour.call_deferred("start_solo", true)
				"--autotest-tutorial": call_deferred("_start_tutorial")
				"--autotest-poly":
					arena.match_time = 150.0
					for la in OS.get_cmdline_user_args():
						if la.begins_with("--poly-len="):
							arena.match_time = float(la.substr(11))
						if la == "--poly-teams":
							arena.poly_teams = true
					call_deferred("_start_bot_poly")
				"--autotest-teams": call_deferred("_start_bot_teams")
				_: call_deferred("_start_bot_match")
		elif a.begins_with("--test-host"):
			autotest = true
			autopilot = true
			Profile.persist = false
			Engine.time_scale = 2.0
			var spec := a.substr(12) if a.length() > 12 else "duel:2"
			autostart_mode = spec.split(":")[0]
			autostart_players = int(spec.split(":")[1]) if spec.contains(":") else 2
			if Net.relay_test:
				Net.hosting_started.connect(func() -> void: print("[relay] код %s" % Net.room_code))
				call_deferred("join_room", "")
			else:
				call_deferred("_on_host_ip")
		elif a.begins_with("--host-sleep="):   # отладка: КОГДА:СКОЛЬКО — хост «свернул игру»; 3-е поле quiet — система не предупредила
			var hs := a.substr(13).split(":")
			get_tree().create_timer(float(hs[0]), true, false, true).timeout.connect(func() -> void:
				print("[wait] хост засыпает, фаза %d" % phase)
				if hs.size() < 3:
					host_wait.notification(NOTIFICATION_APPLICATION_PAUSED)
				OS.delay_msec(int(float(hs[1]) * 1000.0)))
		elif a == "--test-quick-host":
			autotest = true
			autopilot = true
			Profile.persist = false
			Engine.time_scale = 2.0
			call_deferred("_test_quick_host")
		elif a.begins_with("--test-join="):
			autotest = true
			autopilot = true
			Profile.persist = false
			Engine.time_scale = 2.0
			ip_edit.text = a.substr(12)
			call_deferred("_on_join_ip")
		elif a.begins_with("--time-scale="):
			# после --autotest*: 1 — точный расчёт физики (по умолчанию автотесты идут грубо, ×4)
			Engine.time_scale = float(a.substr(13))
		elif a == "--salvo":
			cannon_salvo = true
		elif a == "--cannon":
			Profile.persist = false   # отладка: сразу «Канонада» с ботами, управление у игрока
			call_deferred("_start_bot_cannon")
		elif a.begins_with("--cannon-test"):
			autotest = true
			Profile.persist = false
			var ct: Node = load("res://scripts/cannon_tests.gd").new()
			ct.game = self
			add_child(ct)
			ct.call_deferred("run", a.substr(14))
		elif a.begins_with("--human="):
			Profile.persist = false
			var hm: Node = load("res://scripts/human_player.gd").new()
			hm.game = self
			add_child(hm)
			hm.call_deferred("run", a.substr(8))
		elif a.begins_with("--monkey="):
			if not Array(OS.get_cmdline_user_args()).any(func(x): return str(x).begins_with("--test-")):
				Engine.time_scale = 2.0
			Profile.persist = false
			var mk: Node = load("res://scripts/monkey_tests.gd").new()
			mk.game = self
			add_child(mk)
			mk.call_deferred("run", a.substr(9))
		elif a.begins_with("--fake-version="):
			Profile.sent_version = a.substr(15)
		elif a.begins_with("--quit-after="):
			get_tree().create_timer(float(a.substr(13)), true, false, true).timeout.connect(func() -> void:
				print("[autotest] quitting (simulated leave)")
				get_tree().quit())
		elif a == "--gallery":
			# отладка: выстраивает классы и боссов возле игрока и ставит паузу (для скриншота)
			Profile.persist = false
			call_deferred("_start_bot_coop")
			get_tree().create_timer(9.0, true, false, true).timeout.connect(_gallery)
		elif a == "--boss-test" or a.begins_with("--boss-lab=") or a.begins_with("--boss-shots="):
			autotest = a == "--boss-test"
			Profile.persist = false
			Profile.hints_on = false
			var bt: Node = load("res://scripts/boss_tests.gd").new()
			bt.game = self
			add_child(bt)
			if autotest:
				bt.call_deferred("run")
			else:
				bt.call_deferred("lab" if a.begins_with("--boss-lab") else "shots", a.get_slice("=", 1))
		elif a.begins_with("--boss="):
			arena.debug_boss = a.substr(7)   # отладка: этот босс вместо случайного
			if arena.debug_start_wave == 0:
				arena.debug_start_wave = 5
		elif a.begins_with("--trek-act="):
			arena.trek.debug_act = int(a.substr(11))
		elif a.begins_with("--trek-event="):
			arena.trek.debug_event = a.substr(13)
		elif a.begins_with("--trek-danger="):
			Profile.stats["best_danger"] = 9
			Profile.rules["danger"]["trek"] = int(a.substr(14))
		elif a.begins_with("--trek-fight="):
			arena.trek.debug_fight = a.substr(13)
		elif a.begins_with("--coop-wave="):
			arena.debug_start_wave = int(a.substr(12))
		elif a.begins_with("--arena-time="):
			arena.match_time = float(a.substr(13))
			arena.round_time = float(a.substr(13))
		elif a == "--rounds":
			arena_format = 1
		elif a.begins_with("--lives="):
			arena_format = {1: 2, 3: 3, 5: 4}.get(int(a.substr(8)), 3)
		elif a.begins_with("--bots="):
			bot_setting = int(a.substr(7))
		elif a.begins_with("--skill="):
			bot_skill = int(a.substr(8))
		elif a.begins_with("--map="):
			custom_map = MapEditorScript.load_map(a.substr(6))
		elif a.begins_with("--layout="):
			# 0–4 обычные карты дуэли, 5 и дальше — живые
			debug_layouts = Array(a.substr(9).split(","))
		elif a.begins_with("--live-test") or a == "--live-net-test":
			autotest = true
			Profile.persist = false
			var lt: Node = load("res://scripts/live_tests.gd").new()
			lt.game = self
			add_child(lt)
			if a == "--live-net-test":
				lt.call_deferred("net")
			else:
				lt.call_deferred("run", a.substr(12))   # --live-test или --live-test=часть
		elif a == "--open-progress":
			get_tree().create_timer(0.3).timeout.connect(func() -> void: progress.open())
		elif a == "--open-settings":
			call_deferred("open_settings")
		elif a == "--hint=" or a.begins_with("--hint="):
			var hk := a.substr(7)
			get_tree().create_timer(0.5).timeout.connect(func() -> void:
				Profile.persist = false
				Profile.hints_seen.erase(hk)
				maybe_show_hint(hk))
		elif a == "--open-editor":
			call_deferred("_open_editor")
		elif a == "--editor-selftest":
			call_deferred("_open_editor")
			get_tree().create_timer(1.5).timeout.connect(_editor_selftest)
		elif a.begins_with("--balance"):
			autotest = true
			autopilot = true
			Profile.persist = false
			balance = preload("res://scripts/balance.gd").new()
			balance.game = self
			add_child(balance)
			var spec := a.substr(10).split(":") if a.length() > 10 else PackedStringArray(["40"])
			var only: Array = Array(spec[1].split(",")) if spec.size() > 1 else []
			call_deferred("_start_balance", int(spec[0]), only)
		elif a == "--poly-test" or a.begins_with("--poly-test="):
			autotest = true
			Profile.persist = false
			var pt: Node = load("res://scripts/poly_tests.gd").new()
			pt.game = self
			pt.dir = a.substr(12)
			add_child(pt)
			pt.call_deferred("run")
		elif a.begins_with("--class-lab="):
			autotest = true
			autopilot = true
			Profile.persist = false
			var clab: Node = load("res://scripts/class_lab.gd").new()
			clab.game = self
			add_child(clab)
			names = {1: "A"}
			profiles = {}
			var cl := a.substr(12).split(":")
			clab.call_deferred("start", int(cl[0]), int(cl[1]) if cl.size() > 1 else 3, Array(cl[2].split(",", false)) if cl.size() > 2 else [])
		elif a == "--poly-record":
			arena.record = load("res://scripts/poly_record.gd").new()
			arena.record.game = self
			add_child(arena.record)
		elif a.begins_with("--poly-lab"):
			autotest = true
			autopilot = true
			Profile.persist = false
			var plab: Node = preload("res://scripts/poly_lab.gd").new()
			plab.game = self
			add_child(plab)
			var ls := a.substr(11).split(":")
			names = {1: "A"}
			profiles = {}
			plab.call_deferred("start", maxi(2, int(ls[0])), Array(ls[1].split(",", false)) if ls.size() > 1 else [], int(ls[2]) if ls.size() > 2 else 45)
		elif a.begins_with("--show-pick"):
			var ids: Array = Array(a.substr(12).split(",")) if a.length() > 12 else ["twin", "syn_rail", "cls_hive"]
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				if "--football" in OS.get_cmdline_user_args():
					_start_bot_football()
				else:
					_start_bot_match()
				rpc_show_pick({1: ids}))
		elif a == "--spec-demo":
			# отладка: через 6 с наш танк «погибает» от ближайшего бота, а свой — ставит метки
			get_tree().create_timer(16.0).timeout.connect(func() -> void:
				var me := multiplayer.get_unique_id()
				var e: Node2D = get_enemy_tank(me, tanks[me].position)
				pings.rpc_ping("go", tanks[me].position + Vector2(380, -120), 0)
				if e == null:
					return
				pings.rpc_ping("enemy", e.position, e.peer_id)
				pings.rpc_ping("help", world_rect.position + Vector2(60, 60), 0)
				rpc_tank_died(me, e.peer_id))
		elif a == "--siege-solo":
			arena.siege_solo = true
		elif a == "--siege-click-test":
			siege_click_test = true
			autopilot = false
			if not Array(OS.get_cmdline_user_args()).any(func(x): return str(x).begins_with("--test-")):
				call_deferred("_start_bot_siege")
		elif a == "--siege-ui-test":
			# отладка: как живой игрок (без автопилота) жмём «Улучшить танк» и ставим турель кликом
			siege_ui_test = true
			autopilot = false
			Engine.time_scale = 2.0
			if not Array(OS.get_cmdline_user_args()).any(func(x): return str(x).begins_with("--test-")):
				call_deferred("_start_bot_siege")
		elif a == "--ping-test":
			var pt := Timer.new()
			pt.wait_time = 5.0
			pt.autostart = true
			add_child(pt)
			pt.timeout.connect(func() -> void:
				var me := multiplayer.get_unique_id()
				if tanks.has(me) and phase == Phase.FIGHT:
					pings._send("go", tanks[me].position, 0))
		elif a == "--radial-demo":
			get_tree().create_timer(5.0).timeout.connect(func() -> void:
				pings._press_screen = Vector2(640, 360)
				pings._press_t = 0.0
				pings._radial = true)
		elif a == "--diag":
			call_deferred("_diag_on")
		elif a == "--netlog":
			# отладка сети: реальное время, 10 раз в секунду печатает позиции всех танков с unix-временем
			call_deferred("_start_netlog")
		elif a == "--persist":
			Profile.set_deferred("persist", true)   # отладка: сохранять профиль и в автотесте
		elif a == "--rejoin-click":
			# отладка: нажать в меню «Вернуться в матч»
			autotest = true
			autopilot = true
			Engine.time_scale = 2.0
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				print("[rejoin] кнопка видна: %s" % rejoin_btn.visible)
				rejoin_btn.pressed.emit())
		elif a.begins_with("--rejoin-drop="):
			# отладка: через N с выйти в меню, не закрывая игру, и вернуться кнопкой
			get_tree().create_timer(float(a.substr(14)), true, false, true).timeout.connect(func() -> void:
				Net.leave()
				_show_menu("")
				get_tree().create_timer(2.0).timeout.connect(func() -> void: rejoin_btn.pressed.emit()))
		elif a.begins_with("--seed="):
			seed(int(a.substr(7)))   # отладка: с --fixed-fps бой ботов повторяется кадр в кадр
		elif a == "--perf" or a.begins_with("--perf="):
			var pl: Node = load("res://scripts/perf_log.gd").new()
			pl.game = self
			add_child(pl)
		elif a.begins_with("--invited="):
			# отладка: как приглашение Steam посреди матча с ботами или в открытом окне (--autotest… / --open-…), но по IP
			Profile.persist = false
			get_tree().create_timer(float(a.substr(10)), true, false, true).timeout.connect(func() -> void:
				Net.leave()
				Net.invited.emit()
				ip_edit.text = "127.0.0.1"
				_on_join_ip())
		elif a.begins_with("--auto-continue="):
			auto_continue = int(a.substr(16))
		elif a == "--rejoin-check":
			# отладка: 4 раза в секунду сводка матча (сравнить у хоста и у вернувшегося)
			var rt := Timer.new()
			rt.wait_time = 0.25
			rt.ignore_time_scale = true
			rt.autostart = true
			add_child(rt)
			rt.timeout.connect(func() -> void: print("[rc] %d %s" % [int(Time.get_unix_time_from_system() * 1000), JSON.stringify(rejoin.summary())]))
		elif a == "--netcheck":
			# отладка сети: раз в 3 с печатает, где этот экземпляр видит каждый танк
			var t := Timer.new()
			t.wait_time = 3.0
			t.ignore_time_scale = true
			t.autostart = true
			add_child(t)
			t.timeout.connect(func() -> void:
				var parts: Array = []
				for id in tanks:
					if int(id) > 0:
						parts.append("%d=(%d,%d)" % [id, int(tanks[id].position.x), int(tanks[id].position.y)])
				print("[netpos] me=%d props=%d %s" % [multiplayer.get_unique_id(), props.size(), " ".join(parts)]))
		elif a == "--cb":
			Profile.colorblind = true   # отладка: режим для дальтоников (не сохраняется)
			call_deferred("apply_graphics")
		elif a.begins_with("--ui-scale="):
			Profile.ui_scale = clampf(float(a.substr(11)), 0.8, 1.3)
			call_deferred("apply_graphics")
		elif a.begins_with("--race-kind="):
			race_kind = maxi(0, ["gp", "wins", "tt"].find(a.substr(12)))
		elif a.begins_with("--tt-track="):
			tt_track = int(a.substr(11))
		elif a.begins_with("--relobby="):
			relobby_mode = a.substr(10)
		elif a.begins_with("--menu-mock="):
			var mv := int(a.substr(12))
			call_deferred("_show_menu_mock", mv)
		elif a == "--poly-teams":
			arena.poly_teams = true
		elif a == "--god":
			debug_god = true
		elif a == "--ability-test":
			autotest = true
			debug_god = true
			Profile.persist = false
			call_deferred("_ability_test")
		elif a == "--poison-demo":
			# отладка: отравленный, горящий и замёрзший танки, своё и чужое облако (для скриншота)
			Profile.persist = false
			get_tree().create_timer(0.5).timeout.connect(_poison_demo)
		elif a in ["--cards-test", "--cards-demo"]:
			autotest = true
			Profile.persist = false
			var ct: Node = load("res://scripts/card_tests.gd").new()
			ct.game = self
			add_child(ct)
			ct.call_deferred("run" if a == "--cards-test" else "demo")
		elif a == "--touch-test" or a.begins_with("--touch-test="):
			var tt: Node = load("res://scripts/touch_tests.gd").new()
			tt.game = self
			tt.only = a.substr(13)
			tt.shots = OS.get_cmdline_user_args().has("--touch-shots")
			add_child(tt)
			tt.call_deferred("run")
		elif a == "--pad-test" or a.begins_with("--pad-test="):
			# проверка геймпада: все экраны и режимы проходятся только событиями геймпада
			Profile.persist = false
			var pt2: Node = load("res://scripts/pad_tests.gd").new()
			pt2.game = self
			pt2.only = a.substr(11)
			add_child(pt2)
			pt2.call_deferred("run")
		elif a.begins_with("--session-test="):
			autotest = a.contains("net=") or a.contains("watch=")   # без сети в меню нужен обычный выход
			autopilot = true
			Profile.persist = false
			var st: Node = load("res://scripts/session_tests.gd").new()
			st.game = self
			add_child(st)
			st.call_deferred("run", a.substr(15))
		elif a.begins_with("--probe"):
			var pr: Node = load("res://scripts/play_probe.gd").new()
			pr.game = self
			if a.length() > 8:
				pr.dir = a.substr(8).get_slice(":", 0)
				pr.step = float(a.substr(8).get_slice(":", 1))
			add_child(pr)
		elif a.begins_with("--burst="):   # замер: --burst=доля[:секунды], 99 — без предела; в журнал пишутся гибели и срезанный урон
			var bp := a.substr(8).split(":")
			burst_max = float(bp[0])
			burst_time = float(bp[1]) if bp.size() > 1 else BURST_TIME
			burst_log = true
		elif a == "--hud-test":
			# после смены режима на экране не остаётся ничего от прошлого
			Profile.persist = false
			var ht: Node = load("res://scripts/hud_tests.gd").new()
			ht.game = self
			add_child(ht)
			ht.call_deferred("run")
		elif a == "--trek-test" or a.begins_with("--trek-test="):
			Profile.persist = false
			var tt: Node = load("res://scripts/trek_tests.gd").new()
			tt.game = self
			tt.only = a.substr(12)
			add_child(tt)
			tt.call_deferred("run")
		elif a == "--limit-test" or a.begins_with("--limit-test="):
			# предел матча, «Продолжить» и «Закончить матч» во всех режимах
			Profile.persist = false
			var lt: Node = load("res://scripts/limit_tests.gd").new()
			lt.game = self
			lt.only = a.substr(13)
			add_child(lt)
			lt.call_deferred("run")
		elif a.begins_with("--pick-test"):
			var pk: Node = load("res://scripts/pick_tests.gd").new()
			pk.game = self
			pk.shots = a.ends_with("=shots")
			add_child(pk)
			pk.call_deferred("run")
		elif a == "--quest-test":
			autotest = true
			Profile.persist = false
			var qt: Node = load("res://scripts/quest_tests.gd").new()
			qt.game = self
			add_child(qt)
			qt.call_deferred("run")
		elif a.begins_with("--emote-test"):
			autotest = true
			Profile.persist = false
			var et: Node = load("res://scripts/emote_tests.gd").new()
			et.game = self
			add_child(et)
			et.call_deferred("run", a.substr(13))
		elif a == "--pad":
			call_deferred("_force_pad")   # отладка: вид «играют с геймпада» (для скриншотов)
		elif a in ["--bots-test", "--race-bots-test"]:
			autotest = true
			Profile.persist = false
			var bt: Node = load("res://scripts/bot_tests.gd" if a == "--bots-test" else "res://scripts/race_tests.gd").new()
			bt.game = self
			add_child(bt)
			bt.call_deferred("run")
		elif a == "--poison-test":
			autotest = true
			Profile.persist = false
			call_deferred("_poison_test")
		elif a == "--no-relay":
			# воспроизводит старый баг Steam: хост не пересылает пакеты между клиентами
			Net.api.base.server_relay = false
		elif a == "--show-pause":
			get_tree().create_timer(2.0, true, false, true).timeout.connect(func() -> void: _set_pause(true))
		elif a == "--cos-demo":
			Profile.persist = false
			Profile.skin = "tiger"
			Profile.cos.merge({"accent": "1c1f26", "emblem": "star", "rear": "pennant", "exhaust": "blue"}, true)
		elif a == "--score-open":
			scoreboard.pinned = true
		elif a.begins_with("--score-cards="):
			# отладка таблицы: раздать каждому по N случайных карточек (только для вида)
			var sc_n := int(a.get_slice("=", 1))
			get_tree().create_timer(3.0).timeout.connect(func() -> void:
				for id in recap.ids:
					for i in sc_n:
						cards_taken[id].append(Cards.CARDS[(absi(id) * 7 + i * 5) % Cards.CARDS.size()]["id"])
					recap.kills[id] = absi(id) % 9
					recap.dmg[id] = 137.0 * (absi(id) % 11))
		elif a == "--recap-demo":
			get_tree().create_timer(1.0, true, false, true).timeout.connect(func() -> void:
				recap.data = {"mode": "Дуэль", "hl": ["Больше всех урона: Ivan — 903", "Главный охотник: Ivan — 5 уничтожений", "Лучший выстрел: Бот — 45 урона по «Ivan»", "Серия: Ivan — 2 уничтожения подряд", "Коллекционер: Бот — 4 карточки"],
					"rows": [{"id": 1, "name": "Ivan", "dmg": 903, "kills": 5, "deaths": 2, "wins": 3, "cards": ["Ракета", "Рикошет", "Броня", "Шквал", "Прицел", "Вампир", "Цепь", "Огонь", "Щит"]},
						{"id": 2, "name": "Бот", "dmg": 512, "kills": 2, "deaths": 5, "wins": 2, "cards": ["Картечь", "Ускоритель", "Якорь", "Гравитация"]}]}
				show_recap())
		elif a == "--market-selftest":
			Profile.persist = false
			market._offline_test = "res://maps/catalog.json"
			get_tree().create_timer(0.8).timeout.connect(func() -> void:
				market.open()
				market._download(market._catalog[1])
				var m: Dictionary = MapEditorScript.load_map("Коридоры")
				var back: Dictionary = MarketScript.decode(MarketScript.encode(m))
				print(tr("[market] скачана: walls=%d, код туда-обратно совпал: %s, мусор → %s") % [m.get("walls", []).size(), JSON.stringify(back) == JSON.stringify(MarketScript.sanitize(m)), MarketScript.decode("RCFT1:abc")]))
		elif a.begins_with("--market-test="):
			market._offline_test = a.substr(14)
			get_tree().create_timer(0.8).timeout.connect(func() -> void: market.open())
		elif a == "--friends-demo":
			Profile.persist = false
			Profile.friends = {"Lexa": {"rt": 1064, "m": 41, "w": 22, "k": 310, "lv": 9, "together": 12, "beat": 5, "lost": 7}, "Dimon": {"rt": 968, "m": 18, "w": 6, "k": 95, "lv": 4, "together": 6, "beat": 4, "lost": 2}}
			get_tree().create_timer(0.8).timeout.connect(func() -> void: progress.open_friends())
		elif a == "--death-demo":
			Profile.persist = false
			call_deferred("_start_bot_match")
			get_tree().create_timer(6.5).timeout.connect(func() -> void:
				if tanks.has(BOT_ID) and tanks.has(1):
					tanks[BOT_ID].turret_angle = (tanks[1].position - tanks[BOT_ID].position).angle()
					host_damage(1, 999.0, BOT_ID))
		elif a == "--open-settings":
			get_tree().create_timer(0.8).timeout.connect(open_settings)
		elif a == "--bug-open":
			get_tree().create_timer(1.0).timeout.connect(func() -> void: bugreport.open())
		elif a == "--update-test":
			get_tree().create_timer(0.5).timeout.connect(func() -> void: updater.check(true))
			if OS.get_cmdline_user_args().has("--update-auto"):
				get_tree().create_timer(4.0).timeout.connect(func() -> void: updater._start_download())
		elif a == "--bug-test":
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				await bugreport.open()
				bugreport.make_report("тестовый отчёт\nвторая строка", true))
		elif a == "--start-tutorial":
			Profile.persist = false
			call_deferred("_start_tutorial")
		elif a == "--open-design":
			Profile.persist = false
			get_tree().create_timer(0.4).timeout.connect(open_design)
		elif a.begins_with("--open="):   # отладка: modes | friends | more | setup
			var what := a.substr(7)
			get_tree().create_timer(0.4).timeout.connect(func() -> void:
				if what == "setup":
					_open_mode_setup(home_mode())
				else:
					get(what + "_panel").visible = true)
		elif a == "--offer-tutorial":
			Profile.persist = false
			get_tree().create_timer(0.6).timeout.connect(_offer_tutorial)
		elif a == "--look-test":
			var lkt: Node = load("res://scripts/look_tests.gd").new()
			lkt.game = self
			add_child(lkt)
			lkt.call_deferred("run")
		elif a == "--look-demo":   # отладка: у всех танков, и у ботов, случайный вид
			look_demo = true
		elif a in ["--win-demo", "--over-demo"]:   # отладка: на третьей секунде боя первая команда выигрывает раунд или матч
			get_tree().create_timer(3.0, true, false, true).timeout.connect(func() -> void:
				wins[0] = 1
				if a == "--win-demo":
					rpc_round_result(0, wins)
				else:
					rpc_match_over(0))
		elif a.begins_with("--garage-tab="):
			garage.tab = clampi(int(a.substr(13)), 0, GarageScript.TABS.size() - 1)
		elif a == "--shop-test":
			var sht: Node = load("res://scripts/shop_tests.gd").new()
			sht.game = self
			add_child(sht)
			sht.call_deferred("run")
		elif a == "--open-shop" or a.begins_with("--open-shop="):   # отладка: магазин, можно сразу с деталью: --open-shop=pal/ufo
			shop.call_deferred("open", a.get_slice("=", 1) if "=" in a else "")
		elif a.begins_with("--tokens="):
			Profile.persist = false
			Profile.tokens = int(a.substr(9))
			refresh_shop_btn()
		elif a == "--open-garage":
			call_deferred("_show_garage")
		elif a == "--setup-click-test":
			# отладка: меню → карточка «Арена» → «Боты» дважды → «Играть с ботами» (настоящими кликами)
			Profile.persist = false
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				await _click_at(_vp_pos(home.btns["mode"]))
				await _click_at(_vp_pos(menu_modes.cards[8].get_child(0)))   # звёздочка «Футбола»
				print("[setup] star: favs=%s open=%s chips=%d" % [Profile.fav_modes, setup_panel.visible, menu_modes.chips.get_child_count()])
				await _click_at(_vp_pos(menu_modes.roulette_btn))
				print("[setup] roulette: open=%s title=%s" % [tour._setup.visible, tour._setup_title.text])
				tour._setup.visible = false
				await _click_at(_vp_pos(menu_modes.chips.get_child(0)))
				await _click_at(_vp_pos(home.btns["tune"]))
				await _click_at(_vp_pos(setup_fav_btn))
				print("[setup] fav from window: %s" % Profile.fav_modes.has(setup_mode))
				setup_panel.visible = false
				await _click_at(_vp_pos(home.btns["mode"]))
				await _click_at(_vp_pos(menu_modes.cards[1]))
				await _click_at(_vp_pos(home.btns["tune"]))
				await get_tree().create_timer(0.3).timeout
				print("[setup] open=%s mode=%d" % [setup_panel.visible, setup_mode])
				await _click_at(_vp_pos(setup_opts["btns"]["bots"]))
				await _click_at(_vp_pos(setup_opts["btns"]["bots"]))
				print("[setup] bots=%d text=%s" % [bot_setting, setup_opts["btns"]["bots"].text])
				await _click_at(_vp_pos(setup_play_btn))
				await get_tree().create_timer(2.0).timeout
				print("[setup] mode=%s arena.mode=%s tanks=%d menu=%s" % [mode, arena.kind if "kind" in arena else "?", tanks.size(), menu_panel.visible])
				get_tree().quit())
		elif a == "--menu-test":
			call_deferred("_run_menu_test")
		elif a.begins_with("--favs="):
			# отладка: любимые режимы, например --favs=0,8,10 (в профиль не пишется)
			Profile.persist = false
			Profile.fav_modes = ModeMenuScript.clean(Array(a.substr(7).split(",", false)).map(func(x): return int(x)), MENU_MODES.size())
			call_deferred("refresh_mode_menus")
		elif a.begins_with("--open-setup="):
			call_deferred("_open_mode_setup", int(a.substr(13)))
		elif a.begins_with("--lobby-mode="):
			lobby_mode = int(a.substr(13))
			call_deferred("_refresh_settings")
		elif a.begins_with("--rules="):
			# отладка: --rules=предел:здоровье:карточка,карточка (для всех режимов, в профиль не пишется)
			Profile.persist = false
			var rp := a.substr(8).split(":")
			for g in RulesScript.GROUPS:
				for key in RulesScript.LIMITS:
					Profile.rules[key][g] = int(rp[0])
				Profile.rules["hp"][g] = int(rp[1])
			Profile.rules["off"] = RulesScript.clean_off(Array(rp[2].split(","))) if rp.size() > 2 else []
			call_deferred("_refresh_settings")
		elif a.begins_with("--tour="):
			# отладка: --tour=режимы:матчей:участников, например --tour=8,9:3:4 (номера MENU_MODES)
			tour.debug_cfg(a.substr(7))
		elif a.begins_with("--roulette="):
			tour.debug_cfg(a.substr(11), true)
		elif a.begins_with("--tour-spin="):
			tour.debug_spin = float(a.substr(12))
		elif a == "--roulette-setup":
			get_tree().create_timer(0.8).timeout.connect(func() -> void: tour.open_setup(true, true))
		elif a.begins_with("--roulette-demo"):
			# отладка: рулетка с придуманным счётом, встаёт на режиме N (--roulette-demo=8)
			Profile.persist = false
			get_tree().create_timer(0.8).timeout.connect(func() -> void: tour.demo_spin(int(a.get_slice("=", 1)) if a.contains("=") else 8))
		elif a.begins_with("--tour-pause="):
			tour.debug_pause = float(a.substr(13))
		elif a == "--tour-setup" or a == "--tour-setup-lobby":
			get_tree().create_timer(0.8).timeout.connect(func() -> void: tour.open_setup(a == "--tour-setup"))
		elif a.begins_with("--tour-demo"):
			# отладка: таблица турнира с придуманными очками (--tour-demo=final — итог)
			Profile.persist = false
			get_tree().create_timer(0.8).timeout.connect(func() -> void: tour.demo(a.ends_with("final")))
		elif a == "--tour-test":
			autotest = true
			Profile.persist = false
			tour.call_deferred("self_test")
		elif a == "--rules-test":
			autotest = true
			Profile.persist = false
			call_deferred("add_child", load("res://scripts/rules_tests.gd").new())
		elif a == "--rules-click-test":
			# отладка: лобби → победы, здоровье, карточки настоящими кликами → старт дуэли (нужен --test-host=duel:9 и гость)
			Profile.persist = false
			get_tree().create_timer(4.0).timeout.connect(_rules_click_test)
		elif a.begins_with("--open-rules="):
			Profile.persist = false
			var rm := int(a.substr(13))
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				rules._show_cards(RulesScript.group_of(rm), Profile.rules["off"], false))
		elif a.begins_with("--win="):
			# отладка: размер окна для скриншотов на разных разрешениях
			var wh := a.substr(6).split("x")
			get_window().call_deferred("set_size", Vector2i(int(wh[0]), int(wh[1])))
		elif a == "--lite":
			Art.lite = true
		elif a.begins_with("--land="):
			debug_land = int(a.substr(7))
		elif a.begins_with("--shots="):
			_shots(a.substr(8).get_slice(":", 0), a.get_slice(":", 1).split_floats(","))
		elif a.begins_with("--shot="):
			var parts := a.substr(7).split(":")
			var delay := float(parts[1]) if parts.size() > 1 else 3.0
			get_tree().create_timer(delay, true, false, true).timeout.connect(func() -> void:
				get_viewport().get_texture().get_image().save_png(parts[0])
				if OS.get_cmdline_user_args().has("--shot-quit"):
					get_tree().quit())


## Отладка: --shots=папка/имя:2.5,4,7 — несколько кадров одного боя, потом выход. Между снимками картинка не рисуется:
## игра идёт быстрее в разы. Нужен --fixed-fps 60, а вместе с --seed=N один и тот же бой можно снять в разных стилях.
func _shots(prefix: String, times: PackedFloat64Array) -> void:
	var frame := 0
	for i in times.size():
		var at := int(times[i] * 60.0)
		RenderingServer.render_loop_enabled = false
		while frame < at:
			await get_tree().process_frame
			frame += 1
			if frame == at - 4:
				RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [prefix, i])
	get_tree().quit()


func _setup_input() -> void:
	ControlsScript.setup()  # клавиатура, мышь, геймпад и переназначенные клавиши из профиля


func my_name() -> String:
	return Profile.nickname


func _rules_click_test() -> void:
	var b: Dictionary = lobby_opts["rules"]["btns"]
	await _click_at(_vp_pos(b["wins"]))
	await _click_at(_vp_pos(b["hp"]))
	await _click_at(_vp_pos(b["cards"]))
	await get_tree().create_timer(0.3).timeout
	var chips: Dictionary = rules._section_ui["gun"]["chips"]
	for id in ["twin", "heavy", "mag", "heavy"]:
		await _click_at(_vp_pos(chips[id]))
	print("[rules-click] ", Profile.rules)
	await get_tree().create_timer(1.0).timeout
	rules.close()
	await _click_at(_vp_pos(lobby_start_btn))


## Сколько карточек предлагают на выбор (правило хоста; в «Гонках» и «Канонаде» — 3: колода маленькая).
func pick_count() -> int:
	return rules.lim("picks", 3)


func card_pool_for(id: int) -> Array:
	return profiles.get(id, {}).get("cards", [])


func class_pool_for(id: int) -> Array:
	var p: Array = profiles.get(id, {}).get("classes", [])
	return Cards.enabled(p if not p.is_empty() else Cards.class_ids())  # пусто — хост выключил все классы


func is_bot(id: int) -> bool:
	return id < 0


## Танком управляет хост: бот или игрок, который вышел посреди матча.
func ai_driven(id: int) -> bool:
	return id < 0 or takeover.has(id)


# ---------- Мир ----------

func _build_world() -> void:
	world = Node2D.new()
	world.name = "World"
	add_child(world)
	live = LiveMapScript.new()
	live.name = "LiveMap"
	live.game = self
	world.add_child(live)
	wall_layer = Node2D.new()
	wall_layer.name = "Walls"
	world.add_child(wall_layer)
	tracks = TracksScript.new()
	tracks.name = "Tracks"
	tracks.game = self
	world.add_child(tracks)
	cloud_layer = Node2D.new()
	cloud_layer.name = "Clouds"
	world.add_child(cloud_layer)
	prop_layer = Node2D.new()
	prop_layer.name = "Props"
	world.add_child(prop_layer)
	zone = ZoneScript.new()
	zone.name = "RoundZone"
	zone.game = self
	zone.set_meta("keep", true)
	world.add_child(zone)
	live.mover_layer = Node2D.new()
	live.mover_layer.name = "Movers"
	live.mover_layer.draw.connect(func() -> void: live.draw_movers(live.mover_layer, live.clock))
	world.add_child(live.mover_layer)
	tank_layer = Node2D.new()
	tank_layer.name = "Tanks"
	world.add_child(tank_layer)
	bullet_layer = Node2D.new()
	bullet_layer.name = "Bullets"
	world.add_child(bullet_layer)
	fx_layer = Node2D.new()
	fx_layer.name = "Fx"
	world.add_child(fx_layer)
	set_world(DUEL_RECT, LAYOUTS[0]["walls"])


var debug_land := 0   # --land=1|2: начать с другой земли


func _draw() -> void:
	draw_rect(world_rect.grow(2000), Art.ink if Art.pop else Color("0c0e13") if Art.style != "neon" else Color("0a0a20"))
	if Art.enabled():
		var no: int = maxi(0, (arena.round_no if mode == "arena" else round_num) - 1) + debug_land   # каждый раунд — другая земля
		Art.draw_ground(self, world_rect, posmod(no, 3), hash(world_rect.size) + no * 7919)
		return
	draw_rect(world_rect, Color("161a22"))
	var grid := Color(1, 1, 1, 0.04)
	for x in range(int(world_rect.position.x), int(world_rect.end.x) + 1, 40):
		draw_line(Vector2(x, world_rect.position.y), Vector2(x, world_rect.end.y), grid)
	for y in range(int(world_rect.position.y), int(world_rect.end.y) + 1, 40):
		draw_line(Vector2(world_rect.position.x, y), Vector2(world_rect.end.x, y), grid)


## Растёт при каждой очистке мира (новый режим, рематч, выход в меню).
## Отложенные продолжения (await) сверяют его, чтобы не сработать в чужом матче.
var world_gen := 0


func _clear_world() -> void:
	world_gen += 1
	live.clear()
	zone.stop()
	for c in world.get_children():
		if c not in [wall_layer, tank_layer, bullet_layer, fx_layer, cloud_layer, tracks, prop_layer, race, live, live.mover_layer] and not c.has_meta("keep"):
			world.remove_child(c)
			c.queue_free()
	props.clear()
	clouds.clear()
	bombs.clear()
	temp_walls.clear()
	for layer in [wall_layer, tank_layer, bullet_layer, fx_layer, cloud_layer, prop_layer]:
		for c in layer.get_children():
			layer.remove_child(c)
			c.queue_free()
	tanks.clear()
	tracks.segs.clear()


const BRICK_BASE := 10000


## Режет стену на блоки ~40 пикс и ставит их как разрушаемые объекты. Возвращает следующий id.
func _add_brick_wall(r: Rect2, bid: int) -> int:
	var horiz := r.size.x >= r.size.y
	var long := r.size.x if horiz else r.size.y
	var thick := r.size.y if horiz else r.size.x
	var step := maxf(36.0, minf(60.0, thick * 1.2))
	var n := maxi(1, int(round(long / step)))
	var seg := long / n
	var rows := maxi(1, int(round(thick / 60.0)))   # толстые стены — в несколько рядов
	var rh := thick / rows
	for i in n:
		for j in rows:
			var cell := Rect2(r.position + (Vector2(i * seg, j * rh) if horiz else Vector2(j * rh, i * seg)),
				Vector2(seg, rh) if horiz else Vector2(rh, seg))
			bid += 1
			var pr: StaticBody2D = PropScript.new()
			pr.setup_brick(self, bid, cell)
			prop_layer.add_child(pr)
			props[bid] = pr
	return bid


func _add_wall(r: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = r.get_center()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	cs.shape = shape
	body.add_child(cs)
	if Art.enabled():
		var w := Art.make_wall(r)
		w.position = -r.size / 2
		body.add_child(w)
		wall_layer.add_child(body)
		return
	var vis := ColorRect.new()
	vis.color = WALL_COLOR
	vis.position = -r.size / 2
	vis.size = r.size
	vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(vis)
	var edge := ColorRect.new()
	edge.color = Color(1, 1, 1, 0.06)
	edge.position = -r.size / 2
	edge.size = Vector2(r.size.x, 3)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(edge)
	wall_layer.add_child(body)


## Строит рамку мира и стены. Камера: в дуэли стоит по центру, на арене следует за танком.
func set_world(rect: Rect2, inner_walls: Array) -> void:
	live.clear()
	for c in wall_layer.get_children():
		wall_layer.remove_child(c)
		c.queue_free()
	world_rect = rect
	var w := rect.size.x
	var h := rect.size.y
	_add_wall(Rect2(0, 0, w, WALL))
	_add_wall(Rect2(0, h - WALL, w, WALL))
	_add_wall(Rect2(0, 0, WALL, h))
	_add_wall(Rect2(w - WALL, 0, WALL, h))
	# внутренние стены — из разрушаемых блоков (снаряды и взрывы пробивают проходы)
	for pid in props.keys():
		if pid >= BRICK_BASE:
			var old: Node = props[pid]
			props.erase(pid)
			if is_instance_valid(old):
				prop_layer.remove_child(old)
				old.queue_free()
	var bid := BRICK_BASE
	for r in inner_walls:
		bid = _add_brick_wall(r, bid)
	camera.position = rect.get_center()
	camera.limit_left = int(rect.position.x)
	camera.limit_top = int(rect.position.y)
	camera.limit_right = int(rect.end.x)
	camera.limit_bottom = int(rect.end.y)
	camera.position_smoothing_enabled = false
	camera.zoom = Vector2.ONE
	queue_redraw()


## Ближайший живой чужой танк.
## Расставляет ящики и бочки одинаково у всех игроков (по общему seed).
func spawn_props(seed: int, boxes: int, barrels: int, area: Rect2, walls: Array, avoid: Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var placed: Array = []
	var id := 0
	for i in boxes + barrels:
		var kind := "box" if i < boxes else "barrel"
		for attempt in 30:
			var p := Vector2(r.randf_range(area.position.x, area.end.x), r.randf_range(area.position.y, area.end.y))
			var ok := true
			for w in walls:
				if w.grow(34).has_point(p):
					ok = false
					break
			for a in avoid + placed:
				if p.distance_to(a) < (130.0 if a in avoid else 46.0):
					ok = false
					break
			if ok:
				id += 1
				var pr: StaticBody2D = PropScript.new()
				pr.setup(self, id, kind, p, r.randf() * TAU if kind == "box" else 0.0)
				prop_layer.add_child(pr)
				props[id] = pr
				placed.append(p)
				break


func _place_map_props(cmap: Dictionary) -> void:
	var id := 0
	for kind in ["boxes", "barrels"]:
		for p in cmap.get(kind, []):
			id += 1
			var pr: StaticBody2D = PropScript.new()
			pr.setup(self, id, "box" if kind == "boxes" else "barrel", Vector2(p[0], p[1]), 0.0)
			prop_layer.add_child(pr)
			props[id] = pr


func host_damage_prop(id: int, dmg: float, attacker: int) -> void:
	if not props.has(id):
		return
	if mode == "arena" and arena.submode == "siege" and arena.siege.friendly_prop(id, attacker):
		return  # свои стены своими снарядами не ломаются
	var pr: Node2D = props[id]
	var hp: float = pr.hp - dmg
	if hp <= 0.0:
		rpc_prop_destroyed.rpc(id, attacker)
	else:
		rpc_prop_hp.rpc(id, hp)


@rpc("authority", "call_local", "reliable")
func rpc_prop_hp(id: int, hp: float) -> void:
	if props.has(id):
		props[id].set_hp(hp)


func add_shape(id: int, kind: String, pos: Vector2) -> void:
	if props.has(id) or not arena.poly.SHAPES.has(kind):
		return
	var pr: StaticBody2D = PropScript.new()
	pr.setup_shape(self, id, kind, pos, arena.poly.SHAPES[kind])
	prop_layer.add_child(pr)
	props[id] = pr


@rpc("authority", "call_local", "reliable")
func rpc_prop_destroyed(id: int, attacker: int) -> void:
	if not props.has(id):
		return
	var pr: Node2D = props[id]
	props.erase(id)
	if mode == "arena" and arena.submode == "siege" and arena.siege.is_struct(id):
		if multiplayer.is_server():
			arena.siege.host_prop_destroyed(id, attacker)
		arena.siege.local_prop_gone(id)
	var pos: Vector2 = pr.position
	var barrel: bool = pr.kind == "barrel"
	pr.queue_free()
	if pr.is_shape():
		spawn_fx(pos, pr.shape_r * 1.3, pr.shape_col, 0.3, true)
		spawn_fx(pos, pr.shape_r * 1.8, Color.WHITE, 0.25, false)
		Sfx.play("pickup", pos, -4.0)
		var xpv: int = int(arena.poly.SHAPES[pr.kind][1])
		if attacker == multiplayer.get_unique_id():
			progress.event("shape")
			float_text(pos, "+%d" % xpv, pr.shape_col.lightened(0.3))
		if multiplayer.is_server() and mode == "arena" and arena.submode == "poly":
			arena.poly.host_shape_destroyed(pr.kind, attacker)
		return
	if barrel:
		spawn_fx(pos, BARREL_RADIUS, Color("ff7a2a"), 0.45, true)
		spawn_fx(pos, BARREL_RADIUS * 1.3, Color.WHITE, 0.3, false)
		Sfx.play("boom", pos, 3.0)
		shake(10.0, pos)
		if multiplayer.is_server():
			# цепная реакция: взрыв задевает танки и соседние ящики/бочки
			host_explosion(pos, attacker, BARREL_DMG, BARREL_RADIUS, -1, true)
	elif pr.kind in ["brick", "wall"]:
		temp_walls.erase(id)
		spawn_fx(pos, 34.0, Color("9a9a9a"), 0.4, true)
		spawn_fx(pos, 22.0, Color("5a5a5a"), 0.5, true)
		Sfx.play("hit", pos, 0.0)
		shake(3.0, pos)
	else:
		spawn_fx(pos, 30.0, Color("8a5a2b"), 0.3, true)
		Sfx.play("hit", pos, -2.0)


func get_enemy_tank(my_id: int, from: Vector2 = Vector2.INF) -> Node2D:
	var best: Node2D = null
	var bd := INF
	for id in tanks:
		var t: Node2D = tanks[id]
		if id == my_id or t.dead or same_team(id, my_id) or t.protect_left > 0.0:
			continue  # только что появившихся не трогаем
		if arena.boss.untouchable(id):
			continue  # босс под землёй или под щитом: целиться в него без толку
		var d := 0.0 if from == Vector2.INF else from.distance_squared_to(t.position)
		if d < bd:
			bd = d
			best = t
	return best


func ai_point_of_interest(from: Vector2, my_id: int) -> Variant:
	if mode == "duel" and zone.outside(from, 0.75):
		return zone.center
	if hill.on:
		return hill.ai_goal(from)
	if mode == "arena":
		if arena.zone_active and from.distance_to(arena.zone_center) > arena.zone_radius() * 0.8:
			return arena.zone_center  # уходим из-под сужающейся зоны
		if arena.submode == "siege":
			return arena.siege.ai_goal(from, my_id)
		if arena.submode == "poly":
			var e2 := get_enemy_tank(my_id, from)
			if e2 and from.distance_to(e2.position) < maxf(520.0, arena.poly.ai_distance(my_id) + 120.0) and tanks.has(my_id):
				return arena.poly.ai_fight_goal(tanks[my_id], e2, 1.0 if fmod(arena.played + absf(my_id) * 1.7, 5.0) < 2.5 else -1.0)
			var sh: Node2D = arena.poly.nearest_shape(from)
			if sh:
				return sh.position + (from - sh.position).normalized() * (0.0 if float(stats[my_id].get("ram_dmg", 0.0)) >= 40.0 else 200.0)
			return null
		if arena.pve():
			var help: Variant = arena.trek.ai_goal(from, my_id)
			if help != null:
				return help
			var e := get_enemy_tank(my_id, from)
			if e:
				var side: Variant = arena.boss.ai_spot(e, from)
				if side != null:
					return side
				# держим дистанцию: подъезжаем, но не вплотную
				return e.position + (from - e.position).normalized() * 220.0
			return null
		return arena.nearest_orb(from)
	return null


## «Штурм»: биты слоёв стен чужой команды (свои стены не мешают ни ехать, ни стрелять).
func enemy_wall_bits(id: int) -> int:
	if mode != "arena" or arena.submode != "siege" or not teams.has(id):
		return 0
	var bits := 0
	var mine := int(teams[id])
	for t in arena.siege.BASES.size():
		if t != mine:
			bits |= 16 << t
	return bits


func can_boost(id: int) -> bool:
	return mode == "arena" and arena.active and arena.submode != "poly" and int(arena.xp.get(id, 0)) > 0


func can_act() -> bool:
	return phase == Phase.FIGHT


## Своя вспышка (flash) или свой взрыв (boom) танка из гаража.
func _spawn_look_fx(id: int, key: String, pos: Vector2, angle := 0.0) -> void:
	if Profile.fx_low or not tanks.has(id):
		return
	var t: Node2D = tanks[id]
	var kind := str(t.cos.get(key, "std"))
	if kind == "std":
		return
	var fx: Node2D = LookFxScript.new()
	fx.position = pos
	fx.start(kind, t.color, key == "boom", angle, t.size_k)
	fx_layer.add_child(fx)


## Победители раунда празднуют так, как выбрали в гараже (только картинка).
func celebrate(ids: Array) -> void:
	for id in ids:
		if not tanks.has(id) or tanks[id].dead:
			continue
		var t: Node2D = tanks[id]
		var kind := str(t.cos.get("win", "std"))
		if kind == "std" or is_instance_valid(t.win_fx):
			continue
		var fx: Node2D = LookWinScript.new()
		fx.start(kind, t.color, t.size_k)
		fx.z_index = 5
		fx.tank = t
		fx.position = t.position
		fx_layer.add_child(fx)
		t.win_fx = fx


func spawn_fx(pos: Vector2, radius: float, color: Color, duration: float, filled: bool) -> void:
	if Profile.fx_low and radius < 20.0 and duration < 0.3:
		return  # упрощённые эффекты: без мелких вспышек
	var fx: Node2D = FxScript.new()
	fx.position = pos
	fx.radius = radius
	fx.color = color
	fx.duration = duration
	fx.filled = filled
	if filled:
		# в спрайтовом стиле: крупное — взрыв, мелкое — искры
		if radius >= 25.0:
			fx.anim = "fx_explosion"
			fx.anim_k = radius * 1.7 / 64.0
			fx.duration = maxf(duration, 0.5)
			fx.radius = radius
			tracks.scorch(pos, radius)
		else:
			fx.anim = "fx_spark"
			fx.anim_k = radius * 2.5 / 24.0
		fx.rot = randf() * TAU
	fx_layer.add_child(fx)


## Тряска экрана: сила 0..20, затухает сама.
func shake(amount: float, at: Variant = null) -> void:
	if not Profile.shake_on:
		return
	if at != null:
		var d: float = camera.get_screen_center_position().distance_to(at)
		amount *= clampf(1.0 - d / 900.0, 0.0, 1.0)
	shake_amount = minf(20.0, maxf(shake_amount, amount))


func float_text(pos: Vector2, text: String, color: Color) -> void:
	var f: Node2D = FxTextScript.new()
	f.position = pos + Vector2(randf_range(-10, 10), -30)
	f.text = text
	f.color = color
	fx_layer.add_child(f)


## Сброс всех эффектов, которые хост ведёт для танка (горение, счётчики щита/регена) —
## при гибели, возрождении и в новом раунде, чтобы ничего не «переезжало» в новую жизнь.
func clear_effects(id: int) -> void:
	_burns.erase(id)
	_poisons.erase(id)
	_regen_acc.erase(id)
	_shield_timers.erase(id)
	_last_hit.erase(id)
	_burst.erase(id)
	if tanks.has(id) and is_instance_valid(tanks[id]):
		var t: Node2D = tanks[id]
		t.burn_left = 0.0
		t.set_poison(0.0, 0.0)
		t.slow_left = 0.0
		t.push = Vector2.ZERO
		t.overdrive_left = 0.0
		t.block_left = 0.0
		t.reflect_left = 0.0
		t.charge = 0.0
		t.run_t = 0.0
		t.adren_left = 0.0


func spawn_tank(id: int, pos: Vector2, rot: float) -> void:
	if id == multiplayer.get_unique_id():
		killer_id = 0
	_burns.erase(id)
	_poisons.erase(id)
	_regen_acc.erase(id)
	_shield_timers.erase(id)
	_last_hit.erase(id)
	_burst.erase(id)
	var t: CharacterBody2D = CannonTankScript.new() if cannon.on and mode == "duel" else TankScript.new()
	var ai: bool = (ai_driven(id) and multiplayer.is_server()) or (autopilot and id == multiplayer.get_unique_id())
	t.setup(self, id, team_color(id), stats[id], pos, rot, ai)
	t.marker = team_marker(id)
	t.display_name = names.get(id, "") if (mode == "arena" or players.size() > 2 or not is_bot(id)) else ""
	t.skin = profiles.get(id, {}).get("skin", "plain")
	t.cos = profiles.get(id, {}).get("cos", {})
	if look_demo:
		var rl: Dictionary = LookScript.random_look()
		t.skin = rl["skin"]
		t.cos = rl["cos"]
	tank_layer.add_child(t)
	tanks[id] = t


## Убирает с экрана всё, что осталось от прошлого режима: своя панель режима обновляется,
## только пока он идёт, поэтому новый режим должен спрятать её сам. Новая панель → добавить сюда.
func reset_mode_hud() -> void:
	arena.siege.stop()
	refresh_siege_panel()
	_refresh_poly_panel()
	for l in [center_label, death_label, offer_hint, score_label, level_label]:
		l.text = ""


## Общая подготовка к матчу любого режима (вызывается у всех).
func begin_mode(p_mode: String, p_players: Array, p_names: Dictionary) -> void:
	mode = p_mode
	race.on = false
	football.stop()
	hill.stop()
	cannon.stop()
	Cards.arena_cards = false
	Cards.race_cards = false
	Cards.football = false
	Cards.cannon_cards = false
	_burns.clear()
	_poisons.clear()
	_shield_timers.clear()
	players = p_players.duplicate()  # копия: постройки/враги дописываются в players, а исходный список хост переиспользует
	recap.reset(players)
	rejoin.remember()
	teams = {}
	pending_picks = {}
	for k in p_names:
		names[k] = p_names[k]
	stats = {}
	cards_taken = {}
	wins = {}
	for id in players:
		stats[id] = Cards.base_stats()
		cards_taken[id] = []
		wins[id] = 0
	round_num = 0
	arena.stop()
	_clear_world()
	close_windows()
	menu_panel.visible = false
	lobby_panel.visible = false
	over_panel.visible = false
	first_btn.visible = false
	recap_panel.visible = false
	tour.hide_panel()
	close_card_screen()
	hide_round_panel()
	arena_tab_open = false
	reset_mode_hud()
	hud.visible = true
	var is_arena := mode == "arena"
	call_deferred("play_mode_music")   # флаги режима (гонки, футбол…) ставятся сразу после begin_mode
	board_label.visible = is_arena
	board_label.text = ""
	_board_text = ""
	_board_wait = BOARD_EVERY   # первый кадр раунда и так самый тяжёлый
	minimap.visible = is_arena
	level_label.visible = is_arena
	offer_row.visible = is_arena
	cards_left.visible = not is_arena
	cards_right.visible = not is_arena
	cards_left.text = ""    # иначе в заезде на время висит счёт прошлого режима
	cards_right.text = ""


func start_countdown(t: float) -> void:
	phase = Phase.COUNTDOWN
	_clear_mines()
	_clear_clouds()
	_clear_bombs()
	_clear_temp_walls()
	countdown = t


## Есть ли под этим прямоугольником экрана живой танк (свой — или любой, кого игрок должен видеть).
func tank_under(r: Rect2) -> bool:
	var ct := get_viewport().get_canvas_transform()
	for id in tanks:
		var t: Node2D = tanks[id]
		if is_instance_valid(t) and t.visible and not t.dead and r.has_point(ct * t.position):
			return true
	return false


## Панели по углам бледнеют, пока под ними танк: у края карты камера упирается, и он заезжает прямо под них.
func _fade_hud(delta: float) -> void:
	for c in [poly_panel, minimap, board_label, cards_left, cards_right, hint_panel]:
		if is_instance_valid(c) and c.visible:
			var hid: bool = not cannon.on and phase in [Phase.COUNTDOWN, Phase.FIGHT] and not (c == hint_panel and phase == Phase.COUNTDOWN) and tank_under(c.get_global_rect().grow(6.0))
			c.modulate.a = move_toward(c.modulate.a, 0.3 if hid else 1.0, delta * 5.0)


## «Сочная» дороже для слабой видеокарты. Если в бою шесть секунд подряд кадров заметно меньше нужного,
## земля и стены до выхода из игры рисуются проще — со следующего раунда, чтобы картинка не менялась посреди боя.
var _slow := 0.0

func _watch_speed(delta: float) -> void:
	if Art.lite or not Art.pop or not Profile.fx_low or phase != Phase.FIGHT or not get_window().has_focus():
		_slow = 0.0
		return
	var want := 60.0 if Profile.fps_cap <= 0 else minf(60.0, Profile.fps_cap)
	_slow = _slow + delta if Engine.get_frames_per_second() < want * 0.75 else 0.0
	Art.lite = _slow > 6.0


func _process(delta: float) -> void:
	_fade_hud(delta)
	_watch_speed(delta)
	_tick_room(delta)
	if fps_label and fps_label.visible:
		fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	shake_amount = maxf(0.0, shake_amount - delta * 30.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amount
	hurt_overlay.color.a = maxf(0.0, hurt_overlay.color.a - delta * 1.5)
	Sfx.listener_pos = camera.get_screen_center_position()
	var vsz := get_viewport().get_visible_rect().size / camera.zoom
	view = Rect2(Sfx.listener_pos - vsz / 2.0, vsz).grow(160.0)
	if pause_open and phase in [Phase.MATCH_OVER, Phase.MENU, Phase.WAITING]:
		_set_pause(false)
	_place_messages()
	if phase == Phase.COUNTDOWN and _reading_hint():
		center_label.text = ""
		hint_panel.get_meta("btn").text = "Понятно, в бой! (B)" if ControlsScript.pad else "Понятно, в бой!"
	elif phase == Phase.COUNTDOWN:
		countdown -= delta
		if countdown <= 0.0:
			phase = Phase.FIGHT
			flash_text("В БОЙ!")
			Sfx.play("round_start", null, -4.0)
		else:
			var head := "Арена" if mode == "arena" else tr("Раунд %d") % round_no()
			if mode == "duel" and not fights.is_empty():
				head += tr(" · бой %d") % (1 + int(fights.values().reduce(func(a, b): return a + b, 0)))
			if mode == "arena" and arena.submode == "trek":
				head = arena.trek.fight_title() + "\n" + arena.trek.fight_hint()
			if mode == "arena" and arena.submode == "siege":
				head = tr("Раунд %d") % arena.siege.round_no
			center_label.text = "%s\n%d" % [head, int(ceil(countdown))]
			if mode == "arena" and arena.submode == "siege" and countdown > 3.0:
				center_label.text = ""  # идёт стройка — центр экрана свободен
	if race.on and mode == "duel":
		var rme: Node2D = tanks.get(multiplayer.get_unique_id())
		if rme:
			# камера смотрит вперёд по ходу и отъезжает на скорости: видно поворот заранее, скорость чувствуется
			var rv: Vector2 = rme.get_real_velocity() if not rme.dead else Vector2.ZERO
			var look: Vector2 = (rv * 0.5).limit_length(260.0)
			camera.position = camera.position.lerp(rme.position + look, minf(1.0, delta * 4.0))
			var sp: float = clampf(rv.length() / (float(rme.st["speed"]) * race.SPEED_K * 1.6), 0.0, 1.0)
			var rz: float = (0.8 - 0.12 * sp) * (0.92 if rme.air_left > 0.0 else 1.0)
			camera.zoom = camera.zoom.lerp(Vector2(rz, rz), minf(1.0, delta * 2.0))
		if phase == Phase.FIGHT or phase == Phase.COUNTDOWN:
			score_label.text = race.hud_text()
		death_label.text = "Танк уничтожен — вернётесь на чекпоинт…" if rme and rme.dead and phase == Phase.FIGHT else ""
	elif mode == "duel" and not cannon.on:
		var mine: Node2D = tanks.get(multiplayer.get_unique_id())
		death_label.text = _death_reason() if mine and mine.dead and phase in [Phase.FIGHT, Phase.ROUND_END] else ""
	var sm: Node2D = score_mode()
	if sm:
		if phase == Phase.FIGHT:
			score_label.text = sm.hud_text()
		death_label.text = sm.death_text()
	if mode == "arena":
		_show_board(delta)
	if mode == "arena" and arena.active:
		var me: Node2D = tanks.get(multiplayer.get_unique_id())
		if me and not me.dead:
			camera.position = camera.position.lerp(me.position, minf(1.0, delta * 8.0))
			spec_id = 0
		elif phase == Phase.FIGHT:
			var st: Node2D = _spectate_target()
			if st:
				camera.position = camera.position.lerp(st.position, minf(1.0, delta * 5.0))
		var want_zoom := 1.0 / float(stats.get(multiplayer.get_unique_id(), {}).get("zoom", 1.0))
		camera.zoom = camera.zoom.lerp(Vector2(want_zoom, want_zoom), minf(1.0, delta * 3.0))
		if arena.submode == "siege":
			var sg: Node = arena.siege
			var tl2 := maxf(0.0, arena.time_left)
			var wins_txt: String = sg.wins_text()
			if sg.building and phase == Phase.COUNTDOWN:
				score_label.text = tr("Раунд %d   %s   СТРОЙКА: %d с") % [sg.round_no, wins_txt, int(ceil(countdown))]
			else:
				score_label.text = tr("Раунд %d   %s   %d:%02d") % [sg.round_no, wins_txt, int(tl2) / 60, int(tl2) % 60]
		elif arena.submode == "coop":
			var left := 0
			for id in tanks:
				if teams.get(id, -1) == 1 and not tanks[id].dead:
					left += 1
			score_label.text = tr("Волна %d   врагов: %d") % [arena.wave, left] if arena.wave > 0 else tr("Первая волна на подходе")
			if arena.coop_solo() and arena.coop_spare > 0:
				score_label.text += "   " + tr("запасной танк: %d") % arena.coop_spare
		elif arena.submode == "trek":
			score_label.text = arena.trek.hud_text()
		else:
			if arena.lives_per_round > 0:
				var in_game: int = arena.lives.values().filter(func(v): return int(v) > 0).size()
				var el := maxf(0.0, arena.cur_len - arena.time_left)
				score_label.text = tr("Раунд %d   жизни: %d   в игре: %d   %d:%02d") % [arena.round_no, int(arena.lives.get(multiplayer.get_unique_id(), 0)), in_game, int(el) / 60, int(el) % 60]
			else:
				var tl: float = arena.played if arena.endless else maxf(0.0, arena.time_left)
				score_label.text = (tr("Раунд %d   ") % arena.round_no if arena.rounds_mode else "") + (tr("без конца   ") if arena.endless else "") + "%d:%02d" % [int(tl) / 60, int(tl) % 60]
		var out_of_lives: bool = arena.lives_per_round > 0 and int(arena.lives.get(multiplayer.get_unique_id(), 1)) <= 0
		death_label.text = (tr("%s — %s") % [_death_reason(), ((tr("запасной танк уже едет") if arena.coop_solo() else tr("вернётесь, когда союзники отобьют волну")) if arena.submode == "coop" else (tr("жизни кончились, ждите конца раунда") if out_of_lives else (tr("зона: возрождений нет, ждите конца") if arena.zone_active and arena.submode == "ffa" else tr("возрождение…"))))]) if me and me.dead and phase == Phase.FIGHT else ""
		if arena.submode == "trek":
			death_label.text = arena.trek.death_text()
		if death_label.text != "" and spec_id != 0 and tanks.has(spec_id):
			death_label.text += ControlsScript.kt("\nНаблюдение: %s · ЛКМ / Пробел — следующий") % _spec_name(spec_id)
	elif mode == "arena":
		death_label.text = ""   # раунд окончен: посередине уже итог
	_update_arena_card_screen()


# ---------- Экран выбора карточек (общий для всех режимов) ----------

var _cs_opts: Array = []
var _cs_cb: Callable
var _cs_src := ""          # duel | arena | perm
var arena_tab_open := false


## Что сейчас видно на экране (в координатах мира, с запасом): остальное незачем перерисовывать.
var view := Rect2(-1e6, -1e6, 2e6, 2e6)


func card_screen_open() -> bool:
	return pick_panel.visible and not _cs_opts.is_empty()


func open_card_screen(options: Array, title: String, src: String, cb: Callable) -> void:
	if hint_panel != null and is_instance_valid(hint_panel):
		hint_panel.queue_free()  # подсказка режима не должна закрывать заголовок выбора карточки
		hint_panel = null
	_cs_opts = options
	_cs_cb = cb
	_cs_src = src
	_cs_sel = -1
	_cs_gen += 1
	_cs_ready = false
	pick_title.text = title
	pick_hint.text = "Прочитайте карточки…"
	pick_confirm.visible = false
	var owned: Array = cards_taken.get(multiplayer.get_unique_id(), [])
	pick_owned.text = (tr("Ваши карточки (%d): %s") % [owned.size(), ", ".join(card_names(owned))]) if not owned.is_empty() else ""
	pick_owned.add_theme_font_size_override("font_size", 16 if owned.size() <= 25 else 12)
	for c in pick_row.get_children():
		pick_row.remove_child(c)
		c.queue_free()
	# много вариантов (выбор класса) — карточки мельче, чтобы все влезли в экран
	var n_opts: int = maxi(1, options.size())
	var gap := 24 if n_opts <= 4 else 12
	pick_row.add_theme_constant_override("separation", gap)
	var kk: float = minf(1.3, (1240.0 - gap * (n_opts - 1)) / (220.0 * n_opts))
	for i in options.size():
		var btn: Button = CardButtonScript.new()
		_set_ribbon(btn, options[i], owned)
		btn.setup(options[i], str(i + 1), kk)
		btn.disabled = true
		var idx: int = i
		btn.pressed.connect(func() -> void: _card_screen_select(idx))
		btn.set_meta("pad_focus", func() -> void:
			if _cs_sel != idx:
				_card_screen_select(idx))
		pick_row.add_child(btn)
	# Короткая блокировка: клик/выстрел, начатый в бою, не выбирает карточку случайно.
	var gen := _cs_gen
	get_tree().create_timer(1.0, true, false, true).timeout.connect(func() -> void:
		if gen != _cs_gen or _cs_opts.is_empty():
			return
		_cs_ready = true
		_refresh_pick_hint()
		for b in pick_row.get_children():
			b.disabled = false
			b.queue_redraw())
	pick_panel.visible = true
	pick_panel.move_to_front()
	if pause_panel.visible:
		pause_panel.move_to_front()


## Ленточка над карточкой: до какой синергии она доводит или какую способность заменит.
func _set_ribbon(btn: Button, card_id: String, owned: Array) -> void:
	var step: Array = Cards.synergy_step(card_id, owned)
	if not step.is_empty():
		btn.ribbon = tr("с «%s» откроет %s") % [tr(Cards.get_card(step[1])["name"]), tr(Cards.get_card(step[0])["name"])]
		return
	var now := str(stats.get(multiplayer.get_unique_id(), {}).get("ability", "block"))
	if card_id.begins_with("ab_") and card_id != "ab_" + now and Cards.ABILITIES.has(now):
		btn.ribbon = tr("вместо способности «%s»") % tr(Cards.ABILITIES[now][0])
		btn.ribbon_col = Color("9ad8ff")


## Пока другие выбирают, видно, из чего они выбирают и что взяли.
func _show_others_picks() -> void:
	_cs_opts = []
	_cs_src = "duel"
	_cs_gen += 1
	pick_title.text = "Соперники выбирают карточки…"
	pick_hint.text = ""
	pick_owned.text = ""
	pick_confirm.visible = false
	for c in pick_row.get_children():
		pick_row.remove_child(c)
		c.queue_free()
	var ids: Array = pick_view.keys().filter(func(x): return x != multiplayer.get_unique_id())
	var total := 0
	for id in ids:
		total += pick_view[id][0].size()
	# до 6 карточек — в ряд; двое выбирают из пяти — двумя рядами; больше — столбиками с названиями
	var rows: bool = ids.size() == 2 and total > 6
	var names_only: bool = ids.size() > 2 and total > 9
	pick_row.add_theme_constant_override("separation", 28)
	var kk: float = 0.72 if rows else minf(1.0, (1200.0 - 28.0 * (ids.size() - 1) - 8.0 * total) / (220.0 * maxi(1, total)))
	var parent: BoxContainer = pick_row
	if rows:
		parent = VBoxContainer.new()
		parent.add_theme_constant_override("separation", 8)
		pick_row.add_child(parent)
	for id in ids:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6 if rows else 10)
		box.set_meta("picker", id)
		var who := _make_label(20)
		who.text = _player_name(id)
		who.add_theme_color_override("font_color", team_color(id))
		box.add_child(who)
		var line: BoxContainer = VBoxContainer.new() if names_only else HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		box.add_child(line)
		for card_id in pick_view[id][0]:
			line.add_child(_pick_chip(card_id) if names_only else _pick_card(card_id, kk))
		if names_only:
			var about := _make_label(16)   # что делает взятая карточка
			about.custom_minimum_size = Vector2(340, 110)
			box.add_child(about)
		parent.add_child(box)
	_mark_others_picks()
	pick_panel.visible = true


func _pick_card(card_id: String, kk: float) -> Button:
	var btn: Button = CardButtonScript.new()
	btn.view_only = true
	btn.setup(card_id, "", kk)
	btn.disabled = true
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return btn


## Строка «значок и название»: когда выбирают трое и карточки целиком не помещаются.
func _pick_chip(card_id: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.set_meta("card", card_id)
	chip.custom_minimum_size = Vector2(340, 54)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	chip.add_child(line)
	var ic := TextureRect.new()
	ic.texture = Art.icon(card_id)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(40, 40)
	line.add_child(ic)
	var nm := _make_label(18)
	nm.text = Cards.get_card(card_id)["name"]
	nm.add_theme_color_override("font_color", CardButtonScript.RARE_COL.lightened(0.4) if Cards.is_rare(card_id) else Color.WHITE)
	line.add_child(nm)
	return chip


func _others_boxes() -> Array:
	var out: Array = []
	for c in pick_row.get_children():
		if c.has_meta("picker"):
			out.append(c)
		elif c is VBoxContainer:
			out += c.get_children()
	return out


func _mark_others_picks() -> void:
	for box in _others_boxes():
		var took := str(pick_view.get(box.get_meta("picker"), [[], ""])[1])
		for b in box.get_child(1).get_children():
			var mine: bool = took != "" and str(b.get_meta("card", b.get("card_id"))) == took
			b.modulate = Color(0.45, 0.45, 0.45) if took != "" and not mine else Color.WHITE
			if b is Button:
				b.selected = mine
				b.queue_redraw()
			elif mine:
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0.1, 0.25, 0.12, 0.95)
				sb.border_color = Color(0.35, 1.0, 0.4)
				sb.set_border_width_all(4)
				sb.set_content_margin_all(6)
				b.add_theme_stylebox_override("panel", sb)
				box.get_child(2).text = ControlsScript.kt(Cards.desc(took))


func _refresh_pick_hint() -> void:
	if ControlsScript.touch and not ControlsScript.pad:
		pick_hint.text = tr("Коснитесь карточки, затем «Взять»")
		return
	pick_hint.text = tr("Крестовина — выбрать карточку, A — взять") if ControlsScript.pad else tr("Выберите карточку (клик или 1–%d), затем «Взять» / Enter") % _cs_opts.size()


## Первый клик/клавиша — выделить карточку, второй (или «Взять»/Enter) — подтвердить.
func _card_screen_select(i: int) -> void:
	if not _cs_ready or _cs_opts.is_empty() or i < 0 or i >= _cs_opts.size():
		return
	if _cs_sel == i:
		_card_screen_choose(i)
		return
	_cs_sel = i
	Sfx.play("ui_hover", null, -8.0)
	for b in pick_row.get_children():
		b.selected = (b.get_index() == i)
		if not Art.enabled():
			b.modulate = Color(0.6, 1.4, 0.6) if b.selected else Color.WHITE
		b.queue_redraw()
	pick_confirm.text = tr("Взять «%s»") % Cards.get_card(_cs_opts[i])["name"]
	pick_confirm.visible = true


func _card_screen_choose(i: int) -> void:
	if _cs_opts.is_empty() or i < 0 or i >= _cs_opts.size():
		return
	var cb := _cs_cb
	_cs_opts = []
	_cs_sel = -1
	pick_confirm.visible = false
	pick_hint.text = ""
	for b in pick_row.get_children():
		b.disabled = true
	cb.call(i)


func close_card_screen() -> void:
	_cs_opts = []
	_cs_src = ""
	pick_panel.visible = false


## Арена/оборона: карточки не выбираются в бою. Экран открывается, когда танк погиб,
## между волнами/раундами или по Tab.
func _update_arena_card_screen() -> void:
	if mode != "arena":
		return
	var me := multiplayer.get_unique_id()
	var dead: bool = tanks.has(me) and tanks[me].dead
	if not arena.my_perm_offer.is_empty():
		if _cs_src != "perm" or _cs_opts.is_empty():
			open_card_screen(arena.my_perm_offer, "Раунд окончен — возьмите карточку", "perm", func(i: int) -> void: arena.choose_perm(i))
		return
	var calm: bool = dead or arena_tab_open or phase != Phase.FIGHT or (arena.submode == "coop" and arena.intermission) or (arena.submode == "siege" and arena.siege.shop_open)
	if not arena.my_offers.is_empty() and calm and phase != Phase.MENU:
		if _cs_src != "arena" or _cs_opts.is_empty() or _cs_opts != arena.my_offers[0]:   # время вышло и сразу пришёл новый выбор
			var left: int = arena.my_offers.size() - 1
			var opts: Array = arena.my_offers[0]
			var title := "Класс танка" if str(opts[0]).begins_with("cls_") else ("Новый класс танка — ветка развития" if str(opts[0]).begins_with("pc_") else "Новая карточка")
			if arena.submode == "trek":
				title = arena.trek.pick_title()
			open_card_screen(opts, tr(title) + (tr(" (ещё %d)") % left if left > 0 else ""), "arena", func(i: int) -> void: arena.choose(i))
		return
	if _cs_src in ["arena", "perm"]:
		close_card_screen()
		if arena.my_offers.is_empty():
			arena_tab_open = false


## Новый режим, играем одни: бой не начнётся, пока игрок читает подсказку (сама она закрывается через 25 с).
func _reading_hint() -> bool:
	return is_instance_valid(hint_panel) and not hint_panel.is_queued_for_deletion() and countdown < 1.0 and multiplayer.get_peers().is_empty()


## Подсказка режима занимает верх экрана: строки, которые появляются там же, — под ней.
func _place_messages() -> void:
	var y := 0.0
	if is_instance_valid(hint_panel) and hint_panel.visible:
		y = maxf(0.0, hint_panel.position.y + hint_panel.size.y + 6.0 - 104.0)
	toast_label.position.y = 104.0 + y
	center_label.offset_top = 290.0 if y > 0.0 else 0.0   # «Раунд 1», отсчёт — тоже ниже подсказки
	death_label.position.y = 150.0 + y


## Выполненное задание и другие новости не про бой: мелко и сверху, а не поверх своего танка.
func toast(t: String, dur: float = 3.5) -> void:
	toast_label.text = t
	var tw := toast_label.create_tween()
	if _toast_tw:
		_toast_tw.kill()
	_toast_tw = tw
	toast_label.modulate.a = 1.0
	tw.tween_interval(dur)
	tw.tween_property(toast_label, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void: toast_label.text = "")


var toast_label: Label
var boss_bar: Control
var _toast_tw: Tween


func flash_text(t: String, dur: float = 0.8) -> void:
	dur = maxf(dur, t.length() / 14.0 + 0.3) if t.length() > 10 else dur   # чтобы успеть прочитать
	_flash_id += 1
	var my_id := _flash_id
	center_label.text = t
	get_tree().create_timer(dur).timeout.connect(func() -> void:
		if _flash_id == my_id and center_label.text == t:
			center_label.text = "")


# ---------- Раунды (1 на 1 и 2 на 2) ----------

## Раунды «каждый сам за себя», как в ROUNDS: у каждого своя «команда».
func _make_ffa(humans: Array) -> Array:
	var ids: Array = humans.duplicate()
	var add: int = maxi(0, 3 - ids.size()) if bot_setting < 0 else mini(bot_setting, 4 - ids.size())
	for i in maxi(0, add):
		var b: int = BOT_ID + i
		names[b] = bot_name(i)
		ids.append(b)
	var t := {}
	for i in ids.size():
		t[ids[i]] = i
	return [ids, t]


func _start_bot_ffa() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	var r := _make_ffa([1])
	_start_duel(r[0], r[1])


func _lobby_start_ffa() -> void:
	var r := _make_ffa(_lobby_humans())
	if r[0].size() < 2:
		lobby_status.text = "Нужно хотя бы двое: позовите друга или включите ботов."
		return
	_start_duel(r[0], r[1])


func team_ids() -> Array:
	var out: Array = []
	for id in players:
		var t: int = teams.get(id, -1)
		if t >= 0 and not out.has(t):
			out.append(t)
	out.sort()
	return out


func is_ffa() -> bool:
	return mode == "duel" and team_ids().size() > 2


func _start_tutorial() -> void:
	Net.leave()
	names = {1: my_name(), BOT_ID: "Мишень"}
	profiles = {1: Profile.public_info()}
	tutorial.start()
	_start_duel([1, BOT_ID], {1: 0, BOT_ID: 1})


func _start_bot_match() -> void:
	Net.leave()
	names = {1: my_name(), BOT_ID: bot_name(0)}
	profiles = {1: Profile.public_info()}
	_start_duel([1, BOT_ID], {1: 0, BOT_ID: 1})


func _start_balance(n: int, only: Array) -> void:
	Net.leave()
	names = {1: "A", BOT_ID: "B"}
	profiles = {}
	rpc_duel_init.rpc([1, BOT_ID], names, {1: 0, BOT_ID: 1})
	balance.start(n, only)


func _start_bot_teams() -> void:
	Net.leave()
	names = {1: my_name(), BOT_ID: bot_name(0), BOT_ID + 1: bot_name(1), BOT_ID + 2: bot_name(2)}
	profiles = {1: Profile.public_info()}
	_start_duel([1, BOT_ID, BOT_ID + 1, BOT_ID + 2], {1: 0, BOT_ID: 0, BOT_ID + 1: 1, BOT_ID + 2: 1})


func _start_bot_arena() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	if not autotest:
		arena.rounds_mode = false
	arena.host_start([1], "ffa")


func _gallery() -> void:
	var me: Node2D = tanks.get(multiplayer.get_unique_id())
	if me == null:
		return
	var setups := [["boss", "brute"], ["boss", "hive"], ["boss", "fortress"], ["cls", "cls_phantom"], ["cls", "cls_buckshot"], ["cls", "cls_ram"]]
	var i := 0
	for id in tanks.keys():
		if id == multiplayer.get_unique_id() or i >= setups.size():
			continue
		var t: Node2D = tanks[id]
		var su: Array = setups[i]
		if su[0] == "boss":
			arena.bosses[id] = su[1]
			t.set_growth(2.0, 0)
			t.position = me.position + Vector2(-380 + 380 * i, -200)
		else:
			arena.bosses.erase(id)
			t.st["class"] = su[1]
			t.set_growth(1.3, 0)
			t.position = me.position + Vector2(-380 + 380 * (i - 3), 170)
		t.rotation = 0.0
		t.turret_angle = 0.0
		t.dead = false
		t.queue_redraw()
		i += 1
	get_tree().paused = true


func _start_bot_poly() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	arena.host_start([1], "poly")


func _start_bot_siege() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	if arena.siege_solo:
		arena.host_start([1], "siege", maxi(1, bots_to_add(3)))
	else:
		arena.host_start([1], "siege", bots_to_add(5) if bot_setting >= 0 else -1)


func _lobby_start_siege() -> void:
	var humans := _lobby_humans()
	# «своя база у каждого»: авто — добиваем до 4 баз ботами, «Боты: нет» — только люди
	var bots := bots_to_add((4 if arena.siege_solo else 6) - humans.size())
	if arena.siege_solo and humans.size() + bots < 2:
		bots = 1  # одному не с кем воевать — добавим одного бота
	if humans.size() + bots < 2:
		lobby_status.text = "В «Штурме» две команды: позовите друга или включите ботов."
		return
	arena.host_start(humans, "siege", bots)


func _lobby_start_poly() -> void:
	var humans := _lobby_humans()
	var bots := bots_to_add((6 if bot_setting < 0 else 8) - humans.size())  # «авто» — как в игре с ботами
	if humans.size() + bots < 2:
		lobby_status.text = "На полигоне нужно хотя бы двое: позовите друга или включите ботов."
		return
	arena.host_start(humans, "poly", bots)


func _start_bot_coop() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	arena.host_start([1], "coop", clampi(bot_setting, 0, 3))


## humans → команды: 2 игрока 1v1, иначе 2v2 с ботами-напарниками.
func _make_teams(humans: Array, want_2v2: bool) -> Array:
	var ids: Array = humans.duplicate()
	var t := {}
	if ids.size() == 2 and not want_2v2:
		t[ids[0]] = 0
		t[ids[1]] = 1
		return [ids, t]
	var bot_n := 0
	for i in ids.size():
		t[ids[i]] = i % 2
	var limit: int = ids.size() + bots_to_add(4 - ids.size())
	while ids.size() < limit:
		var b: int = BOT_ID + bot_n
		bot_n += 1
		names[b] = bot_name(bot_n - 1)
		var counts := [0, 0]
		for id in t:
			counts[t[id]] += 1
		t[b] = 0 if counts[0] < counts[1] else 1
		ids.append(b)
	return [ids, t]


## p_sub — вариант раундов со счётом: "football", "hill" или "" (обычные раунды).
func _start_duel(p_players: Array, p_teams: Dictionary, p_race: bool = false, p_sub: String = "") -> void:
	host_sync_mutator(not p_race and p_sub == "" and not tutorial.on)
	rules.host_apply("race" if p_race else (p_sub.trim_suffix("_salvo") if p_sub != "" else "duel"), not tutorial.on and not quick)
	Net.api.record[&"rpc_start_round"] = []   # вернувшемуся во время первого выбора не нужен раунд прошлого матча
	rpc_duel_init.rpc(p_players, names, p_teams, p_race, p_sub)
	auto_skill()
	if start_cards and not race.on and score_mode() == null and not tutorial.on and not balance and rules.lim("start", 0) == 1:
		_host_start_cards()
	else:
		_host_next_round()


var start_cards := true   # проверки (--…-test) начинают сразу с боя


## Хост: каждому по карточке перед первым боем, чтобы сборка была и у того, кто всё выигрывает.
func _host_start_cards() -> void:
	_due_winner = -1
	pending_picks = {}
	for id in players:
		pending_picks[id] = Cards.random_options(pick_count(), rng, [], card_pool_for(id), Cards.RARE_CHANCE)
	_host_show_picks()


func _make_race(humans: Array) -> Array:
	var ids: Array = humans.duplicate()
	var add: int = maxi(0, 4 - ids.size()) if bot_setting < 0 else mini(bot_setting, 6 - ids.size())
	for i in maxi(0, add):
		var b: int = BOT_ID + i
		names[b] = bot_name(i)
		ids.append(b)
	var t := {}
	for i in ids.size():
		t[ids[i]] = i
	return [ids, t]


func _start_bot_race() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	if race_kind == 2:
		_start_duel([1], {1: 0}, true, "tt")
		return
	var r := _make_race([1])
	_start_duel(r[0], r[1], true, "gp" if race_kind == 0 else "")


func _lobby_start_race() -> void:
	var humans := _lobby_humans()
	if race_kind == 2 and humans.size() == 1:
		_start_duel([1], {1: 0}, true, "tt")
		return
	var r := _make_race(humans)
	if r[0].size() < 2:
		lobby_status.text = "Нужно хотя бы двое: позовите друга или включите ботов."
		return
	_start_duel(r[0], r[1], true, "gp" if race_kind != 1 else "")


## «Футбол» или «Царь горы», если сейчас идёт этот режим, иначе null.
func score_mode() -> Node2D:
	if mode != "duel":
		return null
	for m in [football, hill, cannon]:
		if m.on:
			return m
	return null


func _start_bot_football() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	var r := _make_teams([1], true)
	_start_duel(r[0], r[1], false, "football")


func _lobby_start_football() -> void:
	var r := _make_teams(_lobby_humans(), true)
	if r[0].size() < 2:
		lobby_status.text = "Нужно хотя бы двое: позовите друга или включите ботов."
		return
	_start_duel(r[0], r[1], false, "football")


func _start_bot_hill() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	var r := _make_ffa([1])
	_start_duel(r[0], r[1], false, "hill")


func _lobby_start_hill() -> void:
	var r := _make_ffa(_lobby_humans())
	if r[0].size() < 2:
		lobby_status.text = "Нужно хотя бы двое: позовите друга или включите ботов."
		return
	_start_duel(r[0], r[1], false, "hill")


## «Канонада»: «авто» — вдвоём с ботом, вручную до четырёх танков.
func _make_cannon(humans: Array) -> Array:
	var ids: Array = humans.duplicate()
	var add: int = 2 - ids.size() if bot_setting < 0 else mini(bot_setting, 4 - ids.size())
	for i in maxi(0, add):
		names[BOT_ID + i] = bot_name(i)
		ids.append(BOT_ID + i)
	var t := {}
	for i in ids.size():
		t[ids[i]] = i
	return [ids, t]


func _start_bot_cannon() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	var r := _make_cannon([1])
	_start_duel(r[0], r[1], false, "cannon_salvo" if cannon_salvo else "cannon")


func _lobby_start_cannon() -> void:
	var r := _make_cannon(_lobby_humans())
	if r[0].size() < 2:
		lobby_status.text = "Нужно хотя бы двое: позовите друга или включите ботов."
		return
	_start_duel(r[0], r[1], false, "cannon_salvo" if cannon_salvo else "cannon")


## Тема музыки для текущего режима (см. Sfx.play_music). Новые режимы со своей темой
## добавляют сюда ветку.
func music_key() -> String:
	if mode == "arena":
		match arena.submode:
			"coop", "waves": return "coop"
			"poly": return "poly"
			"siege": return "siege"
			"trek": return "expedition"
			_: return "arena"
	if race.on:
		return "grandprix" if race.kind == "gp" else "race"
	if cannon.on:
		return "cannon"
	if football.on or hill.on:
		return "sport"
	return "battle"


func play_mode_music() -> void:
	Sfx.play_music(music_key())


## Какой вариант раундов идёт — для рематча.
func sub_mode() -> String:
	if race.on:
		return race.kind
	if cannon.on:
		return "cannon_salvo" if cannon.salvo else "cannon"
	return "football" if football.on else ("hill" if hill.on else "")


## Побед до конца матча, 0 — без конца.
func wins_to_win() -> int:
	if tutorial.on:
		return tutorial.wins_needed()
	if race.on and race.kind != "":
		return 0   # Гран-при кончается по числу трасс, заезд на время — когда надоест
	return rules.lim("wins", score_mode().wins_needed() if score_mode() else (race.WINS if race.on else WINS_TO_WIN))


## Сколько боёв надо выиграть, чтобы взять раунд. Карточку дают только после раунда:
## бой за боем без остановки идёт живее, чем выбор карточки после каждого.
func fights_to_win() -> int:
	if mode != "duel" or tutorial.on or race.on or score_mode() or balance:
		return 1
	return maxi(1, rules.lim("fights", 1))


## Номер раунда для игрока: round_num считает бои, и ничьи тоже.
func round_no() -> int:
	return round_num if fights_to_win() == 1 else 1 + int(wins.values().reduce(func(a, b): return a + b, 0))


## Выигранные в этом раунде бои рядом со счётом: « (+1)».
func fight_marks(t: int) -> String:
	var n := int(fights.get(t, 0))
	return " (+%d)" % n if n > 0 else ""


## « (до 5)» или « (без конца)» — для шапки. wins_to_win() == 0 — играем, пока не надоест.
func goal_short() -> String:
	var n: int = arena.siege.wins_needed() if mode == "arena" else wins_to_win()
	return tr(" (до %d)") % n if n > 0 else tr(" (без конца)")


func _goal_long() -> String:
	return tr("     (до %d побед)") % wins_to_win() if wins_to_win() > 0 else "    " + tr(" (без конца)")


@rpc("authority", "call_local", "reliable")
func rpc_duel_init(p_players: Array, p_names: Dictionary, p_teams: Dictionary, p_race: bool = false, p_sub: String = "") -> void:
	begin_mode("duel", p_players, p_names)
	race.on = p_race
	race.kind = p_sub if p_race and p_sub in ["gp", "tt"] else ""
	football.on = p_sub == "football"
	hill.on = p_sub == "hill"
	cannon.on = p_sub.begins_with("cannon")
	cannon.salvo = p_sub == "cannon_salvo"
	Cards.race_cards = p_race
	Cards.football = football.on
	Cards.cannon_cards = cannon.on
	teams = p_teams
	wins = {}
	fights = {}
	for t in team_ids():
		wins[t] = 0
	if "--syn-test" in OS.get_cmdline_user_args():
		for id in players:
			for c in Cards.SYNERGIES:
				Cards.apply(stats[id], c["id"])
	set_world(DUEL_RECT, [])
	_update_duel_hud()


func team_members(t: int) -> Array:
	var out: Array = []
	for id in players:
		if teams.get(id, -1) == t:
			out.append(id)
	return out


func same_team(a: int, b: int) -> bool:
	return a != b and teams.has(a) and teams.has(b) and teams[a] == teams[b]


## Режим для дальтоников: палитра Окабэ–Ито (различима при протанопии, дейтеранопии и тританопии).
const CB_PAL := [Color("e69f00"), Color("56b4e9"), Color("f0e442"), Color("cc79a7"), Color("009e73"), Color("f2f2f2")]
const CB_TEAMS := [[Color("ffb000"), Color("f0e442")], [Color("5ec8ff"), Color("a8e0ff")]]


## Две команды (2 на 2, «Полигон» командами, обычный «Штурм»).
func two_teams() -> bool:
	if mode == "duel":
		return players.size() > 2 and not is_ffa()
	if mode == "arena":
		return (arena.submode == "poly" and arena.poly.teams_on) or (arena.submode == "siege" and not arena.siege.solo)
	return false


func _cb_color(id: int) -> Color:
	if mode == "arena" and arena.pve():
		if teams.get(id, 0) == 1:
			return Color("8e3b74") if arena.bosses.has(id) else Color("cc79a7")
		var hum: Array = players.filter(func(x): return teams.get(x, 0) != 1)
		return [CB_PAL[0], CB_PAL[1], CB_PAL[2], CB_PAL[4], CB_PAL[5]][maxi(0, hum.find(id)) % 5]
	var struct: bool = mode == "arena" and arena.submode == "siege" and arena.siege.is_struct(id)
	var c: Color
	if mode == "arena" and arena.submode == "siege" and arena.siege.solo and teams.has(id):
		c = CB_PAL[int(teams[id]) % CB_PAL.size()]
	elif two_teams() and teams.has(id):
		var mates: Array = players.filter(func(x): return teams.get(x, -1) == teams[id] and not (mode == "arena" and arena.submode == "siege" and arena.siege.is_struct(x)))
		c = CB_TEAMS[int(teams[id]) % 2][maxi(0, mates.find(id)) % 2]
	else:
		c = CB_PAL[maxi(0, players.find(id)) % CB_PAL.size()]
	return c.darkened(0.2) if struct else c


## Значок-фигура над танком (режим для дальтоников): в командах — по команде, иначе — по игроку.
## 0 круг, 1 треугольник, 2 квадрат, 3 ромб, 4 звезда, 5 шестиугольник, 6 крест (враги в «Волнах»).
func team_marker(id: int) -> int:
	if mode == "arena" and arena.pve():
		return 6 if teams.get(id, 0) == 1 else 0
	if teams.has(id) and (two_teams() or (mode == "arena" and arena.submode == "siege")):
		return int(teams[id]) % 6
	return maxi(0, players.find(id)) % 6


func team_color(id: int) -> Color:
	if arena.boss.color_of(id) != null:
		return arena.boss.color_of(id)
	if Profile.colorblind:
		return _cb_color(id)
	if mode == "duel" and players.size() > 2 and not is_ffa():
		var palette := [[Color("ff8a3d"), Color("ffc15e")], [Color("3dd6ff"), Color("7d8cff")]]
		var t: int = teams[id]
		return palette[t][team_members(t).find(id) % 2]
	if mode == "arena" and arena.submode == "poly" and arena.poly.teams_on and teams.has(id):
		var pal := [[Color("ff8a3d"), Color("ffc15e"), Color("ff6b3d"), Color("ffd27a")], [Color("3dd6ff"), Color("7d8cff"), Color("5ab0ff"), Color("8ae0ff")]]
		var mates: Array = players.filter(func(x): return teams.get(x, -1) == teams[id])
		return pal[int(teams[id])][mates.find(id) % 4]
	if mode == "arena" and arena.submode == "siege" and teams.has(id) and arena.siege.solo:
		var sc: Color = arena.siege.TEAM_COLORS[int(teams[id]) % 6]
		return sc.darkened(0.15) if arena.siege.is_struct(id) else sc
	if mode == "arena" and arena.submode == "siege" and teams.has(id):
		var spal := [[Color("ff8a3d"), Color("ffc15e"), Color("ff6b3d"), Color("ffd27a")], [Color("3dd6ff"), Color("7d8cff"), Color("5ab0ff"), Color("8ae0ff")]]
		if arena.siege.is_struct(id):
			return spal[int(teams[id])][0].darkened(0.15)
		var smates: Array = players.filter(func(x): return teams.get(x, -1) == teams[id] and not arena.siege.is_struct(x))
		return spal[int(teams[id])][maxi(0, smates.find(id)) % 4]
	if mode == "arena" and arena.pve():
		if teams.get(id, 0) == 1:
			return Color("d04a4a") if not arena.bosses.has(id) else Color("a01c5c")
	var own: String = profiles.get(id, {}).get("color", "")
	if own != "":
		# если цвет уже занят другим игроком — берём стандартный
		for other in players:
			if other == id:
				break
			if profiles.get(other, {}).get("color", "") == own:
				own = ""
				break
	if own != "":
		return Color(own)
	return PLAYER_COLORS[players.find(id) % PLAYER_COLORS.size()]


func _host_next_round() -> void:
	if quick and mode == "duel" and not quick_queue.is_empty() and fights.is_empty():
		_quick_swap_in()
	var layout: int = race.host_pick_track(round_num + 1) if race.on else _pick_layout()
	round_over_sent = false
	_due_winner = -1
	rpc_start_round.rpc(layout, round_num + 1, stats, wins, randi(), custom_map)


## Номера после LAYOUTS — живые карты. Обучение и проверки карточек идут на обычных.
func _pick_layout() -> int:
	if not debug_layouts.is_empty():
		return int(debug_layouts[rng.randi_range(0, debug_layouts.size() - 1)])
	if tutorial.on:
		return 0   # на картах с точками старта в углах свой танк оказывался под кнопкой «Пропустить обучение»
	var n := LAYOUTS.size()
	if live_maps:
		n += LiveMapScript.MAPS.size()
	return rng.randi_range(0, n - 1)


@rpc("authority", "call_local", "reliable")
func rpc_start_round(layout: int, rnum: int, s: Dictionary, w: Dictionary, seed: int, cmap: Dictionary) -> void:
	if _quick_spectator():
		return
	stats = s
	wins = w
	round_num = rnum
	if race.on:
		if rnum == 1:
			maybe_show_hint("race_tt" if race.kind == "tt" else "race")
		_clear_world()
		race.build_round(rnum, layout)
		pick_panel.visible = false
		start_countdown(3.0)
		_update_duel_hud()
		return
	if score_mode():
		if rnum == 1:
			maybe_show_hint(score_mode().hint_key())
		_clear_world()
		score_mode().build_round(rnum, seed)
		pick_panel.visible = false
		start_countdown(3.0)
		_update_duel_hud()
		return
	if rnum == 1:
		maybe_show_hint("ffa" if is_ffa() else ("teams" if players.size() > 2 else "duel"))
	_clear_world()
	var live_idx := layout - LAYOUTS.size() if cmap.is_empty() else -1
	var lay: Dictionary = LiveMapScript.MAPS[live_idx] if live_idx >= 0 else LAYOUTS[layout % LAYOUTS.size()]
	var walls: Array = lay["walls"]
	var spawns: Array = lay["spawns"]
	if not cmap.is_empty():
		walls = []
		for wr in cmap.get("walls", []):
			walls.append(Rect2(wr[0], wr[1], wr[2], wr[3]))
		spawns = []
		for sp0 in cmap.get("spawns", []):
			spawns.append(Vector2(sp0[0], sp0[1]))
	set_world(DUEL_RECT, walls)
	if live_idx >= 0:
		live.build(live_idx)
		if rnum > 1:
			maybe_show_hint("live")
	elif not cmap.is_empty():
		live.build_custom(cmap)
		if live.on and rnum > 1:
			maybe_show_hint("live")
	var tids := team_ids()
	if tids.size() > 2:
		# каждый сам за себя: точки по углам и краям, которые не задевают стены
		var cand: Array = spawns.duplicate()
		for p in [Vector2(110, 110), Vector2(1170, 610), Vector2(1170, 110), Vector2(110, 610), Vector2(640, 70), Vector2(640, 650), Vector2(110, 360), Vector2(1170, 360)]:
			var ok := true
			for q in cand:
				if q.distance_to(p) < 250.0:
					ok = false
			for wr in walls + live.reserved():
				if wr.grow(50 if wr in walls else 30).has_point(p):
					ok = false
			if ok:
				cand.append(p)
		while cand.size() < tids.size():
			cand.append(live.roomy_spot(cand, walls))
		spawns = []
		for i in tids.size():
			spawns.append(cand[(i + rnum) % cand.size()])
	for ti in tids.size():
		var t: int = tids[ti]
		var members := team_members(t)
		for k in members.size():
			var base: Vector2 = spawns[(ti + rnum) % 2] if tids.size() <= 2 else spawns[ti]  # стороны меняются каждый раунд
			var off := (float(k) - float(members.size() - 1) / 2.0) * 90.0
			var sp := Vector2(base.x, clampf(base.y + off, 60, 660))
			spawn_tank(members[k], sp, 0.0 if sp.x < 640 else PI)
	if live_idx >= 0:
		live.spawn_props(seed, walls, spawns)
	elif cmap.is_empty():
		spawn_props(seed, 9, 5, Rect2(180, 60, 920, 600), walls, spawns)
	else:
		_place_map_props(cmap)
	zone.begin(walls + live.reserved())
	pick_panel.visible = false
	start_countdown(2.0)
	_update_duel_hud()



# ---------- Синхронизация танков ----------

## Через Main, а не через узел танка: если танк уже удалён или ещё не создан, пакет тихо пропускаем.
@rpc("any_peer", "call_remote", "unreliable", 1)
func rpc_tank_sync(id: int, seq: int, p: Vector2, r: float, ta: float, boost: bool, v: Vector2, ch: float = 0.0) -> void:
	var t: Node2D = tanks.get(id)
	if t != null and is_instance_valid(t) and not t.is_queued_for_deletion():
		t.sync_state(seq, p, r, ta, boost, v, ch)


# ---------- Стрельба ----------

## Правила снарядов по режимам: в «Арене» меньше рикошетов и дальность ограничена,
## в «Полигоне» как в io-играх — без отскоков, снаряд гаснет, пролетев своё расстояние.
## В «Футболе» отскоков тоже нет: случайные рикошеты сбивали мяч. Карточки на рикошет усиливают удар по мячу.
const ARENA_BULLET_RANGE := 1100.0
const POLY_BULLET_RANGE := 700.0


func _mode_bullet_rules(b: Node2D) -> void:
	if football.on and mode == "duel":
		b.bounces_left = 0
		b.kick = Cards.kick_mult(stats[b.owner_id])
		return
	if race.on and mode == "duel":
		b.bounces_left = maxi(0, b.bounces_left - 1)
		b.max_life = minf(b.max_life, 950.0 / maxf(1.0, b.speed) * (1.0 + 0.25 * b.bounces_left))
		return
	if mode != "arena":
		return
	match arena.submode:
		"ffa":
			b.bounces_left = maxi(0, b.bounces_left - 1)
			b.max_life = minf(b.max_life, ARENA_BULLET_RANGE / maxf(1.0, b.speed) * (1.0 + 0.25 * b.bounces_left))
		"poly":
			b.bounces_left = 0
			b.max_life = minf(b.max_life, arena.poly.shot_life(b.speed))
			b.pen = int(stats[b.owner_id].get("pen", 0))

## wagon = -1 для основного орудия, иначе номер вагона-турели.
func local_fire(t: Node2D, wagon: int, pos: Vector2, angle: float, power: float = 1.0) -> void:
	shot_counter += 1
	rpc_spawn_shot.rpc(t.peer_id, pos, angle, shot_counter, wagon, power)


@rpc("any_peer", "call_local", "reliable")
func rpc_spawn_shot(owner_id: int, pos: Vector2, angle: float, shot_id: int, wagon: int, power: float = 1.0) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if ai_driven(owner_id):
		if sender != 1:
			return
	elif sender != owner_id:
		return
	if not stats.has(owner_id) or not tanks.has(owner_id):
		return
	var s: Dictionary = stats[owner_id]
	if wagon < 0:
		tanks[owner_id].protect_left = minf(tanks[owner_id].protect_left, 1.0)  # выстрелил — защита после появления кончается через секунду
		if tanks[owner_id].phoenix_left > 0.0:   # крылья «Феникса» — чтобы уйти, а не чтобы безнаказанно стрелять
			tanks[owner_id].phoenix_left = minf(tanks[owner_id].phoenix_left, 0.5)
			tanks[owner_id].protect_left = tanks[owner_id].phoenix_left
		power = clampf(power, 1.0, float(s.get("last_shot", 1.0)) * (1.0 + float(s.get("charge", 0.0))))
	else:
		power = 1.0
	var n := 1 if wagon >= 0 else int(s["shots"])
	var color: Color = tanks[owner_id].color.lightened(0.3)
	var angles: Array = []
	for i in n:
		angles.append(angle + (float(i) - float(n - 1) / 2.0) * float(s["spread"]))
	if wagon < 0:
		for j in int(s.get("back_shots", 0)):
			angles.append(angle + PI + (float(j) - float(int(s["back_shots"]) - 1) / 2.0) * 0.2)
	for i in angles.size():
		var b: Node2D = BulletScript.new()
		b.name = "B_%d_%d_%d" % [owner_id, shot_id, i]
		b.game = self
		b.owner_id = owner_id
		var a: float = angles[i]
		b.dir = Vector2.RIGHT.rotated(a)
		b.effects = wagon < 0
		b.bounce_speed = 0.0 if wagon >= 0 else float(s.get("bounce_speed", 0.0))
		b.max_life = 6.0 if wagon >= 0 else float(s.get("bullet_life", 6.0))
		b.position = pos
		b.ray_mask = 1 | enemy_wall_bits(owner_id)
		if sender != multiplayer.get_unique_id():
			b.catch_up = Net.latency_from(sender)
		b.speed = float(s["bullet_speed"])
		b.damage = float(s["damage"]) * (0.4 * float(s.get("wagon_dmg", 1.0)) if wagon >= 0 else 1.0)
		b.bounces_left = 0 if wagon >= 0 else int(s["bounces"])
		_mode_bullet_rules(b)
		b.radius = float(s["bullet_size"]) * (0.7 if wagon >= 0 else 1.0)
		if power > 1.0:
			b.power = power
			b.damage *= power
			b.radius *= minf(1.7, sqrt(power))
		if wagon < 0:
			b.phase = int(s.get("phase_walls", 0))
			b.sticky = float(s.get("sticky", 0.0)) > 0.0
		b.explode = 0.0 if wagon >= 0 else float(s["explode"])
		b.homing = float(s["homing"])
		if wagon < 0 and float(s.get("accel", 0.0)) > 0.0:
			b.accel = float(s["accel"])
			b.speed_cap = b.speed * 2.6  # из 0.7 базовой до 1.8
		b.split = int(s.get("split", 0)) if wagon < 0 else 0
		b.pierce = int(s.get("pierce", 0)) > 0
		b.venom = b.effects and (float(s.get("poison", 0.0)) > 0.0 or float(s.get("cloud", 0.0)) > 0.0)
		b.color = color
		if int(s.get("no_self", 0)) > 0:
			b.owner_immune = true
		if wagon >= 0 or i >= n:
			b.owner_immune = true  # вагоны и кормовые орудия своего танка не ранят
		bullet_layer.add_child(b)
	if Profile.fx_low:
		pass
	elif Art.enabled():
		var mz: Node2D = FxScript.new()
		mz.position = pos
		mz.anim = "fx_muzzle"
		mz.rot = angle
		mz.anim_k = 1.0 if wagon < 0 else 0.6
		mz.duration = 0.12
		fx_layer.add_child(mz)
	else:
		spawn_fx(pos, 10.0 if wagon < 0 else 6.0, Color(1, 0.95, 0.7), 0.08, true)
	spawn_fx(pos, 14.0 if wagon < 0 else 8.0, color, 0.15, false)
	if wagon < 0:
		_spawn_look_fx(owner_id, "flash", pos, angle)
	var snd := "wagon"
	if wagon < 0:
		match str(s.get("class", "")):
			"cls_sniper": snd = "shot_sniper"
			"cls_mortar": snd = "shot_mortar"
			"cls_hive": snd = "shot_hive"
			_: snd = "shot"
	Sfx.play(snd, pos, 0.0 if wagon < 0 else -8.0)
	if owner_id == multiplayer.get_unique_id() and wagon < 0:
		shake(2.0)


# ---------- Попадания (только хост) ----------

func host_check_bullet(b: Node2D) -> void:
	if phase != Phase.FIGHT and phase != Phase.ROUND_END:
		return
	for id in tanks:
		var t: Node2D = tanks[id]
		if t.dead:
			continue
		var own: bool = id == b.owner_id
		if same_team(id, b.owner_id) or arena.boss.hidden(id):
			continue
		if own and (b.bounces_done == 0 or b.owner_immune):
			continue  # по себе можно попасть только рикошетом
		if t.reflect_left > 0.0 and not own and t.position.distance_to(b.position) < 36.0 * t.size_k + b.radius:
			_host_reflect(b, t)
			return
		var hit_mult := 0.0
		if t.position.distance_to(b.position) < t.radius + b.radius:
			hit_mult = 1.0
		elif not own:
			for wp in t.wagon_positions:
				if wp.distance_to(b.position) < 12.0 * t.size_k + b.radius:
					if _wagons_absorb():
						# оборона: вагончик принимает пулю на себя и отваливается, танк цел
						rpc_remove_bullet.rpc(String(b.name), b.position)
						rpc_wagon_broken.rpc(id, wp)
						return
					if mode == "arena" and arena.submode == "ffa":
						# арена: у вагончика свой запас прочности, танк не страдает
						rpc_remove_bullet.rpc(String(b.name), b.position)
						arena.host_wagon_hit(id, wp, b.damage)
						return
					hit_mult = 0.5  # попадание в вагон бьёт хозяина вполсилы
					break
		if hit_mult > 0.0 and b.hit_ids.has(id):
			continue
		if hit_mult > 0.0 and arena.boss.blocks(id, b.position - b.dir * 14.0):
			rpc_remove_bullet.rpc(String(b.name), b.position)   # отвал «Бульдозера»
			arena.boss.deny(id, "броня")
			return
		if hit_mult > 0.0:
			var os: Dictionary = stats.get(b.owner_id, {})   # стрелок мог уже выйти из матча
			# по себе свой рикошет бьёт обычным уроном: бонусы карточек — только против врагов
			var mult: float = 1.0 if own else 1.0 + float(os.get("bounce_dmg", 0.0)) * b.bounces_done
			if b.effects and not own and randf() < float(os.get("crit", 0.0)):
				mult *= float(os.get("crit_mult", 2.0))
				rpc_float.rpc(t.position + Vector2(0, -30), "КРИТ!", Color(1, 0.85, 0.2))
			if b.effects and float(os.get("execute", 0.0)) > 0.0 and t.hp < float(t.st["max_hp"]) * 0.35:
				mult *= 1.0 + float(os["execute"])
			if b.effects and float(os.get("range_dmg", 0.0)) > 0.0:
				mult *= 1.0 + float(os["range_dmg"]) * minf(3.0, b.travel / 300.0)
			var shatter: bool = b.effects and not own and int(os.get("shatter", 0)) > 0 and t.slow_left > 0.0
			if shatter:
				mult *= 1.3
			var slid: bool = mode == "arena" and arena.submode == "poly" and not own and arena.poly.dodged(os, t)
			if slid or (hit_mult >= 1.0 and not own and randf() < float(t.st.get("glance", 0.0))):
				rpc_remove_bullet.rpc(String(b.name), b.position)
				rpc_float.rpc(t.position + Vector2(0, -30), "соскользнул", Color(0.75, 0.85, 0.95))
				return
			var dmg: float = b.damage * mult * hit_mult
			if mode == "arena" and arena.submode == "poly":
				dmg = arena.poly.bullet_damage(dmg, os, t, b.dir)
			var pos: Vector2 = b.position
			var owner_id: int = b.owner_id
			var explode: float = b.explode
			var bdir: Vector2 = b.dir
			var fx_on: bool = b.effects
			if b.pierce:
				b.hit_ids.append(id)  # рельсотрон: летит дальше
			else:
				rpc_remove_bullet.rpc(String(b.name), pos)
			# «Ядовитые снаряды»: сразу наносится только часть урона, остальное — ядом
			var pierced := host_damage(id, dmg * (float(os.get("direct", 1.0)) if fx_on and not own else 1.0), owner_id)
			if fx_on:
				if pierced:
					host_hit_effects(id, owner_id, bdir)  # щит останавливает и лёд, и огонь
				if pierced and not own:
					# после огня: «Токсичный взрыв» подрывает старый яд, а не этот
					host_poison(id, owner_id, dmg * float(os.get("poison", 0.0)))
					host_cloud(pos, owner_id)
					if b.sticky:
						host_bomb(pos, owner_id, dmg, id)
					if shatter and tanks.has(id):
						_cloud_counter += 1
						rpc_shards.rpc(owner_id, id, tanks[id].position, _cloud_counter)
				if float(os.get("chain", 0.0)) > 0.0:
					_host_chain(id, owner_id, pos, dmg)
			if explode > 0.0:
				host_explosion(pos, owner_id, dmg * 0.5, explode, id)
			return


# ---------- Отражатель, липкие бомбы, льдинки, временные стены, огненный след ----------

func _host_reflect(b: Node2D, t: Node2D) -> void:
	var back: Vector2 = -b.dir
	if tanks.has(b.owner_id) and not tanks[b.owner_id].dead:
		back = (tanks[b.owner_id].position - t.position).normalized()
	rpc_reflect.rpc(String(b.name), t.peer_id, t.position + back * (36.0 * t.size_k + b.radius + 2.0), back)


@rpc("authority", "call_local", "reliable")
func rpc_reflect(bname: String, new_owner: int, pos: Vector2, dir: Vector2) -> void:
	var b := bullet_layer.get_node_or_null(bname)
	if b == null or not tanks.has(new_owner):
		return
	b.reflect(new_owner, pos, dir, tanks[new_owner].color.lightened(0.3))
	spawn_fx(pos, 22.0, Color(0.8, 0.97, 1.0), 0.25, false)
	Sfx.play("bounce", pos, 0.0)


const BOMB_RADIUS := 75.0
var bombs: Dictionary = {}   # имя -> бомба
var _bomb_counter := 0


## stuck: танк, к которому прилипла бомба, или 0.
func host_bomb(pos: Vector2, owner_id: int, dmg: float, stuck: int) -> void:
	if not can_act() or not stats.has(owner_id):
		return
	_bomb_counter += 1
	var off := Vector2.ZERO
	if tanks.has(stuck):
		off = (pos - tanks[stuck].position).limit_length(tanks[stuck].radius).rotated(-tanks[stuck].rotation)
	var key := "K_%d" % _bomb_counter
	rpc_bomb.rpc(key, owner_id, pos, stuck, off, live.mover_at(pos, 3.0) if stuck == 0 else -1)
	if bombs.has(key):
		bombs[key].damage = dmg * float(stats[owner_id].get("sticky", 1.0))


@rpc("authority", "call_local", "reliable")
func rpc_bomb(key: String, owner_id: int, pos: Vector2, stuck: int, off: Vector2, mover: int = -1) -> void:
	if not can_act():
		return
	var m: Node2D = BombScript.new()
	m.game = self
	m.owner_id = owner_id
	m.stuck_to = stuck
	m.offset = off
	if mover >= 0 and mover < live.movers.size():
		m.mover = mover
		m.offset = pos - live.movers[mover]["pos"]
	m.position = pos
	m.color = tanks[owner_id].color if tanks.has(owner_id) else Color.WHITE
	bombs[key] = m
	fx_layer.add_child(m)


func _host_bombs() -> void:
	for k in bombs.keys():
		if not bombs.has(k):
			continue
		var m = bombs[k]
		if not is_instance_valid(m):
			bombs.erase(k)
		elif m.age >= BombScript.FUSE:
			var pos: Vector2 = m.position
			var dmg: float = m.damage
			var by: int = m.owner_id
			rpc_bomb_boom.rpc(k, pos)
			host_explosion(pos, by, dmg, BOMB_RADIUS, -1)
			if not can_act():
				return


@rpc("authority", "call_local", "reliable")
func rpc_bomb_boom(key: String, pos: Vector2) -> void:
	if bombs.has(key):
		var m = bombs[key]
		bombs.erase(key)
		if is_instance_valid(m):
			m.queue_free()
	spawn_fx(pos, BOMB_RADIUS, Color("ff8a4a"), 0.35, true)
	spawn_fx(pos, BOMB_RADIUS * 1.15, Color.WHITE, 0.25, false)
	Sfx.play("boom", pos, -3.0)
	shake(5.0, pos)


func _clear_bombs() -> void:
	for k in bombs:
		if is_instance_valid(bombs[k]):
			bombs[k].queue_free()
	bombs.clear()


## «Осколки льда»: льдинки разлетаются от цели и её саму не ранят.
@rpc("authority", "call_local", "reliable")
func rpc_shards(owner_id: int, victim: int, pos: Vector2, salt: int) -> void:
	if not stats.has(owner_id):
		return
	for i in 5:
		var b: Node2D = BulletScript.new()
		b.name = "S_%d_%d_%d" % [owner_id, salt, i]
		b.game = self
		b.owner_id = owner_id
		b.owner_immune = true
		b.hit_ids = [victim]
		b.dir = Vector2.RIGHT.rotated(TAU * i / 5.0 + salt)
		b.position = pos
		b.speed = 460.0
		b.damage = float(stats[owner_id]["damage"]) * 0.3
		b.bounces_left = 0
		b.max_life = 0.6
		b.radius = 4.0
		b.color = Color("c8f4ff")
		bullet_layer.add_child(b)
	spawn_fx(pos, 30.0, Color("c8f4ff"), 0.3, false)


## Свободно ли место для танка: внутри карты, не в стене, не в ящике и не в другом танке.
func spot_free(p: Vector2, r: float, except: RID = RID()) -> bool:
	if not world_rect.grow(-WALL - r).has_point(p):
		return false
	var sh := CircleShape2D.new()
	sh.radius = r
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = sh
	q.transform = Transform2D(0.0, p)
	q.collision_mask = 0xFFFF   # и свои стены «Штурма» тоже: сквозь них ездят, но стоять внутри незачем
	if except.is_valid():
		q.exclude = [except]
	return get_viewport().world_2d.direct_space_state.intersect_shape(q, 1).is_empty()


const TEMP_WALL_BASE := 60000
const TEMP_WALL_TIME := 6.0
var temp_walls: Dictionary = {}   # id -> сколько секунд осталось (хост)
var _wall_counter := 0


func _host_temp_wall(t: Node2D, aim: float) -> void:
	_wall_counter += 1
	var id := TEMP_WALL_BASE + _wall_counter
	rpc_wall_add.rpc(id, t.position + Vector2.RIGHT.rotated(aim) * (t.radius + 30.0), aim, t.color)
	temp_walls[id] = TEMP_WALL_TIME


@rpc("authority", "call_local", "reliable")
func rpc_wall_add(id: int, pos: Vector2, rot: float, col: Color) -> void:
	if not can_act():
		return
	var pr: StaticBody2D = PropScript.new()
	pr.setup_wall(self, id, pos, rot, col)
	prop_layer.add_child(pr)
	props[id] = pr
	spawn_fx(pos, 50.0, Color("d8d0c0"), 0.25, false)
	Sfx.play("crate", pos, -4.0)


@rpc("authority", "call_local", "reliable")
func rpc_wall_end(id: int) -> void:
	temp_walls.erase(id)
	if props.has(id):
		var pr: Node2D = props[id]
		props.erase(id)
		spawn_fx(pr.position, 30.0, Color("d8d0c0"), 0.3, false)
		pr.queue_free()


func _clear_temp_walls() -> void:
	temp_walls.clear()
	for id in props.keys():
		if id > TEMP_WALL_BASE:
			props[id].queue_free()
			props.erase(id)


func _host_tick_cards(delta: float) -> void:
	_host_bombs()
	for id in temp_walls.keys():
		temp_walls[id] = float(temp_walls[id]) - delta
		if temp_walls[id] <= 0.0:
			rpc_wall_end.rpc(id)
	if not can_act():
		return
	for id in tanks:
		var t: Node2D = tanks[id]
		if t.is_blazing() and t.position.distance_to(_fire_last.get(id, Vector2.INF)) > 28.0:
			_fire_last[id] = t.position
			_cloud_counter += 1
			rpc_cloud.rpc("F_%d" % _cloud_counter, id, t.position, "", true)


var _fire_last: Dictionary = {}   # id -> где оставлен последний огонёк


const PHOENIX_HP := 0.5       # с какой долей здоровья оживает
const PHOENIX_SAFE := 1.5     # с неуязвимости: успеть понять, что ожил, и уйти из-под огня
const PHOENIX_PUSH_R := 190.0 # врагов вокруг отбрасывает: иначе добивают в упор
const PHOENIX_PUSH := 420.0


## «Феникс»: вместо гибели танк оживает на месте. Гибель не засчитывается, раунд продолжается.
@rpc("authority", "call_local", "reliable")
func rpc_phoenix(id: int, hp: float) -> void:
	if not tanks.has(id):
		return
	clear_effects(id)
	var t: Node2D = tanks[id]
	t.phoenix_used = true
	t.hp = hp
	t.protect_left = PHOENIX_SAFE
	t.phoenix_left = PHOENIX_SAFE
	spawn_fx(t.position, 80.0, Color("ff8a2a"), 0.5, true)
	spawn_fx(t.position, PHOENIX_PUSH_R, Color("ffe27a"), 0.6, false)
	float_text(t.position + Vector2(0, -30), "ФЕНИКС!", Color("ffb03a"))
	Sfx.play("boom", t.position, -2.0)
	Sfx.play("level", t.position, 0.0)
	shake(12.0 if id == multiplayer.get_unique_id() else 6.0, t.position)
	if id == multiplayer.get_unique_id():
		flash_text("Феникс: вы ожили!", 1.2)


func _host_phoenix(id: int) -> void:
	rpc_phoenix.rpc(id, float(tanks[id].st["max_hp"]) * PHOENIX_HP)
	var pos: Vector2 = tanks[id].position
	for o in tanks:
		if o == id or tanks[o].dead or same_team(o, id) or arena.siege.structs.has(o):
			continue
		var away: Vector2 = tanks[o].position - pos
		if away.length() < PHOENIX_PUSH_R + tanks[o].radius:
			rpc_status.rpc(o, 0.0, 0.0, 0.0, away.normalized() * PHOENIX_PUSH * (0.35 if arena.bosses.has(o) else 1.0))


## Поджечь (карточка «Зажигалка», огненный след). Огонь подрывает яд, если у стрелка «Токсичный взрыв».
func host_ignite(victim: int, attacker: int, dps: float, time: float) -> void:
	var old: Array = _burns.get(victim, [0.0, 0.0, attacker])
	_burns[victim] = [maxf(time, old[0]), maxf(dps, old[1]), attacker]
	if int(stats.get(attacker, {}).get("toxblast", 0)) == 0 or not _poisons.has(victim):
		return
	var pend := 0.0
	var rest: Array = []
	for d in _poisons[victim]:
		if int(d["by"]) == attacker:
			pend += float(d["left"]) * float(d["dps"])
		else:
			rest.append(d)
	if pend < 1.0:
		return
	_poisons[victim] = rest
	_send_poison(victim)
	var pos: Vector2 = tanks[victim].position
	rpc_toxblast_fx.rpc(pos)
	host_damage(victim, pend + TOXBLAST_FLAT, attacker)
	host_explosion(pos, attacker, pend * 0.5 + TOXBLAST_FLAT, TOXBLAST_RADIUS, victim)


const TOXBLAST_RADIUS := 110.0
const TOXBLAST_FLAT := 0.0


@rpc("authority", "call_local", "reliable")
func rpc_toxblast_fx(pos: Vector2) -> void:
	spawn_fx(pos, TOXBLAST_RADIUS, Color(0.75, 0.9, 0.2, 0.8), 0.4, true)
	spawn_fx(pos, TOXBLAST_RADIUS * 1.1, Color("ff8a2a"), 0.45, false)
	Sfx.play("boom", pos, -2.0)
	shake(6.0, pos)


## «Цепная молния»: урон перескакивает на ближайших врагов.
func _host_chain(first: int, owner_id: int, from: Vector2, dmg: float) -> void:
	var s: Dictionary = stats.get(owner_id, {})
	var hit: Array = [first]
	var p := from
	for j in int(s.get("chain_jumps", 1)):
		var best := -1
		var bd := 180.0
		for oid in tanks:
			var o: Node2D = tanks[oid]
			if o.dead or hit.has(oid) or oid == owner_id or same_team(oid, owner_id):
				continue
			var d: float = o.position.distance_to(p)
			if d < bd:
				bd = d
				best = oid
		if best == -1:
			return
		hit.append(best)
		var to: Vector2 = tanks[best].position
		rpc_chain_fx.rpc(p, to)
		if host_damage(best, dmg * float(s["chain"]), owner_id) and int(s.get("chain_jumps", 1)) > 1:
			host_hit_effects(best, owner_id, (to - p).normalized())
		p = to


@rpc("authority", "call_local", "reliable")
func rpc_chain_fx(a: Vector2, b: Vector2) -> void:
	var f: Node2D = FxScript.new()
	f.position = b
	f.radius = 16.0
	f.color = Color(0.55, 0.85, 1.0)
	f.duration = 0.25
	fx_layer.add_child(f)
	var ln := Line2D.new()
	ln.width = 3.0
	ln.default_color = Color(0.6, 0.9, 1.0, 0.9)
	var mid := (a + b) / 2.0 + (b - a).orthogonal().normalized() * randf_range(-18.0, 18.0)
	ln.points = PackedVector2Array([a, mid, b])
	fx_layer.add_child(ln)
	var tw := ln.create_tween()
	tw.tween_property(ln, "modulate:a", 0.0, 0.25)
	tw.tween_callback(ln.queue_free)
	Sfx.play("bounce", b, -6.0)


func _wagons_absorb() -> bool:
	return mode == "arena" and arena.submode == "coop"


@rpc("authority", "call_local", "reliable")
func rpc_wagon_broken(id: int, pos: Vector2) -> void:
	if not tanks.has(id):
		return
	var t: Node2D = tanks[id]
	t.wagons_lost = mini(t.wagons, t.wagons_lost + 1)
	t._update_wagons()
	if autotest:
		print(tr("[autotest] вагон сбит у %d, осталось %d") % [id, t.wagons - t.wagons_lost])
	spawn_fx(pos, 16.0, Color(1.0, 0.6, 0.25), 0.25, false)
	Sfx.play("hit", pos, -6.0)
	if id == multiplayer.get_unique_id():
		refresh_arena_hud()


# ---------- Активные способности ----------

var mines: Dictionary = {}   # имя → мина
var _mine_counter := 0


func local_ability(t: Node2D, kind: String) -> void:
	if t.peer_id == multiplayer.get_unique_id() and not ai_driven(t.peer_id):
		progress.event("ability")
	_mine_counter += 1
	# мины ложатся за корму, остальным способностям важна башня
	rpc_ability.rpc(t.peer_id, kind, _mine_counter, t.rotation + PI if kind == "mine" else t.turret_angle, t.position)


@rpc("any_peer", "call_local", "reliable")
func rpc_ability(owner_id: int, kind: String, salt: int, aim: float = 0.0, at: Vector2 = Vector2.ZERO) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if sender != (1 if ai_driven(owner_id) else owner_id):
		return
	if not tanks.has(owner_id) or tanks[owner_id].dead or not can_act():
		return  # опоздавший пакет после смерти / конца раунда — не срабатывает в новой жизни
	var t: Node2D = tanks[owner_id]
	if t.peer_id != multiplayer.get_unique_id() or ai_driven(owner_id):
		t.ability_cd = Cards.ability_cooldown(t.st, kind)
	var name_txt: String = Cards.ABILITIES.get(kind, [kind])[0]
	# щит у хоста включается позже на время пинга игрока — продлеваем, чтобы не «пробивало» нажатый щит
	var lag_bonus := Net.latency_from(sender) if multiplayer.is_server() and sender != 1 else 0.0
	if autotest and multiplayer.is_server():
		print("[ability] %d %s" % [owner_id, kind])
	float_text(t.position + Vector2(0, -40), name_txt, Color(0.75, 1.0, 1.0))
	match kind:
		"block":
			t.block_left = 0.7 + lag_bonus
			Sfx.play("card_pick", t.position, -8.0)
		"dash":
			spawn_fx(t.position, 26.0 * t.size_k, Color(0.4, 1.0, 0.9), 0.25, false)
			Sfx.play("boost", t.position, -2.0)
		"mine":
			_lay_mines(t, "M_%d_%d" % [owner_id, salt], at, aim)
		"repair":
			spawn_fx(t.position, 34.0 * t.size_k, Color(0.5, 1.0, 0.5), 0.4, false)
			Sfx.play("level", t.position, -6.0)
			if multiplayer.is_server():
				var nh := minf(float(t.st["max_hp"]), t.hp + 40.0)
				rpc_set_hp.rpc(owner_id, nh, t.shield_left, false)
		"pulse":
			spawn_fx(t.position, 230.0, Color(0.7, 0.55, 1.0), 0.35, false)
			spawn_fx(t.position, 120.0, Color(0.8, 0.7, 1.0, 0.5), 0.25, true)
			Sfx.play("boom", t.position, -6.0)
			shake(4.0, t.position)
			if multiplayer.is_server():
				if football.on:
					football.host_blast(t.position, owner_id, 650.0, 230.0)
				for id in tanks:
					var o: Node2D = tanks[id]
					if id == owner_id or o.dead or same_team(id, owner_id):
						continue
					var d: float = o.position.distance_to(t.position)
					if d < 230.0:
						var heavy := 0.35 if arena.bosses.has(id) else 1.0
						rpc_status.rpc(id, 0.6, 2.0, 0.0, (o.position - t.position).normalized() * 650.0 * heavy)
		"volley":
			rpc_hedgehog(owner_id, salt, 12)
			Sfx.play("shot", t.position, 0.0)
		"mirror":
			t.reflect_left = 1.0 + lag_bonus
			Sfx.play("card_pick", t.position, -4.0)
		"wall":
			if multiplayer.is_server():
				_host_temp_wall(t, aim)
		"blink":
			var from: Vector2 = t.blink_from if t.is_local() else t.position
			if not t.is_local():
				if world_rect.has_point(at) and at.distance_to(t.position) < t.BLINK_DIST + 200.0:   # + запас на отставание по сети
					t.snap_to(at)
			for fp in [from, t.position]:
				spawn_fx(fp, 34.0 * t.size_k, Color("d08aff"), 0.35, false)
				spawn_fx(fp, 22.0 * t.size_k, Color("f0d8ff"), 0.2, true)
			Sfx.play("boost", t.position, 0.0)
		"overdrive":
			t.overdrive_left = 4.0
			Sfx.play("boost", t.position, 0.0)
		"shield":
			t.block_left = 2.0 + lag_bonus
			Sfx.play("card_pick", t.position, -2.0)
		"rocket":
			var s: Dictionary = stats[owner_id]
			var b: Node2D = BulletScript.new()
			b.name = "R_%d_%d" % [owner_id, salt]
			b.game = self
			b.owner_id = owner_id
			b.owner_immune = true
			b.dir = Vector2.RIGHT.rotated(aim)
			b.position = t.position + b.dir * (t.radius + 10.0)
			b.speed = 360.0
			b.damage = float(s["damage"]) * 1.6
			b.bounces_left = 0
			b.radius = 8.0
			b.explode = 50.0
			b.homing = 2.2
			b.max_life = 2.2  # ~800 px, потом гаснет
			b.color = Color(1, 0.35, 0.25)
			bullet_layer.add_child(b)
			Sfx.play("shot_mortar", t.position, 0.0)
		"aura":
			spawn_fx(t.position, 220.0, Color(0.5, 1.0, 0.5), 0.45, false)
			spawn_fx(t.position, 220.0, Color(0.5, 1.0, 0.5, 0.25), 0.3, true)
			Sfx.play("level", t.position, -4.0)
			if multiplayer.is_server():
				for id in tanks:
					var o: Node2D = tanks[id]
					if o.dead or (id != owner_id and not same_team(id, owner_id)):
						continue
					if o.position.distance_to(t.position) < 220.0:
						rpc_set_hp.rpc(id, minf(float(o.st["max_hp"]), o.hp + 30.0), o.shield_left, false)


## Ряд мин поперёк пути: middle — середина, по бокам ещё по одной, если не мешает стена.
func _lay_mines(t: Node2D, key: String, from: Vector2, aim: float) -> void:
	var space := t.get_world_2d().direct_space_state
	var back := Vector2.RIGHT.rotated(aim)
	var middle: Vector2 = from + back * (t.radius + 14.0)
	var wall := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, middle + back * 12.0, 1))
	if not wall.is_empty():
		middle = wall.position - back * 12.0   # стоим кормой к стене
	for i in MINE_ROW:
		var side := Vector2.RIGHT.rotated(aim + PI / 2.0) * MINE_GAP * (i - (MINE_ROW - 1) / 2.0)
		if side != Vector2.ZERO and not space.intersect_ray(PhysicsRayQueryParameters2D.create(middle, middle + side + side.normalized() * 12.0, 1)).is_empty():
			continue
		var m: Node2D = MineScript.new()
		m.game = self
		m.name = "%s_%d" % [key, i]
		m.owner_id = t.peer_id
		m.color = t.color
		m.position = middle + side
		m.thrown_from = middle
		cloud_layer.add_child(m)  # на земле, под танками
		mines[String(m.name)] = m
	var own: Array = mines.keys().filter(func(k: String) -> bool: return is_instance_valid(mines[k]) and mines[k].owner_id == t.peer_id)
	for i in own.size() - MINE_MAX:
		_remove_mine(own[i])


func _remove_mine(key: String) -> void:
	if mines.has(key):
		var m = mines[key]   # без типа: мина могла уже удалиться вместе с миром
		mines.erase(key)
		if is_instance_valid(m):
			m.queue_free()


func _clear_mines() -> void:
	for k in mines.keys():
		_remove_mine(k)


func _host_mines() -> void:
	for k in mines.keys():
		if not mines.has(k):
			continue  # соседка по ряду уже взорвалась или раунд закончился
		var m: Node2D = mines[k]
		if not is_instance_valid(m):
			mines.erase(k)
			continue
		if not m.is_armed():
			continue
		for id in tanks:
			var o: Node2D = tanks[id]
			if o.dead or id == m.owner_id or same_team(id, m.owner_id) or arena.boss.hidden(id):
				continue
			if o.position.distance_to(m.position) < o.radius + MINE_TRIGGER:
				rpc_mine_boom.rpc(k, m.position)
				host_explosion(m.position, m.owner_id, MINE_DAMAGE, MINE_RADIUS, 0)
				break


@rpc("authority", "call_local", "reliable")
func rpc_mine_boom(key: String, pos: Vector2) -> void:
	# соседние мины того же ряда гаснут: проехал между двумя — урон один раз
	var row := key.get_slice("_", 1) + "_" + key.get_slice("_", 2)
	for k in mines.keys():
		if is_instance_valid(mines[k]) and k != key and k.begins_with("M_%s_" % row) and mines[k].position.distance_to(pos) < MINE_GAP + 5.0:
			_remove_mine(k)
	_remove_mine(key)
	rpc_blast_fx(pos, MINE_RADIUS)


func host_explosion(pos: Vector2, owner_id: int, dmg: float, radius: float, exclude: int, hurts_owner: bool = false) -> void:
	if football.on:
		football.host_blast(pos, owner_id, 180.0 + dmg * 8.0, radius)
	for pid in props.keys():
		if props.has(pid) and props[pid].position.distance_to(pos) < radius + 18.0:
			host_damage_prop(pid, dmg * 1.5, owner_id)
	for id in tanks.keys():
		if not tanks.has(id) or id == exclude or tanks[id].dead or same_team(id, owner_id) or (id == owner_id and not hurts_owner):
			continue
		if tanks[id].position.distance_to(pos) < radius + tanks[id].radius and not arena.boss.blocks(id, pos):
			if host_damage(id, dmg, owner_id) and stats.has(owner_id) and int(stats[owner_id].get("aoe_status", 0)) > 0:
				host_hit_effects(id, owner_id, (tanks[id].position - pos).normalized())


## Эффекты карточек при попадании: лёд, огонь, отбрасывание (решает хост).
var _burns: Dictionary = {}      # id -> [осталось, урон/с, кто поджёг]
var _last_hit: Dictionary = {}   # id -> когда был последний урон, по _fx_clock (для ремдрона)
var _fx_clock := 0.0             # игровое время хоста, с: не зависит от просадок и ускорения
var _regen_acc: Dictionary = {}
var _burn_acc := 0.0


func host_hit_effects(victim: int, attacker: int, dir: Vector2) -> void:
	if not stats.has(attacker) or not tanks.has(victim) or tanks[victim].dead or victim == attacker:
		return
	var s: Dictionary = stats[attacker]
	var slow := float(s.get("slow", 0.0))
	var knock := float(s.get("knock", 0.0))
	var burn := float(s.get("burn", 0.0))
	var stun_t := 0.0
	if float(s.get("stun", 0.0)) > 0.0 and randf() < float(s["stun"]):
		slow = 0.85
		stun_t = 0.6
		rpc_float.rpc(tanks[victim].position + Vector2(0, -30), "контузия", Color(1, 0.9, 0.5))
	var pull := float(s.get("pull", 0.0))
	if pull > 0.0 and tanks.has(attacker):
		var to_att: Vector2 = (tanks[attacker].position - tanks[victim].position).normalized()
		var heavy0 := 0.35 if arena.bosses.has(victim) else 1.0
		rpc_status.rpc(victim, 0.0, 0.0, 0.0, to_att * pull * 7.0 * heavy0)
	if burn > 0.0:
		host_ignite(victim, attacker, burn, 3.0)
		if not tanks.has(victim) or tanks[victim].dead or not can_act():
			return  # «Токсичный взрыв» добил
	if stun_t > 0.0:
		rpc_status.rpc(victim, slow, stun_t, 3.0 if burn > 0.0 else 0.0, dir * knock * 7.0 * (0.35 if arena.bosses.has(victim) else 1.0))
	elif slow > 0.0 or knock > 0.0 or burn > 0.0:
		var heavy := 0.35 if arena.bosses.has(victim) else 1.0  # боссов почти не сдвинуть
		rpc_status.rpc(victim, slow, 1.5 if slow > 0.0 else 0.0, 3.0 if burn > 0.0 else 0.0, dir * knock * 7.0 * heavy)


# ---------- Яд ----------
# Отличие от огня: дозы складываются, часть здоровья на полоске сразу видна как «обречённая»,
# а новое попадание не обновляет таймер старых доз. Всё считает хост.

const POISON_TIME := 4.0
const FIRE_TIME := 1.8            # «Огненный след»
const FIRE_RADIUS := 16.0
const FIRE_DPS := 14.0
const CLOUD_TIME := 3.0
const CLOUD_RADIUS := 55.0
const CLOUD_MAX := 4              # облаков на одного стрелка
const PLAGUE_RADIUS := 170.0
const PLAGUE_DAMAGE := 40.0
const POISON_COL := Color("8fe03a")
var _poisons: Dictionary = {}     # id -> [{left, dps, by, src}]; src "" — попадание, иначе источник, который не складывается сам с собой
var clouds: Dictionary = {}       # имя -> облако
var _cloud_counter := 0


## Может ли яд этого стрелка подействовать на танк (щиты и защита после появления не пропускают).
func _poison_ok(victim: int, attacker: int) -> bool:
	if not can_act() or not stats.has(attacker) or not tanks.has(victim) or victim == attacker or same_team(victim, attacker):
		return false
	var t: Node2D = tanks[victim]
	if t.dead or t.shield_left > 0 or t.protect_left > 0.0 or t.block_left > 0.0 or arena.boss.untouchable(victim):
		return false
	return not (t.boosting and int(t.st.get("phase_boost", 0)) > 0)


## Отравить: total урона за time секунд.
func host_poison(victim: int, attacker: int, total: float, time: float = POISON_TIME, src: String = "") -> void:
	if total <= 0.0 or not _poison_ok(victim, attacker):
		return
	if not _poisons.has(victim):
		_poisons[victim] = []
	var doses: Array = _poisons[victim]
	if src != "":
		for i in range(doses.size() - 1, -1, -1):
			if doses[i]["src"] == src and int(doses[i]["by"]) == attacker:
				doses.remove_at(i)
	doses.append({"left": time, "dps": total / time, "by": attacker, "src": src})
	_send_poison(victim)


func _send_poison(id: int) -> void:
	var left := 0.0
	var pend := 0.0
	for d in _poisons.get(id, []):
		left = maxf(left, d["left"])
		pend += float(d["left"]) * float(d["dps"])
	rpc_poison.rpc(id, left, pend)


@rpc("authority", "call_local", "reliable")
func rpc_poison(id: int, left: float, pending: float) -> void:
	if not tanks.has(id) or tanks[id].dead or not can_act():
		return
	tanks[id].set_poison(left, pending)


## Раз в полсекунды (вместе с горением): облака травят, дозы наносят урон.
func _host_tick_poison() -> void:
	for k in clouds.keys():
		if not clouds.has(k):
			continue  # чья-то гибель закончила раунд, мир уже очищен
		var c: Node2D = clouds[k]
		if not is_instance_valid(c) or c.age >= c.life:
			continue
		if c.fire:
			for id in tanks.keys():
				if tanks.has(id) and tanks[id].position.distance_to(c.position) < c.radius + tanks[id].radius * 0.7 and _poison_ok(id, c.owner_id):
					host_ignite(id, c.owner_id, FIRE_DPS, 1.0)
					rpc_status.rpc(id, 0.0, 0.0, 1.0, Vector2.ZERO)
			continue
		var dps := float(stats.get(c.owner_id, {}).get("cloud", 0.0))
		for id in tanks:
			if tanks[id].position.distance_to(c.position) < c.radius + tanks[id].radius * 0.5:
				host_poison(id, c.owner_id, dps, 1.0, "cloud")  # облака одного стрелка не складываются
	for id in _poisons.keys():
		if not _poisons.has(id):
			continue  # чья-то гибель закончила раунд, яд уже сброшен
		if not tanks.has(id) or tanks[id].dead:
			_poisons.erase(id)
			continue
		var by := {}
		var rest: Array = []
		for d in _poisons[id]:
			var dt := minf(0.5, d["left"])
			by[d["by"]] = float(by.get(d["by"], 0.0)) + float(d["dps"]) * dt
			d["left"] = float(d["left"]) - dt
			if d["left"] > 0.01:
				rest.append(d)
		# дозы убираем после урона: гибель от последней капли тоже считается гибелью отравленного
		for att in by:
			if not can_act() or not tanks.has(id) or tanks[id].dead:
				break
			var dealt := minf(float(by[att]), tanks[id].hp)
			if host_damage(id, float(by[att]), int(att), true, true):
				_host_poison_heal(int(att), dealt)
		if _poisons.has(id):
			if rest.is_empty():
				_poisons.erase(id)
			else:
				_poisons[id] = rest
			_send_poison(id)


func _host_poison_heal(attacker: int, dealt: float) -> void:
	var k := float(stats.get(attacker, {}).get("poison_heal", 0.0))
	if k <= 0.0 or not tanks.has(attacker) or tanks[attacker].dead:
		return
	var a: Node2D = tanks[attacker]
	var max_hp := float(a.st["max_hp"])
	if a.hp < max_hp:
		rpc_set_hp.rpc(attacker, minf(a.hp + dealt * k, max_hp), a.shield_left, false)


## «Токсичное облако» на месте попадания (вызывается у хоста).
func host_cloud(pos: Vector2, owner_id: int) -> void:
	if not can_act() or float(stats.get(owner_id, {}).get("cloud", 0.0)) <= 0.0:
		return
	var own: Array = []
	for k in clouds:
		if is_instance_valid(clouds[k]) and clouds[k].owner_id == owner_id and not clouds[k].fire:
			if clouds[k].position.distance_to(pos) < CLOUD_RADIUS * 0.6:
				rpc_cloud.rpc(k, owner_id, clouds[k].position, "")  # почти там же — обновляем старое
				return
			own.append(k)
	_cloud_counter += 1
	rpc_cloud.rpc("C_%d" % _cloud_counter, owner_id, pos, own[0] if own.size() >= CLOUD_MAX else "")


@rpc("authority", "call_local", "reliable")
func rpc_cloud(key: String, owner_id: int, pos: Vector2, drop: String, fire: bool = false) -> void:
	if not can_act():
		return
	if drop != "":
		_remove_cloud(drop)
	if clouds.has(key) and is_instance_valid(clouds[key]):
		clouds[key].age = minf(clouds[key].age, 0.25)
		return
	var c: Node2D = CloudScript.new()
	c.game = self
	c.key = key
	c.owner_id = owner_id
	c.fire = fire
	c.radius = FIRE_RADIUS if fire else CLOUD_RADIUS
	c.life = FIRE_TIME if fire else CLOUD_TIME
	c.position = pos
	clouds[key] = c
	cloud_layer.add_child(c)


func _remove_cloud(key: String) -> void:
	if clouds.has(key):
		var c = clouds[key]   # без типа: облако могло уже удалиться вместе с миром
		clouds.erase(key)
		if is_instance_valid(c):
			c.queue_free()


func _clear_clouds() -> void:
	for k in clouds.keys():
		_remove_cloud(k)


## Кто из отравивших этот танк разносит «Эпидемию».
func _plague_sources(victim: int) -> Array:
	var out: Array = []
	for d in _poisons.get(victim, []):
		var by := int(d["by"])
		if not out.has(by) and int(stats.get(by, {}).get("plague", 0)) > 0:
			out.append(by)
	return out


func _host_infect(from: int, pos: Vector2, sources: Array) -> void:
	if sources.is_empty():
		return
	rpc_plague_fx.rpc(pos)
	for by in sources:
		for id in tanks:
			if id != from and tanks[id].position.distance_to(pos) < PLAGUE_RADIUS + tanks[id].radius:
				host_poison(id, by, PLAGUE_DAMAGE, POISON_TIME, "plague")


@rpc("authority", "call_local", "reliable")
func rpc_plague_fx(pos: Vector2) -> void:
	spawn_fx(pos, PLAGUE_RADIUS, Color(POISON_COL, 0.45), 0.5, true)
	spawn_fx(pos, PLAGUE_RADIUS, POISON_COL, 0.6, false)


@rpc("authority", "call_local", "reliable")
func rpc_float(pos: Vector2, text: String, col: Color) -> void:
	float_text(pos, text, col)


@rpc("authority", "call_local", "reliable")
func rpc_blast_fx(pos: Vector2, radius: float) -> void:
	spawn_fx(pos, radius, Color("ffb000"), 0.45, true)
	spawn_fx(pos, radius * 1.2, Color.WHITE, 0.3, false)
	Sfx.play("boom", pos, 2.0)
	shake(8.0, pos)


@rpc("authority", "call_local", "reliable")
func rpc_status(id: int, slow: float, slow_t: float, burn_t: float, push: Vector2) -> void:
	if not tanks.has(id) or tanks[id].dead or not can_act():
		return
	var t: Node2D = tanks[id]
	var is_boss: bool = arena.boss.owns(id)
	if is_boss:
		slow = minf(slow, arena.boss.SLOW_MAX)   # босса нельзя заморозить или запереть у стены
	if slow_t > 0.0:
		t.slow_left = slow_t
		t.slow_amt = slow
	if burn_t > 0.0:
		t.burn_left = burn_t
	t.push += push * (1.0 - float(t.st.get("knock_res", 0.0)))
	if is_boss:
		t.push = t.push.limit_length(arena.boss.PUSH_MAX)


func _host_tick_effects(delta: float) -> void:
	if not can_act():
		_burns.clear()  # вне боя (отсчёт, конец раунда, выбор карт) никто не горит
		_poisons.clear()
	_burn_acc += delta
	if _burn_acc >= 0.5:
		_burn_acc = 0.0
		for id in _burns.keys():
			if not _burns.has(id):
				continue  # урон другому горящему закончил раунд, огонь уже сброшен
			var b: Array = _burns[id]
			b[0] -= 0.5
			if not tanks.has(id) or tanks[id].dead or b[0] < 0.0:
				_burns.erase(id)
				continue
			host_damage(id, float(b[1]) * 0.5, int(b[2]), true)
		_host_tick_poison()
	_fx_clock += delta
	for id in tanks:
		var t: Node2D = tanks[id]
		var regen := float(t.st.get("regen", 0.0))
		if regen <= 0.0 or t.dead or t.hp >= float(t.st["max_hp"]):
			continue
		if _fx_clock - float(_last_hit.get(id, -10.0)) < float(t.st.get("regen_wait", 3.0)):
			continue
		_regen_acc[id] = float(_regen_acc.get(id, 0.0)) + delta
		if _regen_acc[id] >= 0.5:
			_regen_acc[id] = 0.0
			rpc_set_hp.rpc(id, minf(t.hp + regen * 0.5, float(t.st["max_hp"])), t.shield_left, false)


## Возвращает true, если урон дошёл до брони (не остановлен щитом, «Блоком» или защитой после появления).
## dot — урон со временем (горение, яд): щит им не снимается, а ответный залп «Ежа» не вызывается.
## venom — урон ядом: показывается зелёным, без тряски и красной вспышки экрана.
func host_damage(victim: int, dmg: float, attacker: int, dot: bool = false, venom: bool = false) -> bool:
	var t: Node2D = tanks.get(victim)
	if t == null or t.dead:
		return false
	if t.protect_left > 0.0:
		return false
	if tutorial.on and not tutorial.can_hurt(victim):
		return false
	if mode == "arena" and arena.submode == "trek" and arena.trek.safe():
		return false  # бой уже решён, догорает последний снаряд
	if debug_god and victim > 0:
		return false  # отладка: игроки бессмертны
	if t.block_left > 0.0 and attacker != victim:
		return false  # способность «Блок»
	if arena.boss.untouchable(victim) and dmg < BURST_FORCED:
		arena.boss.deny(victim)
		return false  # босс под землёй, под щитом или меняет фазу
	if t.boosting and int(t.st.get("phase_boost", 0)) > 0 and attacker != victim:
		return false  # Призрак: во время ускорения неуязвим
	_last_hit[victim] = _fx_clock
	if int(t.st.get("spikes", 0)) > 0 and attacker != victim and not dot:
		if _fx_clock - float(_hedgehog_cd.get(victim, -10.0)) > 0.4:
			_hedgehog_cd[victim] = _fx_clock
			rpc_hedgehog.rpc(victim, randi())
	if t.shield_left > 0 and not dot:
		rpc_set_hp.rpc(victim, t.hp, t.shield_left - 1, true)
		return false
	dmg = arena.boss.filter(victim, _burst_guard(t, dmg, attacker, dot))
	var new_hp: float = t.hp - dmg
	if arena.record:
		arena.record.on_hit(attacker, victim, minf(dmg, t.hp), arena.ramming, new_hp <= 0.0 and int(t.st.get("phoenix", 0)) == 0)
	recap.on_damage(attacker, victim, minf(dmg, maxf(0.0, t.hp)))
	if new_hp <= 0.0 and int(t.st.get("phoenix", 0)) > 0 and not t.phoenix_used:
		_host_phoenix(victim)
		return true
	if new_hp <= 0.0 and arena.boss.save_from_death(victim, dmg):
		return true
	rpc_set_hp.rpc(victim, new_hp, t.shield_left, true, venom)
	if attacker != victim and tanks.has(attacker) and not tanks[attacker].dead:
		var ls := float(stats[attacker]["lifesteal"])
		if ls > 0.0:
			var a: Node2D = tanks[attacker]
			rpc_set_hp.rpc(attacker, minf(a.hp + dmg * ls, float(stats[attacker]["max_hp"])), a.shield_left, false)
	if new_hp <= 0.0:
		if attacker != victim and tanks.has(attacker) and not tanks[attacker].dead and stats.has(attacker):
			var kh := float(stats[attacker].get("kill_heal", 0.0))
			if kh > 0.0:
				var at: Node2D = tanks[attacker]
				rpc_set_hp.rpc(attacker, minf(at.hp + kh, float(stats[attacker]["max_hp"])), at.shield_left, false)
			if int(stats[attacker].get("kill_reset", 0)) > 0:
				var ak: Node2D = tanks[attacker]
				rpc_set_hp.rpc(attacker, ak.hp, maxi(ak.shield_left, 1), false)
				rpc_ability_ready.rpc(attacker)
		var blast := float(t.st.get("death_blast", 0.0))
		var blast_pos: Vector2 = t.position
		var plague := _plague_sources(victim)  # до гибели: она сбрасывает яд
		recap.on_kill(attacker, victim)
		rpc_tank_died.rpc(victim, attacker)  # сначала помечаем погибшим, иначе взрывы двух танков бьют друг друга бесконечно
		_host_infect(victim, blast_pos, plague)
		if blast > 0.0:
			rpc_blast_fx.rpc(blast_pos, blast)
			host_explosion(blast_pos, victim, float(t.st.get("death_dmg", 0.0)), blast, victim)
		if mode == "arena":
			arena.host_on_death(victim, attacker)
		elif race.on:
			race.host_on_death(victim)
		elif score_mode():
			score_mode().host_on_death(victim)
		else:
			_host_check_round_end()
	return true


## Предел мгновенного урона: за BURST_TIME танк теряет от попаданий (и от своего рикошета) не больше BURST_MAX полного здоровья.
## Поэтому целый танк не гибнет с одного снаряда, залпа или взрыва: у игрока всегда есть миг на ответ.
## Не режутся: зона, огонь и яд, волны «Обороны» и «Канонада» (там ходят по очереди).
const BURST_TIME := 0.4   # дольше — и второй меткий выстрел пропадал бы впустую
const BURST_MAX := 0.75
const BURST_FORCED := 900.0        # такой урон бывает только в проверках: уничтожить танк наверняка
var _burst: Dictionary = {}        # id -> [[когда, сколько], ...]


func _burst_guard(t: Node2D, dmg: float, attacker: int, dot: bool) -> float:
	var id: int = t.peer_id
	if dot or dmg >= BURST_FORCED or cannon.on:
		return dmg
	if mode == "arena" and arena.pve() and teams.get(id, 0) == 1:
		return dmg
	var hits: Array = _burst.get(id, []).filter(func(h): return _fx_clock - float(h[0]) < burst_time)
	var taken := 0.0
	for h in hits:
		taken += float(h[1])
	var out := minf(dmg, maxf(0.0, float(t.st["max_hp"]) * burst_max - taken))
	var cut: bool = hits.any(func(h): return h[2])
	hits.append([_fx_clock, out, out < dmg])
	_burst[id] = hits
	if out < dmg and not cut and t.hp > out:
		rpc_held.rpc(id, attacker)
	if burst_log and (out < dmg or t.hp - out <= 0.0):
		var full: float = (t.hp + taken) / float(t.st["max_hp"])
		print("[burst] %s human=%s hits=%d start=%.2f taken=%.2f hit=%.2f left=%.2f t=%.1f" % [arena.submode if mode == "arena" else "duel", id > 0, hits.size(), full, taken / float(t.st["max_hp"]), dmg / float(t.st["max_hp"]), (t.hp - out) / float(t.st["max_hp"]), _fx_clock])
	return out


## Предел спас танк. Стрелку за это — полный магазин и готовая пушка к концу паузы: сборки на большой урон
## добивают вторым выстрелом, а не ждут долгую перезарядку.
@rpc("authority", "call_local", "reliable")
func rpc_held(victim: int, attacker: int) -> void:
	if tanks.has(victim):
		float_text(tanks[victim].position + Vector2(0, -40), "выстоял!", Color(1, 0.85, 0.5))
	if attacker == victim or not tanks.has(attacker) or tanks[attacker].dead:
		return
	var a: Node2D = tanks[attacker]
	a.cooldown_left = burst_time if a.reload_left > 0.0 or a.ammo <= 0 else minf(a.cooldown_left, burst_time)
	a.reload_left = 0.0
	a.ammo = int(a.st["ammo"])


var burst_max := BURST_MAX
var burst_time := BURST_TIME
var burst_log := false


var _hedgehog_cd: Dictionary = {}


## «Ёж»: ответный залп во все стороны (запускает хост от имени танка).
@rpc("authority", "call_local", "reliable")
func rpc_hedgehog(id: int, salt: int, count: int = 0) -> void:
	if not tanks.has(id) or tanks[id].dead:
		return
	var t: Node2D = tanks[id]
	var s: Dictionary = stats[id]
	var n := count if count > 0 else int(s.get("spikes", 8))
	for i in n:
		var b: Node2D = BulletScript.new()
		b.name = "H_%d_%d_%d" % [id, salt, i]
		b.game = self
		b.owner_id = id
		b.owner_immune = true
		b.dir = Vector2.RIGHT.rotated(TAU * i / n + t.rotation)
		b.position = t.position + b.dir * (t.radius + 6.0)
		b.speed = 420.0
		b.damage = float(s["damage"]) * 0.6
		b.bounces_left = 0
		b.radius = 4.0
		b.color = t.color.lightened(0.4)
		bullet_layer.add_child(b)
	Sfx.play("shot", t.position, -4.0)


## Синергия «Кровавый щит»: хост восстанавливает щит по таймеру.
var _shield_timers: Dictionary = {}


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or phase != Phase.FIGHT:
		return
	_host_tick_effects(delta)
	_host_tick_cards(delta)
	_host_hurry(delta)
	_host_mines()
	for id in tanks:
		var t: Node2D = tanks[id]
		var regen := float(t.st.get("shield_regen", 0.0))
		if regen <= 0.0 or t.dead:
			continue
		if t.shield_left >= int(t.st["shield"]):
			_shield_timers[id] = 0.0  # отсчёт идёт с момента, когда щит сбили
			continue
		_shield_timers[id] = float(_shield_timers.get(id, 0.0)) + delta
		if _shield_timers[id] >= regen:
			_shield_timers[id] = 0.0
			rpc_set_hp.rpc(id, t.hp, t.shield_left + 1, false)


@rpc("authority", "call_local", "reliable")
func rpc_remove_bullet(bname: String, pos: Vector2) -> void:
	var b := bullet_layer.get_node_or_null(bname)
	if b:
		b.dead = true
		b.queue_free()
	spawn_fx(pos, 16.0, Color.WHITE, 0.2, false)


@rpc("authority", "call_local", "reliable")
func rpc_ability_ready(id: int) -> void:
	if tanks.has(id) and not tanks[id].dead:
		tanks[id].ability_cd = 0.0
		float_text(tanks[id].position + Vector2(0, -40), "способность готова", Color(1, 0.85, 0.5))


@rpc("authority", "call_local", "reliable")
func rpc_set_hp(id: int, hp: float, shield: int, was_hit: bool, venom: bool = false) -> void:
	if not tanks.has(id):
		return
	var t: Node2D = tanks[id]
	var delta_hp: float = hp - t.hp
	t.hp = hp
	t.shield_left = shield
	if venom:
		float_text(t.position, str(int(round(-delta_hp))), POISON_COL)
	elif was_hit:
		t.hit_flash = 0.1
		Sfx.play("hit", t.position, -3.0)
		if delta_hp < -0.5:
			float_text(t.position, str(int(round(-delta_hp))), Color(1, 0.85, 0.4))
			if float(t.st.get("adrenaline", 0.0)) > 0.0 and hp > 0.0:
				t.adren_left = 1.5
		else:
			float_text(t.position, "щит", Color(0.4, 0.85, 1.0))
		if id == multiplayer.get_unique_id():
			shake(7.0)
			hurt_overlay.color.a = 0.35
	elif delta_hp > 0.5:
		float_text(t.position, "+%d" % int(round(delta_hp)), Color(0.5, 1, 0.5))


@rpc("authority", "call_local", "reliable")
func rpc_tank_died(id: int, attacker: int = 0) -> void:
	if not tanks.has(id):
		return
	var me := multiplayer.get_unique_id()
	if id == me:
		progress.event("death")
		spec_id = attacker if attacker != me else 0
		killer_id = attacker if attacker != me else 0
	elif attacker == me and not same_team(id, me):
		progress.event("kill")
		if hill.on and mode == "duel" and hill.on_hill(tanks[id].position):
			progress.event("hill_kill")
	clear_effects(id)
	emotes.on_death(id, attacker)
	var t: Node2D = tanks[id]
	t.dead = true
	t.hp = 0
	spawn_fx(t.position, 60.0 * t.size_k, t.color, 0.5, true)
	spawn_fx(t.position, 90.0 * t.size_k, Color.WHITE, 0.4, false)
	_spawn_look_fx(id, "boom", t.position)
	Sfx.play("death", t.position, 2.0)
	shake(14.0 if id == multiplayer.get_unique_id() else 9.0, t.position)


func _host_check_round_end() -> void:
	if round_over_sent:
		return
	var alive_teams := {}
	for id in tanks:
		if not tanks[id].dead:
			alive_teams[teams[id]] = true
	if alive_teams.size() > 1 or race.on or score_mode():
		return
	_host_finish_round(alive_teams.keys()[0] if alive_teams.size() == 1 else -1)


## Конец раунда (или заезда): победы, конец матча или выбор карточек проигравшим.
func _host_finish_round(winner: int) -> void:
	if round_over_sent:
		return
	round_over_sent = true
	if balance:
		phase = Phase.ROUND_END
		balance.call_deferred("on_round", winner)
		return
	var done := true   # раунд сыгран; иначе это только бой внутри раунда, и карточек после него нет
	if winner != -1:
		if fights_to_win() > 1:
			fights[winner] = int(fights.get(winner, 0)) + 1
			done = fights[winner] >= fights_to_win()
		if done:
			wins[winner] += 1
			fights = {}
	_due_winner = winner if done else -1
	rpc_round_result.rpc(winner, wins, fights)
	var gen := world_gen
	var tok := _round_tok
	var pause := 1.5 if done else 1.2
	if race.on and race.kind == "gp":
		pause = 4.0   # успеть прочитать таблицу очков
	elif race.on and race.kind == "tt":
		pause = 3.0
	await get_tree().create_timer(pause).timeout
	if mode != "duel" or phase == Phase.MENU or gen != world_gen or tok != _round_tok:
		return
	if race.on and race.kind == "gp" and round_num >= race.gp_tracks():
		var champ: Array = race.gp_rank()
		rpc_match_over.rpc(int(teams.get(champ[0], winner)) if not champ.is_empty() else winner)
		return
	if done and winner != -1 and wins_to_win() > 0 and wins[winner] >= wins_to_win():
		rpc_match_over.rpc(winner)
		return
	if winner == -1 or not done:
		_host_next_round()
		return
	_host_offer_picks(winner)


## Хост: все люди погибли, и смотреть, как боты кружат друг вокруг друга, незачем — зона сходится сразу.
var _no_humans := 0.0


func _host_hurry(delta: float) -> void:
	if mode != "duel" or race.on or score_mode() or tutorial.on or balance or round_over_sent:
		return
	var humans: Array = players.filter(func(id): return not ai_driven(id) and tanks.has(id))
	if humans.is_empty() or humans.any(func(id): return not tanks[id].dead):
		_no_humans = 0.0
		return
	_no_humans += delta
	if _no_humans > 3.0 and not zone.hurried:
		rpc_zone_hurry.rpc()


@rpc("authority", "call_local", "reliable")
func rpc_zone_hurry() -> void:
	zone.hurry()


## Хост: карточки всем, кто проиграл раунд.
func _host_offer_picks(winner: int) -> void:
	_due_winner = -1
	pending_picks = {}
	if tutorial.on:
		tutorial.on_round_won()
		pending_picks[1] = tutorial.pick_options()
		rpc_show_pick.rpc(pending_picks)
		return
	# все, кто проиграл раунд, выбирают карточку
	var losers: Array = []
	for t in team_ids():
		if t != winner:
			losers += team_members(t)
	for id in losers:
		pending_picks[id] = Cards.random_options(pick_count(), rng, cards_taken.get(id, []), card_pool_for(id), Cards.RARE_CHANCE)
	if pending_picks.is_empty():
		_host_next_round()   # проигравших нет (хост один, ботов выключил): ждать некого
		return
	_host_show_picks()


func _host_show_picks() -> void:
	rpc_show_pick.rpc(pending_picks)
	for id in pending_picks.keys():
		if ai_driven(id):
			get_tree().create_timer(1.0).timeout.connect(func() -> void: _host_pick_any(id))


func _team_name(t: int) -> String:
	var members := team_members(t)
	if members.size() == 1:
		return _player_name(members[0])
	if members.has(multiplayer.get_unique_id()):
		return tr("Ваша команда")
	return tr("Оранжевые") if t == 0 else tr("Синие")


@rpc("authority", "call_local", "reliable")
func rpc_round_result(winner: int, w: Dictionary, f: Dictionary = {}) -> void:
	if _quick_spectator():
		return
	wins = w
	fights = f
	phase = Phase.ROUND_END
	if winner != -1:
		celebrate(team_members(winner))
	if winner == -1:
		center_label.text = "Ничья"
	else:
		var n := _team_name(winner)
		if team_members(winner) == [multiplayer.get_unique_id()]:
			center_label.text = "Вы выиграли раунд!"
		else:
			center_label.text = tr("%s %s раунд") % [n, tr("выигрывают") if team_members(winner).size() > 1 and n != tr("Ваша команда") else tr("выигрывает")]
		if score_mode():
			center_label.text = score_mode().result_text(winner)
		elif int(f.get(winner, 0)) > 0:
			center_label.text = "Бой за вами!" if team_members(winner).has(multiplayer.get_unique_id()) else tr("Бой выигрывает %s") % n
			if fights_to_win() - int(f[winner]) == 1:
				center_label.text = tr(center_label.text) + "\n" + tr("Ещё один такой бой — и раунд")
	if race.on and race.kind != "":
		center_label.text = race.round_text(winner)
	_update_duel_hud()


@rpc("authority", "call_local", "reliable")
func rpc_show_pick(picks: Dictionary) -> void:
	if _quick_spectator():
		return
	phase = Phase.PICK
	pending_picks = picks
	race.hide_gp_table()
	pick_view = {}
	for id in picks:
		pick_view[id] = [picks[id], ""]
	center_label.text = ""
	for c in pick_row.get_children():
		pick_row.remove_child(c)
		c.queue_free()
	var me := multiplayer.get_unique_id()
	if picks.has(me):
		var options: Array = picks[me]
		open_card_screen(options, "Обучение — выберите карточку" if tutorial.on else (score_mode().pick_title() if score_mode() else ("Карточка перед первым боем" if round_num == 0 else "Раунд проигран — выберите карточку")), "duel", func(i: int) -> void: rpc_request_pick.rpc_id(1, i))
		if autopilot:
			get_tree().create_timer(0.5).timeout.connect(func() -> void: rpc_request_pick.rpc_id(1, rng.randi_range(0, options.size() - 1)))
	else:
		_show_others_picks()


@rpc("any_peer", "call_local", "reliable")
func rpc_request_pick(idx: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	_host_apply_pick(sender, idx)


## Случайная карточка из предложенных: за бота или вышедшего игрока.
func _host_pick_any(id: int) -> void:
	_host_apply_pick(id, rng.randi_range(0, maxi(0, pending_picks.get(id, []).size() - 1)))


func _host_apply_pick(picker: int, idx: int) -> void:
	if phase != Phase.PICK or not pending_picks.has(picker):
		return
	var opts: Array = pending_picks[picker]
	if idx < 0 or idx >= opts.size():
		return
	pending_picks.erase(picker)
	rpc_card_applied.rpc(picker, opts[idx])
	if tutorial.on:
		tutorial.on_pick_done()
	if pending_picks.is_empty():
		var gen := world_gen
		var tok := _round_tok
		# тем, кто смотрит на чужой выбор, нужно успеть прочитать взятую карточку
		var watched := players.any(func(x): return x != picker and not ai_driven(x))
		await get_tree().create_timer(1.5 if watched else 0.8).timeout
		if mode == "duel" and phase != Phase.MENU and gen == world_gen and tok == _round_tok:
			_host_next_round()


@rpc("authority", "call_local", "reliable")
func rpc_card_applied(picker: int, card_id: String) -> void:
	if _quick_spectator() or not stats.has(picker):
		return
	Cards.apply(stats[picker], card_id)
	if not cards_taken.has(picker):
		cards_taken[picker] = []
	cards_taken[picker].append(card_id)
	pending_picks.erase(picker)
	if picker == multiplayer.get_unique_id():
		progress.event("card")
		if card_id.begins_with("syn_"):
			progress.event("synergy")
	if pick_view.has(picker):
		pick_view[picker][1] = card_id
	if picker == multiplayer.get_unique_id():
		if pending_picks.is_empty():
			pick_panel.visible = false
		else:
			_show_others_picks()
	else:
		_mark_others_picks()
	if not pick_panel.visible:   # иначе взятая карточка отмечена на экране, а надпись просвечивает под ней
		center_label.text = "%s: «%s»" % [_player_name(picker), tr(Cards.get_card(card_id)["name"])]
	if picker == multiplayer.get_unique_id():
		Sfx.play("card_pick")
	if autotest:
		print(tr("[autotest] %s взял %s") % [picker, card_id])
	_update_duel_hud()


@rpc("authority", "call_local", "reliable")
func rpc_match_over(winner: int) -> void:
	if _quick_spectator():
		return
	phase = Phase.MATCH_OVER
	if tutorial.on:
		center_label.text = ""
		tutorial.on_match_over()
		over_label.text = tr("Обучение пройдено!") + _award_xp(20)
		first_btn.visible = true
		Sfx.play("victory")
		rematch_btn.visible = false
		lobby_back_btn.visible = false
		continue_btn.visible = false
		over_wait.visible = false
		over_panel.visible = true
		if autotest:
			print("[tutorial] DONE")
			_autotest_end()
		return
	recap.host_send()
	center_label.text = ""
	pick_panel.visible = false
	_cs_opts = []
	if race.on and race.kind == "gp" and not tour.on:
		race.hide_gp_table()
		var rank: Array = race.gp_rank()
		var me_cup: bool = not rank.is_empty() and rank[0] == multiplayer.get_unique_id()
		Sfx.play("victory" if me_cup else "defeat")
		over_label.text = race.cup_text() + _match_result(me_cup, 15 + int(race.gp_points.get(multiplayer.get_unique_id(), 0)) + (30 if me_cup else 0), true)
		_set_winners(rank.slice(0, 3))
		_show_over("wins", 0, false)
		if autotest:
			print("[gp] КУБОК %s очки %s" % [rank, race.gp_points])
			_autotest_end()
		return
	var score := "%d : %d" % [wins.get(0, 0), wins.get(1, 0)]
	if is_ffa():
		var parts: Array = []
		for t in team_ids():
			parts.append("%s: %d" % [_team_name(t), int(wins.get(t, 0))])
		score = "   ".join(parts)
	over_label.text = (tr("%s — победа в матче!\n%s") % [_team_name(winner), score]) if winner != -1 else tr("Ничья!") + "\n" + score
	var me_won: bool = teams.get(multiplayer.get_unique_id(), -1) == winner
	Sfx.play("victory" if me_won else "defeat")
	over_label.text += _match_result(me_won, 15 + wins.get(teams.get(multiplayer.get_unique_id(), 0), 0) * 5 * fights_to_win() + (30 if me_won else 0), winner != -1)
	_set_winners(team_members(winner) if winner != -1 else [])
	_show_over("wins", int(wins.values().max()))
	if tour.on:
		tour.match_done()
		return
	if quick:
		over_label.text += tr("\n\nНовый матч начнётся через 12 с")
		if multiplayer.is_server():
			get_tree().create_timer(12.0).timeout.connect(_quick_next_match)
	if autotest:
		print("[autotest] MATCH OVER winner_team=%s wins=%s rounds=%d" % [winner, wins, round_num])
		_autotest_end()



func show_arena_over(order: Array) -> void:
	phase = Phase.MATCH_OVER
	recap.host_send()
	center_label.text = ""
	var lines: Array = [tr("Время вышло!") if arena.time_left <= 0.0 else tr("Матч окончен!"), ""]
	if arena.submode == "siege":
		var w: Array = arena.siege.team_wins
		lines[0] = tr("Матч окончен!")
		var top := -1
		var topv := -1
		for t in w.size():
			if int(w[t]) > topv:
				topv = int(w[t])
				top = t
			elif int(w[t]) == topv:
				top = -1
		var who: String = tr("Вы победили!") if top >= 0 and arena.siege.solo and top == int(teams.get(multiplayer.get_unique_id(), -1)) else tr("Ничья!") if top < 0 else ((tr("Победил %s!") if arena.siege.solo else tr("Победили %s!")) % (arena.siege.team_name(top) if arena.siege.solo else (tr(arena.siege.TEAM_NAMES[top]) if TranslationServer.get_locale().begins_with("en") else tr(arena.siege.TEAM_NAMES[top]).to_lower())))
		lines[1] = "%s  (%s)\n" % [who, arena.siege.wins_text()]
		arena.siege.stop()
	if arena.submode == "poly" and arena.poly.teams_on:
		var tt: Array = arena.poly.team_totals()
		lines[1] = tr("%s  (оранжевые %d : %d синие)\n") % [tr("Победили оранжевые!") if tt[0] > tt[1] else (tr("Победили синие!") if tt[1] > tt[0] else tr("Ничья!")), tt[0], tt[1]]
	for i in order.size():
		var id: int = order[i]
		lines.append(tr("%d. %s — %d очков, %d уничтожено") % [i + 1, _player_name(id), arena.score[id], arena.kills[id]])
	over_label.text = "\n".join(lines)
	var me := multiplayer.get_unique_id()
	var won_a: bool = order.size() > 0 and order[0] == me
	var draw := false
	if arena.submode == "siege":
		var sw: Array = arena.siege.team_wins
		var mt := int(teams.get(me, 0))
		won_a = true
		for t in sw.size():
			if t != mt and int(sw[t]) >= int(sw[mt]):
				won_a = false
		draw = sw.count(sw.max()) > 1
	elif arena.submode == "poly" and arena.poly.teams_on:
		var pt: Array = arena.poly.team_totals()
		won_a = pt[int(teams.get(me, 0))] > pt[1 - int(teams.get(me, 0))]
		draw = pt[0] == pt[1]
	Sfx.play("victory" if won_a else "defeat")
	over_label.text += _match_result(won_a, 10 + int(arena.score.get(me, 0)) / 8 + int(arena.kills.get(me, 0)) * 3, not draw)
	_set_winners([] if draw or order.is_empty() or arena.submode == "siege" or (arena.submode == "poly" and arena.poly.teams_on) else [order[0]])
	if arena.submode == "siege":
		_show_over("wins", int(arena.siege.team_wins.max()))
	else:
		_show_over("time", 0)
	if tour.on:
		tour.match_done()
		return
	if autotest and arena.submode == "poly":
		for id in order:
			print(tr("[polystat] %d ур.%d опыт %d классы %s прокачка %s команда %s") % [id, arena.level.get(id, 0), arena.score.get(id, 0), arena.poly.classes.get(id, []), arena.poly.stat_lv.get(id, []), teams.get(id, -1)])
		if arena.poly.teams_on:
			print("[polystat] команды ", arena.poly.team_totals())
		print("[polystat] столкновений пуль ", arena.poly.clash_count)
	if autotest:
		print("[autotest] ARENA OVER ", lines)
		for id in order:
			print("[arenastat] %s %d %d" % [stats.get(id, {}).get("class", "-"), arena.score[id], arena.kills[id]])
			print("[arenacards] ", JSON.stringify({"place": order.find(id), "kills": arena.kills[id], "lvl": arena.level.get(id, 0), "cards": cards_taken.get(id, [])}))
		_autotest_end()


func _round_table() -> String:
	var ids: Array = arena.score.keys()
	ids.sort_custom(func(a, b): return int(arena.round_wins.get(a, 0)) * 100000 + int(arena.score[a]) > int(arena.round_wins.get(b, 0)) * 100000 + int(arena.score[b]))
	var lines: Array = []
	for id in ids:
		var pc: Array = arena.perm.get(id, [])
		lines.append(tr("%s — побед: %d   очки за раунд: %d   постоянных карточек: %d") % [_player_name(id), int(arena.round_wins.get(id, 0)), int(arena.score[id]), pc.size()])
	return "\n".join(lines)


func show_round_over(winner: int, no: int) -> void:
	phase = Phase.MATCH_OVER
	over_panel.visible = false  # после «Продолжить» возвращаемся сюда с экрана итогов
	recap_panel.visible = false
	center_label.text = ""
	death_label.text = ""
	offer_hint.text = ""
	_set_pause(false)
	round_waiting = arena.perm_offers.keys() if multiplayer.is_server() else []
	var me := multiplayer.get_unique_id()
	round_title.text = tr("Раунд %d — вы победили!") % no if winner == me else tr("Раунд %d — победил %s!") % [no, _player_name(winner)]
	if arena.limit_hit():
		round_title.text += "\n" + tr("Набрано побед: %d — матч выигран!") % int(arena.round_wins.values().max())
	elif rules.lim("wins", 0) > 0:
		round_title.text += "\n" + tr("Играем до %d побед") % rules.lim("wins", 0)
	Sfx.play("victory" if winner == me else "defeat")
	celebrate([winner])
	round_panel.visible = true
	refresh_round_panel()
	if autotest:
		print("[autotest] ROUND %d OVER winner=%s wins=%s t=%ds perm=%s" % [no, winner, arena.round_wins, int(arena.cur_len - arena.time_left), arena.perm])
		if multiplayer.is_server():
			get_tree().create_timer(1.5).timeout.connect(func() -> void:
				if no < 3 and not arena.limit_hit():
					arena.host_next_round()
				else:
					arena.host_finish_rounds())


func refresh_round_panel() -> void:
	if round_panel == null or not round_panel.visible:
		return
	round_label.text = _round_table()
	for c in round_cards.get_children():
		round_cards.remove_child(c)
		c.queue_free()
	if false:
		pass
	else:
		var wait_names: Array = []
		for id in round_waiting:
			wait_names.append(_player_name(id))
		round_status.text = ("Ещё выбирают карточку: " + ", ".join(wait_names) + "\n" if wait_names.size() > 0 else "") + \
			("Играем дальше или заканчиваем?" if multiplayer.is_server() else "Хост решает, играть ли дальше")
	var hit: bool = arena.limit_hit()
	round_next_btn.text = _continue_text("wins", int(arena.round_wins.values().max())) if hit else tr("Следующий раунд")
	round_finish_btn.text = "Итоги матча" if hit else "Закончить матч"
	round_next_btn.visible = multiplayer.is_server() and not (rules.locked and hit)
	round_finish_btn.visible = multiplayer.is_server() and not rules.locked
	round_lobby_btn.visible = is_net_host()


func hide_round_panel() -> void:
	if round_panel:
		round_panel.visible = false


func show_rounds_final(no: int) -> void:
	phase = Phase.MATCH_OVER
	recap.host_send()
	center_label.text = ""
	var ids: Array = arena.score.keys()
	var best := -1
	for id in ids:
		best = maxi(best, int(arena.round_wins.get(id, 0)))
	var champs: Array = []
	for id in ids:
		if int(arena.round_wins.get(id, 0)) == best:
			champs.append(_player_name(id))
	var lines: Array = [tr("Матч окончен после %d раундов") % no, tr("Чемпион: ") + ", ".join(champs), ""]
	ids.sort_custom(func(a, b): return int(arena.round_wins.get(a, 0)) > int(arena.round_wins.get(b, 0)))
	for id in ids:
		lines.append(tr("%s — побед в раундах: %d") % [_player_name(id), int(arena.round_wins.get(id, 0))])
	over_label.text = "\n".join(lines)
	var me := multiplayer.get_unique_id()
	var won := int(arena.round_wins.get(me, 0)) == best
	Sfx.play("victory" if won else "defeat")
	over_label.text += _match_result(won, 10 + no * 12 + int(arena.round_wins.get(me, 0)) * 15, champs.size() == 1)
	_set_winners(ids.filter(func(id): return int(arena.round_wins.get(id, 0)) == best))
	_show_over("wins", best)
	if autotest:
		print("[autotest] ROUNDS FINAL ", lines)
		_autotest_end()


func show_coop_over(w: int, order: Array, how: int) -> void:
	phase = Phase.MATCH_OVER
	recap.host_send()
	center_label.text = ""
	var lines: Array = [[tr("Оборона пала на волне %d"), tr("Оборона выстояла! Отбито волн: %d"), tr("Оборона закончена на волне %d")][how] % w, ""]
	progress.record("best_wave", w)
	for id in order:
		lines.append(tr("%s — уничтожено врагов: %d") % [_player_name(id), arena.kills[id]])
	over_label.text = "\n".join(lines)
	var me := multiplayer.get_unique_id()
	Sfx.play("victory" if how == 1 else "defeat")
	over_label.text += _match_result(how == 1, 10 + w * 8 + int(arena.kills.get(me, 0)) * 2)
	_show_over("waves", w, how != 0)
	if autotest:
		print("[autotest] COOP OVER ", lines)
		_autotest_end()


## how: 0 — погибли все, 1 — поход пройден, 2 — матч закончил хост.
func show_trek_over(how: int) -> void:
	phase = Phase.MATCH_OVER
	recap.host_send()
	center_label.text = ""
	var tk: Node = arena.trek
	var done: int = tk.acts_done(how)
	var lines: Array = [[tr("Поход окончен: акт %d, %s") % [tk.act, tk.fight_title()], tr("Поход пройден! Актов: %d") % done, tr("Поход закончен на акте %d") % tk.act][how],
		tr("боёв выиграно: %d") % tk.won_fights, ""]
	progress.record("best_trek", done)
	for id in arena.ranking():
		lines.append(tr("%s — уничтожено врагов: %d") % [_player_name(id), arena.kills[id]])
	over_label.text = "\n".join(lines)
	Sfx.play("victory" if how == 1 else "defeat")
	if how == 1:
		var was: int = rules.open_danger()
		progress.trek_done(done, tk.team().size() == 1, tk.deaths == 0, tk.danger)
		if rules.open_danger() > was:
			over_label.text += "\n" + tr("Открыта новая сложность «Похода»: %s (%s)") % [tr(tk.DANGERS[was][0]), tr(tk.DANGERS[was][1])]
	over_label.text += _match_result(how == 1, int((10 + tk.won_fights * 7 + done * 25) * (1.0 + tk.DANGER_XP * (tk.danger - 1))))
	_show_over("acts", done, how != 0)
	if autotest:
		print("[autotest] TREK OVER ", lines)
		_autotest_end()


## Итог матча в профиль. Продолженный матч — тот же самый (rules.match_id): победа, рейтинг и «сыгран матч»
## засчитываются на первом финише, а потом добавляется только опыт сверх уже полученного.
func _match_result(won: bool, amount: int, rated: bool = true) -> String:
	var last: Dictionary = Profile.last_result
	var again: bool = rules.match_id != 0 and int(last.get("id", 0)) == rules.match_id
	var had: int = int(last.get("xp", 0)) if again else 0
	if not again:
		progress.match_end(won, rated)
	Profile.last_result = {"id": rules.match_id, "xp": maxi(had, amount)}
	if autotest:
		print("[autotest] RESULT match=%d again=%s won=%s matches=%d wins=%d" % [rules.match_id, again, won, int(Profile.stats.get("match", 0)), int(Profile.stats.get("win", 0))])
	return _award_xp(maxi(0, amount - had), shop.match_tokens(maxi(0, amount - had)))


## Кнопки экрана итогов. key и reached — предел режима и сколько уже набрано.
## Чьи танки празднуют в итогах матча. Итоги могут прийти и раньше, и позже победителя.
func _set_winners(ids: Array) -> void:
	match_winners = ids
	if is_instance_valid(recap_show):
		recap_show.show_ids(ids)


func _show_over(key: String, reached: int, can_continue: bool = true) -> void:
	var host := multiplayer.is_server()
	rematch_btn.visible = host and not quick
	lobby_back_btn.visible = is_net_host() and not quick
	can_continue = can_continue and not quick and not rules.locked
	continue_btn.visible = host and can_continue
	continue_btn.text = _continue_text(key, reached)
	over_wait.visible = not host and not quick
	over_wait.text = "Хост решает: играть дальше или закончить" if can_continue else "Ждём, что выберет хост"
	# таблица на 6–8 танков и все кнопки должны поместиться в 720 точек высоты
	over_label.add_theme_font_size_override("font_size", clampi(215 / (over_label.text.count("\n") + 1), 14, OVER_FONT))
	over_panel.visible = true


func _continue_text(key: String, reached: int) -> String:
	var now: int = rules.lim(key, 0)
	if key == "time":
		return tr("Продолжить ещё %d мин") % now if now > 0 and arena.time_over() else tr("Продолжить матч")
	if now == 0 or reached < now:
		return tr("Продолжить матч")
	var next: int = rules.next_limit(key, reached)
	if key == "acts":
		return tr("Дальше: до акта %d") % next
	if key == "waves":
		return tr("Продолжить до волны %d") % next
	return (tr("Продолжить до %d голов") if football.on and mode == "duel" else tr("Продолжить до %d побед")) % next


## Все: итоги закрываются, матч идёт дальше.
func close_over() -> void:
	over_panel.visible = false
	recap_panel.visible = false
	center_label.text = ""
	flash_text(tr("Играем дальше!"), 1.6)


@rpc("authority", "call_local", "reliable")
func rpc_continue() -> void:
	if phase != Phase.MATCH_OVER:
		return  # вернувшийся и ждущий получит снимок
	close_over()
	phase = Phase.ROUND_END
	_update_duel_hud()


## Хост: «Продолжить» на экране итогов.
func host_continue() -> void:
	if not multiplayer.is_server() or phase != Phase.MATCH_OVER or quick or rules.locked:
		return
	_round_tok += 1
	if mode == "arena":
		arena.host_continue()
		return
	var top: int = wins.values().max()
	if wins_to_win() > 0 and top >= wins_to_win():
		rules.host_extend("wins", top)
	rpc_continue.rpc()
	rejoin.host_resume_waiting()
	if not pending_picks.is_empty():
		_host_show_picks()
	elif _due_winner != -1:
		_host_offer_picks(_due_winner)
	else:
		_host_next_round()


func can_finish() -> bool:
	return multiplayer.is_server() and not quick and not rules.locked and not tutorial.on \
		and phase in [Phase.COUNTDOWN, Phase.FIGHT, Phase.ROUND_END, Phase.PICK]


## Хост: закончить матч прямо сейчас и показать итоги (меню паузы).
func host_finish_match() -> void:
	if not can_finish():
		return
	_round_tok += 1
	if mode == "arena":
		arena.host_finish()
		return
	round_over_sent = true
	var top: int = wins.values().max()
	rpc_match_over.rpc(wins.find_key(top) if wins.values().count(top) == 1 else -1)


var last_xp := ""   # строка опыта за последний матч: её показывает турнир


## Опыт профиля за матч. Возвращает строку для экрана итогов.
func _award_xp(amount: int, tokens := 0) -> String:
	var opened: Array = Profile.add_xp(amount)
	var txt := tr("\n\n+%d опыта · уровень профиля %d") % [amount, Profile.level()]
	if tokens > 0:
		txt += tr(" · жетоны: +%d") % tokens
	if opened.size() > 0:
		txt += "\nОткрыто: " + ", ".join(opened)
	last_xp = txt.strip_edges()
	if opened.size() > 0:
		profiles[multiplayer.get_unique_id()] = Profile.public_info()
	if autotest:
		print("[autotest] profile +%d xp, +%d tokens, level %d, opened %s" % [amount, tokens, Profile.level(), opened])
	return txt


func _player_name(id: int) -> String:
	if id == multiplayer.get_unique_id():
		return tr("Вы")
	return names.get(id, tr("Бот") if is_bot(id) else tr("Противник"))


# ---------- Сеть и лобби ----------

func _on_host_ip() -> void:
	Net.leave()
	Net.host_enet()


func _diag_on() -> void:
	diag.panel.visible = true


func _start_netlog() -> void:
	Engine.time_scale = 1.0
	var t := Timer.new()
	t.wait_time = 0.1
	t.ignore_time_scale = true
	t.autostart = true
	add_child(t)
	t.timeout.connect(func() -> void:
		if tanks.is_empty():
			return
		var parts: Array = []
		for id in tanks:
			var tk: Node2D = tanks[id]
			if is_instance_valid(tk):
				parts.append("%d:%.1f:%.1f" % [id, tk.position.x, tk.position.y])
		print("[nl] %d %d %s" % [Time.get_unix_time_from_system() * 1000.0, multiplayer.get_unique_id(), " ".join(parts)]))


func _on_join_ip() -> void:
	Net.leave()
	var addr := ip_edit.text.strip_edges()
	if Net.relay_available() and Net.is_code(addr):   # код комнаты; так же работает «Вернуться в матч»
		join_room(addr)
		return
	if addr == "":
		addr = "127.0.0.1"
	if addr.is_valid_int() and addr.length() >= 15:
		# длинное число — это код Steam-лобби (запасной путь, если не открылся оверлей Steam)
		Net.join_steam_lobby(int(addr))
		_show_lobby(false)
		return
	if Net.join_enet(addr):
		_show_lobby(false)


func _on_hosting_started() -> void:
	if quick:
		_quick_start_host()
		return
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	_show_lobby(true)


## Отказ подключившемуся: объясняем причину и отключаем.
func _kick(id: int, reason: String) -> void:
	rpc_kicked.rpc_id(id, reason)
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(Net.api.real(id)).peer_disconnect_later()
	else:
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer and multiplayer.get_peers().has(id):
				multiplayer.multiplayer_peer.disconnect_peer(Net.api.real(id)))


func _on_peer_connected(id: int) -> void:
	diag.log_event(tr("Подключился игрок id %d") % id)
	if not multiplayer.is_server():
		return
	Net.tune_timeout(id)
	if quick and phase != Phase.WAITING:
		_quick_enqueue(id)
		return
	if phase != Phase.WAITING:
		rejoin.hold(id)  # матч уже идёт: пустим, если это вернулся его участник
		return
	if names.size() >= MAX_PLAYERS:
		# мест нет: объясняем и отключаем
		rpc_kicked.rpc_id(id, tr("В лобби нет мест (максимум %d).") % MAX_PLAYERS)
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			# отключить сразу после отправки причины
			(multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(Net.api.real(id)).peer_disconnect_later()
		else:
			get_tree().create_timer(0.5).timeout.connect(func() -> void:
				if multiplayer.multiplayer_peer and multiplayer.get_peers().has(id):
					multiplayer.multiplayer_peer.disconnect_peer(Net.api.real(id)))
		return
	names[id] = tr("Игрок %d") % (id % 1000)
	rpc_lobby.rpc(names, profiles)


@rpc("any_peer", "reliable")
func rpc_register_profile(info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var ver := str(info.get("ver", ""))
	if ver != Profile.GAME_VERSION:
		diag.log_event(tr("Отказ id %d: версия %s, у хоста %s") % [sender, ver if ver != "" else tr("старая"), Profile.GAME_VERSION])
		names.erase(sender)
		profiles.erase(sender)
		_kick(sender, tr("Разные версии игры: у хоста v%s, у вас %s.\nСкачайте одну и ту же сборку и подключитесь снова.") % [Profile.GAME_VERSION, ("v" + ver) if ver != "" else tr("старая версия")])
		rpc_lobby.rpc(names, profiles)
		return
	if rejoin.on_register(sender, info):
		return
	_lobby_accept(sender, info)


func _lobby_accept(sender: int, info: Dictionary) -> void:
	var ver := str(info.get("ver", ""))
	if quick_queue.has(sender):
		var qn := str(info.get("name", "Игрок")).substr(0, 24)
		quick_profiles[sender] = {"name": qn, "color": str(info.get("color", "ffffff")), "skin": str(info.get("skin", "plain")),
			"cards": info.get("cards", []), "classes": info.get("classes", []), "ver": ver, "cos": LookScript.clean(info.get("cos", {})),
			"rt": clampi(int(info.get("rt", 1000)), 100, 4000), "st": _clean_st(info.get("st", {}))}
		return
	if names.has(sender):
		var n := str(info.get("name", "Игрок")).substr(0, 24)
		names[sender] = n
		profiles[sender] = {"name": n, "color": str(info.get("color", "ffffff")), "skin": str(info.get("skin", "plain")),
			"cards": info.get("cards", []), "classes": info.get("classes", []), "ver": ver, "cos": LookScript.clean(info.get("cos", {})),
			"rt": clampi(int(info.get("rt", 1000)), 100, 4000), "st": _clean_st(info.get("st", {}))}
		rpc_lobby.rpc(names, profiles)


@rpc("authority", "call_local", "reliable")
func rpc_lobby(p_names: Dictionary, p_profiles: Dictionary) -> void:
	if not multiplayer.is_server() and p_profiles.has(1) and str(p_profiles[1].get("ver", "")) != Profile.GAME_VERSION:
		# хост со старой/другой сборкой (он сам не умеет проверять версию) — уходим с понятным сообщением
		var hv := str(p_profiles[1].get("ver", ""))
		_kick_reason = tr("Разные версии игры: у хоста %s, у вас v%s.\nСкачайте одну и ту же сборку и подключитесь снова.") % [("v" + hv) if hv != "" else tr("старая версия"), Profile.GAME_VERSION]
		Net.leave()
		_on_server_disconnected()
		return
	names = p_names
	profiles = p_profiles
	if phase == Phase.MENU or phase == Phase.WAITING:
		_show_lobby(multiplayer.is_server())
	_refresh_lobby()
	if multiplayer.is_server() and autostart_mode != "" and names.size() >= autostart_players:
		var m := autostart_mode
		autostart_mode = ""
		get_tree().create_timer(0.5).timeout.connect(_autostart.bind(m))


func _autostart(m: String) -> void:
	match m:
		"arena": _lobby_start_arena()
		"coop": _lobby_start_coop()
		"trek": _lobby_start_trek()
		"teams": _lobby_start_teams()
		"ffa": _lobby_start_ffa()
		"poly": _lobby_start_poly()
		"siege": _lobby_start_siege()
		"race": _lobby_start_race()
		"football": _lobby_start_football()
		"hill": _lobby_start_hill()
		"cannon": _lobby_start_cannon()
		"tour": tour.host_start(_lobby_humans())
		"roulette": tour.host_start(_lobby_humans(), true)
		_: _lobby_start_duel()


func _on_peer_disconnected(id: int) -> void:
	diag.log_event(tr("Отключился игрок %s (id %d)") % [str(names.get(id, "?")), id])
	if not multiplayer.is_server():
		return
	rejoin.on_peer_gone(id)
	if quick_queue.has(id):
		quick_queue.erase(id)
		quick_profiles.erase(id)
		return
	if phase == Phase.WAITING:
		names.erase(id)
		profiles.erase(id)
		rpc_lobby.rpc(names, profiles)
	elif phase != Phase.MENU and players.has(id):
		# игрок вышел посреди матча: его танк доигрывает бот, матч не обрывается
		rpc_player_left.rpc(id)
		if mode == "duel" and pending_picks.has(id):
			_host_pick_any(id)
		if mode == "arena" and arena.pending.has(id):
			for opts in arena.pending[id]:
				arena.rpc_arena_card.rpc(id, opts[rng.randi_range(0, opts.size() - 1)])
			arena.pending[id] = []
		tour.broadcast()


@rpc("authority", "call_local", "reliable")
func rpc_player_left(id: int) -> void:
	takeover[id] = true
	var n: String = names.get(id, "Игрок")
	names[id] = n + " (бот)"
	if tanks.has(id):
		tanks[id].use_ai = multiplayer.is_server()
		tanks[id].display_name = names[id]
	if race.on and race.next_cp.has(id):
		race.ai_idx[id] = race.cps()[race.next_cp[id]]  # бот едет к текущему чекпоинту, а не к началу трассы
	flash_text(tr("%s вышел, его танк ведёт бот") % n)
	if mode == "arena":
		refresh_arena_hud()
	else:
		_update_duel_hud()


@rpc("authority", "reliable")
func rpc_kicked(reason: String) -> void:
	_kick_reason = reason


func _on_connected_to_server() -> void:
	Net.tune_timeout(1)
	lobby_status.text = "Подключено. Ждём, пока хост начнёт игру."
	var info := Profile.public_info()
	info["uid"] = Profile.uid  # только хосту: public_info() видят все
	rpc_register_profile.rpc_id(1, info)


func _on_connection_failed() -> void:
	_back_to_menu(Net.relay_error if Net.relay_error != "" else "Не удалось подключиться: хост недоступен или матч уже идёт.")
	Net.relay_error = ""


## Комната по интернету: пустой код — создать свою.
func join_room(code: String, direct := true) -> void:
	Net.leave()
	if code == "":
		Net.host_relay(Net.room_public)
	elif Net.join_relay(code, direct):
		_show_lobby(false)


## Друг прислал ссылку: что бы ни было открыто, идём к нему в комнату.
func join_by_link(code: String) -> void:
	close_windows()
	if online_view != null:
		online_view.visible = false
	Net.leave()
	_show_menu("")
	join_room(code)


## Кнопка в лобби: приглашение Steam или код комнаты (касание копирует).
func _on_invite() -> void:
	if Net.mode == "relay":
		DisplayServer.clipboard_set(Net.room_code)
		lobby_status.text = "Код скопирован. Отправьте его друзьям: «Играть онлайн», затем «Войти по коду»."
	else:
		Net.invite_friend()


var _room_t := 0.0


## Хост комнаты раз в секунду обновляет строку в списке открытых игр (отправка — только если что-то изменилось).
func _tick_room(delta: float) -> void:
	_room_t += delta / Engine.time_scale
	if Net.mode != "relay" or _room_t < 1.0:
		return
	_room_t = 0.0
	Net.room_meta({"name": my_name(), "mode": MENU_MODES[lobby_mode][0], "n": _lobby_humans().size(), "max": MAX_PLAYERS, "open": phase == Phase.WAITING})


func _on_server_disconnected() -> void:
	var msg := _kick_reason if _kick_reason != "" else (tr("Связь с хостом пропала. Если матч ещё идёт, нажмите «Вернуться в матч».") if rejoin.available() else tr("Хост отключился."))
	if Net.mode == "relay" and Net.room_mine:
		msg = tr("Связь с сервером пропала, комната закрыта. Создайте новую.")
	_kick_reason = ""
	if autotest or Net.relay_test:
		print("[autotest] disconnected: ", msg)
	_back_to_menu(msg)


func _lobby_humans() -> Array:
	var ids: Array = names.keys().filter(func(i): return not is_bot(i))
	ids.sort()
	return ids


## Какие настройки есть у режима (индекс в MENU_MODES).
const MODE_OPTS := [
	["bots", "skill", "map"],          # Раунды
	["bots", "skill", "format"],       # Арена
	["allies", "skill"],               # Оборона
	["skill", "map"],                  # Дуэль (в лобби — без ботов)
	["bots", "skill", "map"],          # 2 на 2
	["poly_teams", "bots", "skill"],   # Полигон
	["siege_solo", "bots", "skill"],   # Штурм
	["race_kind", "race_track", "bots", "skill"],   # Гонки
	["bots", "skill"],                 # Футбол
	["bots", "skill"],                 # Царь горы
	["cannon_turns", "bots", "skill"], # Канонада
	["allies", "skill"],               # Поход
]
const OPT_CAPTIONS := {"bots": "Боты", "allies": "Боты-союзники", "skill": "Сложность ботов", "map": "Карта",
	"format": "Формат", "poly_teams": "Команды", "siege_solo": "Базы", "cannon_turns": "Ходы",
	"race_kind": "Формат гонки", "race_track": "Трасса"}
const MODE_NOTES := [
	"2–3 игрока, боты добирают до 3. Последний выживший выигрывает бой, проигравшие раунд берут карточку.",
	"До 6 танков на большой карте. Энергия → уровни → карточки, на 5-м уровне класс.",
	"Все вместе против волн. Каждая 5-я волна — босс.",
	"Ровно 2 игрока. Проигравший раунд берёт карточку.",
	"Две команды по двое; если людей меньше — боты в пару.",
	"Фигуры дают опыт, 8 характеристик и дерево классов до 45 уровня.",
	"Стройка базы между раундами, в бою — украсть флаг врага.",
	"Круги по чекпоинтам, без стрельбы — только предметы из капсул.",
	"Две команды, боты добирают до 2 на 2. Уничтоженный танк вернётся через 3 секунды — решают только голы.",
	"До 4 танков, каждый сам за себя. Очко за секунду на горе. Пока на горе соперник, очков нет никому.",
	"До 4 танков, «авто» — вдвоём с ботом. Ходы по очереди или залпом: все целятся вместе, снаряды летят разом, ждать никого не нужно.",
	"От одного до троих, все вместе. Карточки и запчасти копятся до конца; погибли все — поход начинается заново.",
]


## Панель настроек режима: заголовок и «плитки» (подпись + кнопка-значение).
## Показываются только плитки выбранного режима.
func _build_mode_opts(parent: Control, solo: bool) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.custom_minimum_size = Vector2(760 if solo else 880, 0)
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.BG, 0.92), Color(1, 1, 1, 0.12), 12, 1, 16, 12))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := UiTheme.section("", 19)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	# все плитки (настройки режима и правила) — одной сеткой, ряды по центру
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 10)
	box.add_child(row)
	var tile_w := 170.0 if solo else 158.0
	var note := _make_label(15)
	note.modulate = Color(1, 1, 1, 0.6)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(700 if solo else 840, 0)
	box.add_child(note)
	var tiles := {}
	var btns := {}
	for key in ["poly_teams", "siege_solo", "cannon_turns", "race_kind", "race_track", "format", "bots", "allies", "skill", "map"]:
		var t := VBoxContainer.new()
		t.add_theme_constant_override("separation", 4)
		var cap := _make_label(14)
		cap.text = OPT_CAPTIONS[key]
		cap.modulate = Color(1, 1, 1, 0.6)
		t.add_child(cap)
		var b := Button.new()
		b.custom_minimum_size = Vector2(tile_w, 42)
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 17)
		b.draw.connect(UiFit.fit_font.bind(b))
		b.pressed.connect(_cycle_opt.bind(key, solo))
		t.add_child(b)
		row.add_child(t)
		tiles[key] = t
		btns[key] = b
		if key == "map":
			b.set_meta("short", true)
			map_btns.append(b)
	var rule_tiles: Dictionary = rules.build_tiles(row, _refresh_settings, func() -> int: return setup_mode if solo else lobby_mode, tile_w)
	box.move_child(note, -1)
	return {"panel": panel, "head": head, "note": note, "rules": rule_tiles, "tiles": tiles, "btns": btns, "solo": solo}


func _cycle_opt(key: String, solo: bool) -> void:
	match key:
		"bots":
			if solo:  # одному без ботов не с кем играть: авто → 1…5 → авто
				bot_setting = 1 if bot_setting < 1 else (bot_setting + 1 if bot_setting < 5 else -1)
			else:
				bot_setting = bot_setting + 1 if bot_setting < 5 else -1
		"allies":
			bot_setting = clampi(bot_setting, 0, 3)
			bot_setting = (bot_setting + 1) % 4
		"skill":
			if bot_auto:
				bot_skill = 0
			elif bot_skill < 2:
				bot_skill += 1
			else:
				bot_auto = true
		"format":
			arena_format = (arena_format + 1) % 5
		"poly_teams":
			arena.poly_teams = not arena.poly_teams
		"siege_solo":
			arena.siege_solo = not arena.siege_solo
		"cannon_turns":
			cannon_salvo = not cannon_salvo
		"race_kind":
			race_kind = (race_kind + 1) % 3   # на время — только одному; в лобби с друзьями будет Гран-при
		"race_track":
			tt_track = (tt_track + 1) % race.TRACKS.size()
		"map":
			_cycle_map()
	_refresh_settings()


func skill_text() -> String:
	return tr("авто") if bot_auto else tr(SKILL_NAMES[bot_skill])


## Хост, начало матча: «авто» ставит сложность по прошлым матчам этого режима. С друзьями — обычные боты.
func auto_skill() -> void:
	if not bot_auto or autotest or not multiplayer.is_server():
		return
	bot_skill = progress.bot_level(progress.mode_key()) if _solo_match() else 1
	bot_auto = true


func _solo_match() -> bool:
	return players.filter(func(id): return int(id) > 0).size() == 1


func _opts_for(mi: int, solo: bool) -> Array:
	var keys: Array = MODE_OPTS[mi].duplicate()
	if not solo and mi == 3:
		keys.erase("skill")  # дуэль в лобби — только люди
	if mi == 7:
		if race_kind == 2:
			keys = ["race_kind", "race_track"]   # на время: ни ботов, ни соперников
		else:
			keys.erase("race_track")
	return keys


func _refresh_settings() -> void:
	for set in [lobby_opts, setup_opts]:
		if set.is_empty():
			continue
		var solo: bool = set["solo"]
		var mi: int = setup_mode if solo else lobby_mode
		var keys := _opts_for(mi, solo)
		set["head"].text = tr("Настройки режима «%s»") % tr(MENU_MODES[mi][0])
		set["note"].text = MODE_NOTES[mi]
		if rules.group_of(mi) == "trek":   # у телефона подсказок при наведении нет, поэтому правила уровня — в строке под плитками
			var lv: int = rules.limit_for("trek", "danger")
			set["note"].text = tr(MODE_NOTES[mi]) + "\n" + (tr("Сложность «%s»: %s.") % [tr(arena.trek.DANGERS[lv - 1][0]), arena.trek.danger_text(lv)] if lv > 1 else tr("Пройдите три акта, и откроется следующая сложность."))
		for key in set["tiles"]:
			set["tiles"][key].visible = keys.has(key)
		rules.refresh_tiles(set["rules"], mi)
		var bt: Dictionary = set["btns"]
		var bots := bot_setting
		if solo and bots == 0 and not mi in [2, 11]:
			bots = -1
		bt["bots"].text = tr("авто") if bots < 0 else (tr("нет") if bots == 0 else str(bots))
		bt["allies"].text = tr("нет") if bot_setting <= 0 else str(mini(bot_setting, 3))
		bt["skill"].text = skill_text()
		bt["format"].text = [tr("один матч 5 мин"), tr("раунды по 2 мин"), tr("раунды, 1 жизнь"), tr("раунды, 3 жизни"), tr("раунды, 5 жизней")][arena_format]
		bt["poly_teams"].text = tr("2 команды") if arena.poly_teams else tr("каждый сам")
		bt["siege_solo"].text = tr("своя база у каждого") if arena.siege_solo else tr("2 команды")
		bt["cannon_turns"].text = tr("залпом, все вместе") if cannon_salvo else tr("по очереди")
		bt["race_kind"].text = tr(RACE_KINDS[race_kind])
		var tt_name: String = race.TRACKS[tt_track % race.TRACKS.size()]["name"]
		var tt_best: float = float(Profile.race_best.get(tt_name, {}).get("t", 0.0))
		bt["race_track"].text = tr(tt_name) + ("" if tt_best <= 0.0 else " · " + race.fmt_time(tt_best))
		if solo and setup_play_btn:
			setup_play_btn.text = tr("Ехать на время") if mi == 7 and race_kind == 2 else tr("Играть с ботами")
		if mi == 7:
			set["note"].text = [tr("Гран-при: трассы подряд, очки за места (10, 7, 5, 3, 2, 1), в конце — кубок. Карточки за проигранные заезды остаются до конца Гран-при."),
				tr(MODE_NOTES[7]), tr("Один на трассе, без капсул, 3 круга. Полупрозрачный танк — ваш лучший заезд; на чекпоинтах видно, быстрее вы или медленнее.")
				+ ("" if solo else "\n" + tr("Только для одного: если в лобби есть друзья, начнётся Гран-при."))][race_kind]
	if lobby_modes:
		lobby_modes.refresh(lobby_mode)
	if lobby_start_btn:
		lobby_start_btn.text = tr("Начать: %s") % tr(MENU_MODES[lobby_mode][0])
	_refresh_map_btns()
	rules.broadcast()


func _run_menu_test() -> void:
	var bad: int = await menu_modes.self_test()
	bad += await lobby_modes.self_test()
	print("[menu-test] ошибок: %d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


## Любимые или вид значков сменились — обновить выбор режима в меню и лобби и звёздочку в окне режима.
func refresh_mode_menus() -> void:
	menu_modes.refresh()
	lobby_modes.refresh(lobby_mode)
	setup_fav_btn.text = "Убрать из любимых" if Profile.fav_modes.has(setup_mode) else "В любимые"


func _open_mode_setup(mi: int) -> void:
	setup_mode = mi
	setup_title.text = MENU_MODES[mi][0]
	refresh_mode_menus()
	setup_desc.text = tr(MENU_MODES[mi][1]).replace("\n", " ")
	_refresh_settings()
	setup_panel.visible = true


## «Играть с ботами» из окна режима: одиночная игра с выбранными настройками.
func _play_mode_setup() -> void:
	setup_panel.visible = false
	var mi := setup_mode
	if mi == 3:
		_start_bot_match()
		return
	if bot_setting == 0 and not mi in [2, 11]:
		bot_setting = -1
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	call(MENU_MODES[mi][5])


## Сколько ботов добавить, если до полного состава не хватает `missing`.
func bots_to_add(missing: int) -> int:
	return maxi(0, missing) if bot_setting < 0 else mini(bot_setting, maxi(0, missing))


func _lobby_start_duel() -> void:
	var humans := _lobby_humans()
	if humans.size() != 2:
		lobby_status.text = "Дуэль 1 на 1 — ровно на двоих. Втроём выберите «2 на 2» или арену."
		return
	var r := _make_teams(humans, false)
	_start_duel(r[0], r[1])


func _lobby_start_teams() -> void:
	var r := _make_teams(_lobby_humans(), true)
	if r[0].size() < 2:
		lobby_status.text = "Нужно хотя бы двое: позовите друга или включите ботов."
		return
	_start_duel(r[0], r[1])


func _lobby_start_arena() -> void:
	var humans := _lobby_humans()
	# «авто» — добиваем до ARENA_TANKS, как и в игре с ботами; вручную можно поставить больше
	var bots := bots_to_add((arena.ARENA_TANKS if bot_setting < 0 else arena.TOTAL_TANKS) - humans.size())
	if humans.size() + bots < 2:
		lobby_status.text = "На арене нужно хотя бы двое: позовите друга или включите ботов."
		return
	arena.rounds_mode = arena_format > 0
	arena.lives_per_round = ARENA_LIVES[arena_format]
	arena.host_start(humans, "ffa", bots)


func _start_bot_trek() -> void:
	Net.leave()
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	arena.host_start([1], "trek", clampi(bot_setting, 0, 2))


func _lobby_start_trek() -> void:
	var humans := _lobby_humans()
	arena.host_start(humans, "trek", clampi(bot_setting, 0, maxi(0, arena.trek.TEAM_MAX - humans.size())))


func _lobby_start_coop() -> void:
	arena.host_start(_lobby_humans(), "coop", 0 if bot_setting <= 0 else mini(bot_setting, 3))


func _input(event: InputEvent) -> void:
	if pad_aiming and event is InputEventMouseMotion and event.relative.length() > 3.0:
		pad_aiming = false


func _unhandled_input(event: InputEvent) -> void:
	# курок присылает событие на каждое движение — засчитываем одно нажатие
	var trigger_again := false
	if event is InputEventJoypadMotion and event.is_action("fire"):
		var down := event.is_action_pressed("fire")
		trigger_again = down and _trigger_down
		_trigger_down = down
	if event.is_action_pressed("fire") and not event.is_echo() and not trigger_again and _is_spectating() and not card_screen_open() and not pause_open:
		_spectate_next()
		return
	if (event is InputEventKey or event is InputEventJoypadButton) and event.pressed and not event.is_echo():
		if settings_panel != null and settings_panel.visible:
			return
		if event.is_action_pressed("cards") and not (event is InputEventKey and event.alt_pressed) and scoreboard.press():
			return
		if event.is_action_pressed("pause") and phase in [Phase.COUNTDOWN, Phase.FIGHT, Phase.ROUND_END, Phase.PICK]:
			_set_pause(not pause_open)
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.physical_keycode
		if card_screen_open() and kc >= KEY_1 and kc <= KEY_9:
			_card_screen_select(kc - KEY_1)
		elif card_screen_open() and _cs_sel >= 0 and kc in [KEY_ENTER, KEY_KP_ENTER]:
			_card_screen_choose(_cs_sel)
			return
		if mode == "arena" and arena.submode == "poly" and not card_screen_open() and kc >= KEY_1 and kc <= KEY_8 and phase == Phase.FIGHT:
			arena.poly.request_stat(kc - KEY_1)
			return
		if event.physical_keycode == KEY_F11:
			_toggle_fullscreen()


# ---------- Отладка «Штурма»: действия живого игрока ----------

var _trigger_down := false
var siege_ui_test := false


var siege_click_test := false


## Настоящие клики мышью по кнопкам стройки (через ввод вьюпорта, как у игрока).
func _click_at(p: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = p
	mm.global_position = p
	Input.parse_input_event(mm)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func _vp_pos(c: Control) -> Vector2:
	# координаты кнопки в окне (с учётом растяжения окна)
	return get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * (c.size * 0.5))


func siege_click_step() -> void:
	var sg: Node = arena.siege
	var me := multiplayer.get_unique_id()
	await get_tree().create_timer(2.0).timeout
	var c0: int = int(sg.coins.get(me, 0))
	print("[click] round=%d coins=%d panel=%s" % [sg.round_no, c0, siege_panel.visible])
	await _click_at(_vp_pos(siege_btns["upgrade"]))
	await get_tree().create_timer(1.0).timeout
	print("[click] upgrade: coins %d -> %d, card_screen=%s" % [c0, int(sg.coins.get(me, 0)), card_screen_open()])
	if card_screen_open():
		await get_tree().create_timer(1.2).timeout  # экран карточек 1 с не принимает клики
		var cb: Control = pick_row.get_child(0) if pick_row.get_child_count() > 0 else null
		if cb:
			await _click_at(_vp_pos(cb))
			await _click_at(_vp_pos(pick_confirm))
		await get_tree().create_timer(0.8).timeout
		print("[click] card taken: cards=%d screen=%s" % [cards_taken.get(me, []).size(), card_screen_open()])
	await _click_at(_vp_pos(siege_btns["turret"]))
	print("[click] turret tool=%s" % sg.tool)
	var base: Vector2 = sg.BASES[sg.team_of(me)]
	var n0: int = sg.structs.size()
	# куда на экране попадает точка базы: двигаем мышь в центр и смотрим мировые координаты
	var mm := InputEventMouseMotion.new()
	mm.position = get_viewport().get_visible_rect().size * 0.5
	mm.global_position = mm.position
	Input.parse_input_event(mm)
	await get_tree().process_frame
	var w0: Vector2 = sg.layer.get_global_mouse_position()
	var z: float = camera.zoom.x
	var want: Vector2 = base + Vector2(130 if sg.team_of(me) == 0 else -130, 60)
	var scr: Vector2 = get_viewport().get_visible_rect().size * 0.5 + (want - w0) * z
	await _click_at(get_viewport().get_screen_transform() * scr)
	print("[click] clicked world %s (want %s)" % [sg.layer.get_global_mouse_position(), want])
	await get_tree().create_timer(0.8).timeout
	print("[click] build: structs %d -> %d coins=%d" % [n0, sg.structs.size(), int(sg.coins.get(me, 0))])
	await _click_at(_vp_pos(siege_btns["ready"]))
	await get_tree().create_timer(0.5).timeout
	print("[click] ready: %s" % sg.ready_ids.has(me))


func siege_ui_step() -> void:
	var sg: Node = arena.siege
	var me := multiplayer.get_unique_id()
	await get_tree().create_timer(2.0).timeout
	print("[sui] me=%d round=%d building=%s phase=%d coins=%s panel=%s" % [me, sg.round_no, sg.building, phase, sg.coins.get(me), siege_panel.visible])
	var before: int = cards_taken.get(me, []).size()
	_siege_button("upgrade")
	await get_tree().create_timer(1.0).timeout
	print("[sui] after upgrade click: coins=%s offers=%d card_screen=%s" % [sg.coins.get(me), arena.my_offers.size(), card_screen_open()])
	if card_screen_open():
		_card_screen_select(0)
		_card_screen_choose(0)
	await get_tree().create_timer(1.0).timeout
	print("[sui] cards %d -> %d, coins=%s offers=%d" % [before, cards_taken.get(me, []).size(), sg.coins.get(me), arena.my_offers.size()])
	var team: int = sg.team_of(me)
	var base: Vector2 = sg.BASES[team]
	var n0: int = sg.structs.size()
	_siege_button("turret")
	for off in [Vector2(140, 0), Vector2(-140, 0), Vector2(0, 160), Vector2(100, -120)]:
		var p: Vector2 = base + off
		sg.request_build(sg.tool, sg.snap(sg.tool, p, false), false)
		await get_tree().create_timer(0.4).timeout
	print("[sui] turret: tool=%s structs %d -> %d coins=%s" % [sg.tool, n0, sg.structs.size(), sg.coins.get(me)])
	if siege_click_test:
		return
	if sg.round_no == 2:
		# в бою: ждём начала боя и проверяем покупку на своей базе
		while phase != Phase.FIGHT:
			await get_tree().create_timer(0.5).timeout
		await get_tree().create_timer(3.0).timeout
		var t: Node2D = tanks.get(me)
		print("[sui] fight: at_base=%s shop=%s coins=%s panel=%s" % [sg.at_base(me), sg.shop_open, sg.coins.get(me), siege_panel.visible])
		_siege_button("upgrade")
		await get_tree().create_timer(1.0).timeout
		print("[sui] fight upgrade: coins=%s offers=%d screen=%s" % [sg.coins.get(me), arena.my_offers.size(), card_screen_open()])
		if card_screen_open():
			_card_screen_choose(0)


# ---------- Наблюдение после гибели ----------

var spec_id := 0
var killer_id := 0          # кто уничтожил мой танк (0 — зона, мина без хозяина, сам себя)


func _spec_candidates() -> Array:
	var me := multiplayer.get_unique_id()
	var allies: Array = []
	var others: Array = []
	for id in tanks:
		var t: Node2D = tanks[id]
		if id == me or not is_instance_valid(t) or t.dead or int(id) <= -5000:
			continue  # постройки «Штурма» не показываем
		if same_team(id, me):
			allies.append(id)
		else:
			others.append(id)
	var by_human := func(a, b) -> bool:
		if (int(a) > 0) != (int(b) > 0):
			return int(a) > 0
		return int(a) < int(b)
	allies.sort_custom(by_human)
	others.sort_custom(by_human)
	if mode == "arena" and arena.pve():
		return allies  # в «Обороне» и «Походе» смотрим только на своих
	return allies + others


func _spectate_target() -> Node2D:
	var c := _spec_candidates()
	if spec_id != 0 and c.has(spec_id):
		return tanks[spec_id]
	spec_id = int(c[0]) if not c.is_empty() else 0
	return tanks.get(spec_id)


func _spectate_next() -> void:
	var c := _spec_candidates()
	if c.is_empty():
		return
	var i := c.find(spec_id)
	spec_id = int(c[(i + 1) % c.size()])


## Строка для погибшего: кто его уничтожил.
func _death_reason() -> String:
	return tr("Вас уничтожил: %s") % _spec_name(killer_id) if killer_id != 0 and tanks.has(killer_id) else tr("Танк уничтожен")


func _spec_name(id: int) -> String:
	var n := str(names.get(id, ""))
	if n == "":
		n = "бот"
	if same_team(id, multiplayer.get_unique_id()):
		n += " (союзник)"
	return n


func _is_spectating() -> bool:
	if mode != "arena" or not arena.active or phase != Phase.FIGHT:
		return false
	var me: Node2D = tanks.get(multiplayer.get_unique_id())
	return me != null and me.dead


func _set_pause(on: bool) -> void:
	pause_open = on
	if pause_panel:
		pause_panel.visible = on
		if on:
			_refresh_pause()
			pause_panel.move_to_front()  # экран карточек тоже выезжает вперёд — пауза должна быть над ним
			if tutorial.on:
				tutorial.skip_btn.move_to_front()


func _refresh_pause() -> void:
	pause_music_btn.text = "Музыка: вкл" if Profile.music_on else "Музыка: выкл"
	pause_lobby_btn.visible = is_net_host()
	pause_finish_btn.visible = can_finish()
	pause_resume_btn.text = ControlsScript.kt("Продолжить (Esc)")


func _show_menu_mock(v: int) -> void:
	menu_panel.visible = false
	var m: Control = load("res://scripts/mock/menu_mock.gd").new()
	m.variant = v
	ui.add_child(m)


func is_net_host() -> bool:
	return multiplayer.is_server() and Net.mode in ["enet", "steam", "relay"]


func _quit_game() -> void:
	Net.leave()
	get_tree().quit()


## Хост: закончить матч и вернуть всех в лобби (группа не распадается, можно выбрать другой режим).
func host_back_to_lobby() -> void:
	if not is_net_host():
		_back_to_menu("")
		return
	var keep := {}
	var keep_p := {}
	for id in names:
		if id == 1 or multiplayer.get_peers().has(id):
			keep[id] = str(profiles.get(id, {}).get("name", str(names[id]).trim_suffix(" (бот)")))
			if profiles.has(id):
				keep_p[id] = profiles[id]
	names = keep
	profiles = keep_p
	rpc_back_to_lobby.rpc()
	rpc_lobby.rpc(names, profiles)


@rpc("authority", "call_local", "reliable")
func rpc_back_to_lobby() -> void:
	rejoin.forget()
	tour.stop()
	recap_panel.visible = false
	hide_round_panel()
	close_card_screen()
	arena_tab_open = false
	_set_pause(false)
	death_label.text = ""
	offer_hint.text = ""
	center_label.text = ""
	arena.stop()
	arena.active = false
	mode = "duel"
	race.on = false
	football.stop()
	hill.stop()
	cannon.stop()
	_clear_world()
	set_world(DUEL_RECT, LAYOUTS[0]["walls"])
	players = []
	takeover.clear()
	pending_picks = {}
	pick_panel.visible = false
	over_panel.visible = false
	Sfx.play_music("menu")
	_show_lobby(multiplayer.is_server())
	if autotest:
		print("[autotest] back in lobby, players: ", names.size())
	var m := relobby_mode
	relobby_mode = ""
	if multiplayer.is_server() and m != "":
		get_tree().create_timer(1.0).timeout.connect(_autostart.bind(m))


var soak_list: Array = []
var soak_runs := 0
var _soak_base := {}
var _soak_token := 0
var _soak_prev := {}


func _soak_walk(n: Node, cnt: Dictionary) -> void:
	for c in n.get_children():
		var k := str(n.get_path()).replace("/root/", "") + " > " + c.get_class()
		cnt[k] = int(cnt.get(k, 0)) + 1
		_soak_walk(c, cnt)


func _soak_stats() -> Dictionary:
	return {"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"res": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)}


func _soak_next() -> void:
	_soak_token += 1
	_show_menu("")
	await get_tree().create_timer(1.0).timeout
	await get_tree().process_frame
	var st := _soak_stats()
	if _soak_base.is_empty():
		_soak_base = st
	print("[soak] after %d runs: %s (start %s)" % [soak_runs, st, _soak_base])
	var cnt := {}
	_soak_walk(get_tree().root, cnt)
	if not _soak_prev.is_empty():
		for k in cnt:
			if int(cnt[k]) != int(_soak_prev.get(k, 0)):
				print("[soak]   %s: %d -> %d" % [k, int(_soak_prev.get(k, 0)), int(cnt[k])])
	_soak_prev = cnt
	if soak_list.is_empty():
		print("[soak] DONE")
		get_tree().quit()
		return
	var m: String = soak_list.pop_front()
	soak_runs += 1
	print("[soak] run %d: %s" % [soak_runs, m])
	arena.match_time = 45.0
	arena.round_time = 25.0
	arena.rounds_mode = m == "rounds"
	var tok := _soak_token
	# сторож: режим не закончился сам за 70 с реального времени — идём дальше
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		if tok == _soak_token:
			print("[soak] timeout in ", m)
			_soak_next())
	match m:
		"arena", "rounds": _start_bot_arena()
		"coop": _start_bot_coop()
		"trek": _start_bot_trek()
		"poly": _start_bot_poly()
		"siege": _start_bot_siege()
		"race": _start_bot_race()
		"football": _start_bot_football()
		"hill": _start_bot_hill()
		"cannon", "salvo":
			cannon_salvo = m == "salvo"
			_start_bot_cannon()
		"teams": _start_bot_teams()
		"ffa": _start_bot_ffa()
		_: _start_bot_match()


var auto_continue := 0   # отладка: --auto-continue=N — хост N раз жмёт «Продолжить» на итогах


func _autotest_end() -> void:
	if auto_continue > 0:
		auto_continue -= 1
		if multiplayer.is_server():
			get_tree().create_timer(8.0).timeout.connect(func() -> void:
				print("[autotest] CONTINUE «%s» %s" % [continue_btn.text, continue_btn.visible])
				host_continue())
		return
	if not soak_list.is_empty() or soak_runs > 0:
		var tok := _soak_token
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if tok == _soak_token:
				_soak_next())
		return
	if quick:
		return  # быстрый онлайн: проверяем автоматический следующий матч
	if relobby_mode != "":
		if multiplayer.is_server():
			get_tree().create_timer(1.0).timeout.connect(host_back_to_lobby)
		return
	get_tree().create_timer(1.0).timeout.connect(func() -> void: get_tree().quit())


## Графика: FPS, вертикальная синхронизация, счётчик FPS.
func apply_graphics() -> void:
	Engine.max_fps = Profile.fps_cap
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Profile.vsync else DisplayServer.VSYNC_DISABLED)
	if fps_label:
		fps_label.visible = Profile.show_fps
	apply_ui_scale()
	# перекрасить танки на лету, если переключили режим для дальтоников
	for id in tanks:
		if is_instance_valid(tanks[id]) and not tanks[id].dead:
			tanks[id].color = team_color(id)
			tanks[id].marker = team_marker(id)
			tanks[id].queue_redraw()


## Размер интерфейса: масштабируется весь корень UI (меню, окна и HUD);
## элементы привязаны якорями к краям, поэтому не уезжают за экран.
func apply_ui_scale() -> void:
	_fit_ui_root()


func _fit_ui_root() -> void:
	if ui == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var s := Profile.ui_scale
	# меню и окна собраны под 1280×720: крупнее экрана их не делаем, а мельче — можно;
	# HUD масштабируется на полную величину настройки
	var sm := minf(s, minf(vs.x / 1280.0, vs.y / 720.0))
	ui.scale = Vector2(sm, sm)
	ui.position = Vector2.ZERO
	ui.size = vs / sm
	if hud != null:
		var k := s / sm
		hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
		var side: Vector2 = TouchScript.side_margins(vs) / sm   # вырез камеры и скруглённые углы телефона
		hud.position = Vector2(side.x, 0.0)
		hud.scale = Vector2(k, k)
		hud.size = Vector2(ui.size.x - side.x - side.y, ui.size.y) / k


var fps_label: Label


func set_language(code: String) -> void:
	Profile.lang = code
	TranslationServer.set_locale("en" if code == "en" else "ru")
	Profile.save()
	refresh_progress_btn()
	_refresh_map_btns()
	_refresh_profile_label()


func _toggle_fullscreen() -> void:
	var w := get_window()
	w.mode = Window.MODE_WINDOWED if w.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN] else Window.MODE_FULLSCREEN


func _back_to_menu(msg: String) -> void:
	Net.leave()
	if autotest:
		print("[autotest] back to menu: ", msg)
		get_tree().quit()
		return
	_show_menu(msg)


# ---------- Интерфейс ----------

func _show_menu(msg: String) -> void:
	if phase == Phase.MATCH_OVER and (over_panel.visible or tour.finished()):
		rejoin.forget()  # матч доигран — возвращаться некуда
	rejoin_btn.visible = rejoin.available()
	phase = Phase.MENU
	host_wait.stop()
	refresh_progress_btn()
	hide_round_panel()
	close_card_screen()
	arena_tab_open = false
	_set_pause(false)
	death_label.text = ""
	offer_hint.text = ""
	mode = "duel"
	race.on = false
	football.stop()
	hill.stop()
	cannon.stop()
	tutorial.stop()
	tour.stop()
	arena.stop()
	_clear_world()
	set_world(DUEL_RECT, LAYOUTS[0]["walls"])
	hud.visible = false
	pick_panel.visible = false
	over_panel.visible = false
	lobby_panel.visible = false
	menu_panel.visible = true
	garage_panel.visible = false
	editor.visible = false
	takeover.clear()
	quick = false
	quick_waiting = false
	quick_queue.clear()
	quick_profiles.clear()
	emotes.reset()
	rules.reset()
	Sfx.play_music("menu")
	status_label.text = msg
	_refresh_map_btns()
	_refresh_profile_label()


## Окна меню (гараж, редактор, настройки…) — закрыть: игрока позвали в лобби или матч уже начался.
func close_windows() -> void:
	var fp: Control = progress._fpanel
	for w in [modes_panel, friends_panel, more_panel, design_pick, garage_panel, shop.panel, editor, market, setup_panel, ip_panel, settings_panel, bugreport, progress.panel, fp, tour._setup, rules._win]:
		if w != null:
			w.visible = false
	if is_instance_valid(offer_panel):
		offer_panel.queue_free()


## Принято приглашение в Steam: игрок мог быть в матче с ботами, в обучении или в любом окне.
func _on_invited() -> void:
	close_windows()
	_show_menu("Входим в лобби…")


func _show_lobby(is_host: bool) -> void:
	if phase != Phase.WAITING:
		close_windows()
	phase = Phase.WAITING
	if not is_host and not quick_waiting:
		quick = false
	menu_panel.visible = false
	over_panel.visible = false
	hud.visible = false
	lobby_panel.visible = true
	lobby_modes.visible = is_host
	lobby_opts["panel"].visible = is_host
	lobby_start_btn.visible = is_host
	lobby_wait_label.visible = not is_host
	_refresh_settings()
	invite_btn.visible = is_host and Net.mode == "steam" or Net.mode == "relay"
	invite_btn.text = tr("Код комнаты: %s") % (Net.room_code.left(3) + " " + Net.room_code.right(3)) if Net.mode == "relay" else "Пригласить друга в Steam"
	share_btn.visible = Net.mode == "relay"
	_refresh_map_btns()
	_refresh_lobby()


func _refresh_lobby() -> void:
	var ids: Array = names.keys()
	ids.sort()
	lobby_players_head.text = tr("Игроки %d/%d") % [names.size(), MAX_PLAYERS]
	for c in lobby_players.get_children():
		lobby_players.remove_child(c)
		c.queue_free()
	lobby_player_rows.clear()
	for id in ids:
		var row := _lobby_player_row(id)
		lobby_players.add_child(row)
		lobby_player_rows[id] = row
	for i in maxi(0, MAX_PLAYERS - ids.size()):
		lobby_players.add_child(_lobby_player_row(0))
	var wm: Dictionary = Cards.week_mutator()
	if multiplayer.is_server():
		lobby_label.text = tr("Мутатор недели: «%s» — %s (переключается в меню)") % [tr(wm["name"]), tr("вкл" if Profile.mutator_on else tr("выкл"))]
	else:
		lobby_label.text = tr("Мутатор недели: «%s» — включает хост") % tr(wm["name"])
	rules.broadcast()


## Строка игрока в лобби: цвет танка, ник, хост, рейтинг. id 0 — свободное место.
func _lobby_player_row(id: int) -> Control:
	var p := PanelContainer.new()
	var empty := id == 0
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.03) if empty else Color(0.13, 0.16, 0.22), Color(1, 1, 1, 0.08 if empty else 0.14), 10, 1, 10, 8))
	p.custom_minimum_size = Vector2(0, 48)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	p.add_child(hb)
	var sw := ColorRect.new()
	sw.custom_minimum_size = Vector2(8, 0)
	sw.color = Color(1, 1, 1, 0.08) if empty else Color(str(profiles.get(id, {}).get("color", "ff8a3d")))
	hb.add_child(sw)
	var nm := Label.new()
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 18)
	hb.add_child(nm)
	if empty:
		nm.text = tr("свободное место")
		nm.modulate = Color(1, 1, 1, 0.35)
		return p
	nm.text = str(names[id])
	nm.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if id == 1:
		var host := Label.new()
		host.text = tr("★ хост")
		host.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		host.add_theme_font_size_override("font_size", 14)
		host.add_theme_color_override("font_color", UiTheme.ACCENT)
		hb.add_child(host)
	if profiles.has(id) and profiles[id].has("rt"):
		var rt := Label.new()
		rt.text = str(int(profiles[id]["rt"]))
		rt.tooltip_text = tr("рейтинг")
		rt.mouse_filter = Control.MOUSE_FILTER_PASS
		rt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rt.add_theme_font_size_override("font_size", 15)
		rt.modulate = Color(1, 1, 1, 0.6)
		hb.add_child(rt)
	return p


func _update_duel_hud() -> void:
	if mode != "duel" or players.size() < 2:
		return
	if race.on:
		score_label.text = race.hud_text()
		cards_left.text = _cards_text(multiplayer.get_unique_id())
		cards_right.text = ""
		return
	if cannon.on:
		score_label.text = cannon.hud_text()
		cards_left.text = _cards_text(multiplayer.get_unique_id())
		cards_right.text = ""
		return
	if hill.on:
		score_label.text = hill.hud_text()
		cards_left.text = _cards_text(multiplayer.get_unique_id())
		cards_right.text = hill.wins_text()
		return
	if is_ffa():
		var parts: Array = []
		for t in team_ids():
			parts.append("%s: %d%s" % [_team_name(t), int(wins.get(t, 0)), fight_marks(t)])
		score_label.text = "   ".join(parts) + _goal_long()
		cards_left.text = _cards_text(multiplayer.get_unique_id())
		cards_right.text = ""
		return
	score_label.text = football.hud_text() if football.on else "%s%s  %d  :  %d  %s%s" % [
		_team_name(0), fight_marks(0), wins[0], wins[1], _team_name(1), fight_marks(1)] + _goal_long()
	for t in 2:
		var parts: Array = []
		for id in team_members(t):
			var c := _cards_text(id)
			if c != "":
				parts.append(("— %s —\n" % _player_name(id) if team_members(t).size() > 1 else "") + c)
		(cards_left if t == 0 else cards_right).text = "\n".join(parts)


## Таблица сбоку обновляется не чаще BOARD_EVERY: её вёрстка стоит миллисекунды,
## а поводов (монеты, постройки, попадания) бывает по нескольку за кадр.
const BOARD_EVERY := 0.2
var _board_text := ""
var _board_wait := 0.0


func _show_board(delta: float) -> void:
	_board_wait = maxf(0.0, _board_wait - delta)
	if _board_wait <= 0.0 and board_label.text != _board_text:
		board_label.text = _board_text
		_board_wait = BOARD_EVERY


func refresh_arena_hud() -> void:
	if mode != "arena":
		return
	var coop: bool = arena.pve()
	var lines: Array = [tr("Уничтожено") if coop else tr("Очки")]
	var order: Array = arena.ranking()
	for id in tanks:
		tanks[id].is_leader = not coop and order.size() > 0 and id == order[0] and int(arena.score.get(id, 0)) > 0
	for id in order:
		var hearts := ("  ♥%d" % int(arena.lives.get(id, 0))) if arena.lives_per_round > 0 else ""
		lines.append("%s  %d%s" % [_player_name(id), arena.kills[id] if coop else arena.score[id], hearts])
	if arena.submode == "poly" and arena.poly.teams_on:
		var tt: Array = arena.poly.team_totals()
		lines[0] = tr("Оранжевые %d : %d Синие\nОчки") % [tt[0], tt[1]]
	if arena.submode == "siege":
		var sg: Node = arena.siege
		lines = [sg.wins_text(), "монеты · уничтожено"]
		for tm in sg.BASES.size():
			for id in order:
				if int(teams.get(id, -1)) == tm:
					var carrying := false
					for f in sg.flags:
						if int(f["carrier"]) == id:
							carrying = true
					var fl := "  ⚑" if carrying else ""
					var mark: String = (["● ", "○ "][tm] if tm < 2 else "◆ ") if not sg.solo else ""
					lines.append("%s%s  %d · %d%s" % [mark, _player_name(id), int(sg.coins.get(id, 0)), int(arena.kills.get(id, 0)), fl])
	_board_text = "\n".join(lines)
	_show_board(0.0)
	var me := multiplayer.get_unique_id()
	if arena.submode == "trek":
		level_label.text = arena.trek.level_text()
	elif coop and tanks.has(me):
		var cls2: String = stats.get(me, {}).get("class", "")
		level_label.text = tr("Карточек %d   вагонов %d/%d   %s") % [cards_taken.get(me, []).size(), tanks[me].wagons - tanks[me].wagons_lost, tanks[me].wagons,
			Cards.get_card(cls2)["name"] if cls2 != "" else tr("класс после %d-й волны") % Cards.CLASS_LEVEL]
	elif arena.submode == "siege":
		var sg2: Node = arena.siege
		var my_t: int = int(teams.get(me, 0))
		var fl_txt := ""
		if sg2.flags.size() > 2 and my_t < sg2.flags.size():
			var mine2: Dictionary = sg2.flags[my_t]
			var have := false
			for f2 in sg2.flags:
				if int(f2["carrier"]) == me:
					have = true
			fl_txt = tr("   ваш флаг: %s%s") % [{"home": tr("на базе"), "carried": tr("УКРАДЕН"), "dropped": tr("брошен")}[mine2["state"]], tr("   ФЛАГ У ВАС — везите домой!") if have else ""]
		elif sg2.flags.size() == 2:
			var mine: Dictionary = sg2.flags[my_t]
			var theirs: Dictionary = sg2.flags[1 - my_t]
			fl_txt = tr("   ваш флаг: %s   флаг врага: %s") % [{"home": tr("на базе"), "carried": tr("УКРАДЕН"), "dropped": tr("брошен")}[mine["state"]],
				"У ВАС — везите домой!" if int(theirs["carrier"]) == me else {"home": "на их базе", "carried": "у вашей команды", "dropped": "брошен"}[theirs["state"]]]
		level_label.text = tr("Монеты %d   улучшений %d%s") % [int(sg2.coins.get(me, 0)), cards_taken.get(me, []).size(), fl_txt]
		if phase == Phase.FIGHT:
			level_label.text += "   · монеты тратятся на стройке перед раундом"
	elif arena.submode == "poly" and arena.level.has(me):
		var plv: int = arena.level[me]
		var chain: Array = arena.poly.classes.get(me, [])
		var names_c: Array = chain.map(func(c): return Cards.get_card(c)["name"])
		var nxt := ""
		if chain.size() < arena.poly.TIERS.size():
			nxt = tr("  · след. класс на %d ур.") % arena.poly.TIERS[chain.size()]
		level_label.text = tr("Уровень %d   опыт %d/%d   %s%s") % [plv, arena.xp[me], arena.poly.xp_need(plv) if plv < arena.poly.MAX_LEVEL else 0,
			(" → ".join(names_c)) if not names_c.is_empty() else "без класса", nxt]
	elif arena.level.has(me):
		var lvl: int = arena.level[me]
		var cls: String = stats.get(me, {}).get("class", "")
		var cls_text: String = Cards.get_card(cls)["name"] if cls != "" else tr("класс на %d ур.") % Cards.CLASS_LEVEL
		var wag: int = tanks[me].wagons if tanks.has(me) else 0
		level_label.text = tr("Уровень %d   энергия %d/%d   вагонов %d   %s") % [
			lvl, arena.xp[me], arena.xp_needed(lvl), wag, cls_text]
	_refresh_poly_panel()
	refresh_siege_panel()
	offer_hint.text = ""
	var n_off: int = arena.my_offers.size()
	if n_off > 0 and phase == Phase.FIGHT and not card_screen_open():
		if arena.submode == "poly":
			offer_hint.text = ControlsScript.kt("Доступен новый класс танка — нажмите Tab")
		elif arena.submode == "siege":
			offer_hint.text = ControlsScript.kt("Улучшение ждёт выбора — Tab")
		else:
			offer_hint.text = ControlsScript.kt("Карточек ждёт: %d — выбор после гибели%s (или Tab)") % [n_off, tr(" и между волнами") if arena.submode == "coop" else (tr(" и между раундами") if arena.rounds_mode else "")]


func _siege_button(key: String) -> void:
	var sg: Node = arena.siege
	match key:
		"upgrade":
			sg.tool = ""
			sg.buy_upgrade()
		"ready":
			sg.tool = ""
			sg.set_ready()
		_:
			sg.tool = "" if sg.tool == key else key
	refresh_siege_panel()


func refresh_siege_panel() -> void:
	if siege_panel == null:
		return
	var sg: Node = arena.siege
	var on: bool = mode == "arena" and arena.submode == "siege" and sg.on and sg.shop_open and phase in [Phase.COUNTDOWN, Phase.FIGHT]
	siege_panel.visible = on
	if ControlsScript.touch and mode == "arena" and arena.submode == "siege":
		board_label.visible = not on   # на телефоне таблица и кнопки стройки рядом не помещаются
	if not on:
		return
	var me := multiplayer.get_unique_id()
	var c: int = int(sg.coins.get(me, 0))
	for key in ["wall", "turret", "mini"]:
		var b: Button = siege_btns[key]
		b.text = "%s%s  %d" % ["▶ " if sg.tool == key else "", sg.ITEMS[key][0], int(sg.ITEMS[key][1])]
		b.disabled = c < int(sg.ITEMS[key][1])
	var ub: Button = siege_btns["upgrade"]
	ub.text = tr("Улучшить танк  %d") % sg.upgrade_cost(me)
	ub.disabled = c < sg.upgrade_cost(me) or not arena.my_offers.is_empty()
	var rb: Button = siege_btns["ready"]
	rb.visible = sg.building
	rb.text = "Готов ✓" if sg.ready_ids.has(me) else "Готов"
	rb.disabled = sg.ready_ids.has(me)
	siege_hint.remove_theme_color_override("font_color")
	if sg.last_deny != "":
		siege_hint.text = tr("Монеты: %d   ·   %s") % [c, sg.last_deny]
		siege_hint.add_theme_color_override("font_color", Color("ff8a7a"))
	elif sg.tool != "":
		siege_hint.text = ControlsScript.kt("Монеты: %d   ·   ЛКМ — поставить на своей базе (в кругу), ПКМ или R — повернуть стену, ещё раз на кнопку — отмена") % c
	elif sg.building:
		siege_hint.text = tr("Монеты: %d   ·   Стройка перед раундом: выберите постройку или «Улучшить танк»") % c
	else:
		siege_hint.text = tr("Монеты: %d   ·   Вы на своей базе: можно строить и улучшать танк") % c


func _refresh_poly_panel() -> void:
	if poly_panel == null:
		return
	var on: bool = mode == "arena" and arena.submode == "poly" and arena.active
	poly_panel.visible = on
	if not on:
		return
	var me := multiplayer.get_unique_id()
	var lv: Array = arena.poly.stat_lv.get(me, [])
	if lv.is_empty():
		return
	var pts: int = arena.poly.points_left(me)
	poly_rows[0].text = (ControlsScript.kt("Очки прокачки: %d  (клавиши 1–8)") % pts) if pts > 0 else tr("Прокачка")
	poly_rows[0].modulate = Color(1, 0.9, 0.4) if pts > 0 else Color(1, 1, 1, 0.7)
	for i in arena.poly.STATS.size():
		var b: Button = poly_rows[i + 1]
		var n: int = int(lv[i])
		var bar := ""
		for j in arena.poly.STAT_MAX:
			bar += "■" if j < n else "□"
		if n >= arena.poly.STAT_MAX:
			bar = "★ " + tr(arena.poly.MASTERY[i][0])
		b.text = "%d  %-18s %s" % [i + 1, tr(arena.poly.STATS[i][1]), bar]
		b.disabled = pts <= 0 or n >= arena.poly.STAT_MAX
	poly_rows[9].visible = arena.poly.can_rebuild(me)
	if ControlsScript.touch:
		poly_panel.visible = pts > 0 or poly_rows[9].visible   # на телефоне место дороже: видна, когда есть что нажать


func _cards_text(id: int) -> String:
	const FIT := 24   # столько строк помещается сбоку
	var out := card_names(cards_taken.get(id, []))
	if out.size() > FIT:
		out = [tr("ещё %d") % (out.size() - FIT + 1)] + out.slice(1 - FIT)
	return "\n".join(out)


## Названия карточек по порядку; повторы (бывают в длинных матчах) — одной строкой «Рельса ×2».
func card_names(ids: Array) -> Array:
	var n := {}
	for c in ids:
		n[c] = int(n.get(c, 0)) + 1
	return n.keys().map(func(c): return tr(str(Cards.get_card(c)["name"])) + (" ×%d" % n[c] if n[c] > 1 else ""))


func _card_button(card_id: String, min_size: Vector2, font: int, prefix: String) -> Button:
	var card: Dictionary = Cards.get_card(card_id)
	var btn := Button.new()
	btn.custom_minimum_size = min_size
	btn.text = "%s%s%s\n%s" % [prefix, tr(card["name"]), tr("\nредкая синергия") if card_id.begins_with("syn_") else "", tr(Cards.desc(card_id))]
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", font)
	btn.add_theme_color_override("font_color", card["color"])
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	var ic := Art.icon(card_id) if Art.enabled() else null
	if ic:
		btn.icon = ic
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 44)
	return btn


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Кнопка нижней панели меню: цветная, со скруглением и тенью.
func _bar_button(text: String, w: int, bg: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 54)
	b.add_theme_font_size_override("font_size", 20)
	_style_bar(b, bg)
	b.pressed.connect(cb)
	return b


func _style_bar(b: Button, bg: Color) -> void:
	UiTheme.bar(b, bg)


## Окно главного меню поверх экрана: заголовок и столбик кнопок.
func _menu_window(panel: Control, caption: String) -> VBoxContainer:
	panel.visible = false
	ui.remove_child(panel)
	menu_panel.add_child(panel)
	var box := _card_box(panel, 10, 480)
	var l := _make_label(30)
	l.text = caption
	box.add_child(l)
	return box


func _menu_note(text: String) -> Label:
	var l := _make_label(15)
	l.text = text
	l.custom_minimum_size = Vector2(420, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.8)
	return l


## Режим большой кнопки «В бой!»: последний выбранный, у новичка — «Раунды».
func home_mode() -> int:
	return clampi(Profile.last_mode, 0, MENU_MODES.size() - 1)


func pick_mode(mi: int) -> void:
	Profile.last_mode = mi
	Profile.save()
	modes_panel.visible = false
	home.refresh()
	if pad_nav:   # с геймпада сразу на «В бой!»
		pad_nav._memory[menu_panel.get_instance_id()] = home.btns["play"]


func _play_home() -> void:
	setup_mode = home_mode()
	_play_mode_setup()


func _make_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 44)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	return b


func _overlay(alpha: float) -> ColorRect:
	var r: ColorRect = BackdropScript.new()
	r.color = Color(0.03, 0.04, 0.06, alpha)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(r)
	return r


func _center_box(parent: Control, sep: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", sep)
	parent.add_child(box)
	return box


## Окно-карточка по центру экрана: панель со скруглением, внутри — колонка.
func _card_box(parent: Control, sep: int, min_w := 420) -> VBoxContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(min_w, 0)
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.07, 0.09, 0.13, 0.96), Color(1, 1, 1, 0.14), 14, 1, 28, 22))
	parent.add_child(p)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", sep)
	p.add_child(box)
	if ControlsScript.touch:
		PhoneUi.zoom_box(p)
	return box


## Телефон: внизу лежат пальцы, поэтому списки и панели переезжают наверх, а кнопки прокачки крупнее.
func _phone_layout() -> void:
	touch = TouchScript.new()
	touch.name = "Touch"
	touch.game = self
	hud.add_child(touch)
	hud.move_child(touch, 0)
	phone_ui = PhoneUi.new()
	phone_ui.game = self
	add_child(phone_ui)
	for l in [cards_left, cards_right]:
		l.anchor_top = 0.0
		l.anchor_bottom = 0.0
		l.offset_top = 84.0
		l.offset_bottom = 320.0
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	siege_panel.anchor_top = 0.0
	siege_panel.anchor_bottom = 0.0
	siege_panel.offset_top = 78.0
	siege_panel.offset_bottom = 188.0
	poly_panel.anchor_top = 0.0
	poly_panel.anchor_bottom = 0.0
	poly_panel.grow_vertical = Control.GROW_DIRECTION_END
	poly_panel.offset_top = 146.0
	poly_panel.offset_bottom = 146.0
	for i in range(1, poly_rows.size()):
		poly_rows[i].custom_minimum_size = Vector2(300, 36)
		poly_rows[i].add_theme_font_size_override("font_size", 16)


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	ui = Control.new()
	ui.name = "UiRoot"
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ui)
	get_viewport().size_changed.connect(_fit_ui_root)
	var dress := func() -> void:
		UiTheme.restyle()
		ui.theme = UiTheme.build()
		ui.theme.default_font = ThemeDB.fallback_font if Art.pop else null
	Art.style_changed.connect(dress)
	dress.call()
	_fit_ui_root()

	# --- меню ---
	# --- главное меню: режимы карточками (вариант «Карточки режимов», выбран Иваном) ---
	menu_panel = _overlay(1.0)
	Profile.fav_modes = ModeMenuScript.clean(Profile.fav_modes, MENU_MODES.size())
	home = HomeScript.new()
	menu_panel.add_child(home)
	home.setup(self)
	home.play.connect(_play_home)
	home.modes.connect(func() -> void:
		menu_modes.refresh(home_mode())
		modes_panel.visible = true)
	home.tune.connect(func() -> void: _open_mode_setup(home_mode()))
	home.friends.connect(func() -> void: friends_panel.visible = true)
	home.garage.connect(func() -> void: _show_garage())
	home.shop.connect(func() -> void: shop.open())
	home.quests.connect(func() -> void: progress.open())
	home.settings.connect(func() -> void: open_settings())
	home.more.connect(func() -> void: more_panel.visible = true)
	# сообщения и «Вернуться в матч» — под танком, над нижним рядом кнопок
	rejoin_btn = _bar_button("Вернуться в матч", 280, Color("3fae5a"), func() -> void: rejoin.return_to_match())
	rejoin_btn.tooltip_text = "Ваш танк пока ведёт бот. Карточки и счёт сохранятся."
	rejoin_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	rejoin_btn.offset_left = -140
	rejoin_btn.offset_right = 140
	rejoin_btn.offset_top = -204
	rejoin_btn.offset_bottom = -150
	menu_panel.add_child(rejoin_btn)
	status_label = _make_label(17)
	status_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_label.offset_left = -270
	status_label.offset_right = 270
	status_label.offset_top = -146
	status_label.offset_bottom = -92
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_outline_color", Color("20203f"))
	status_label.add_theme_constant_override("outline_size", 9)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_panel.add_child(status_label)

	# --- страница режимов: нажали карточку — режим выбран, снова главный экран ---
	modes_panel = _overlay(1.0)
	modes_panel.visible = false
	ui.remove_child(modes_panel)
	menu_panel.add_child(modes_panel)
	var title := _make_label(38)
	title.text = "Выберите режим"
	title.position = Vector2(240, 14)
	title.size = Vector2(800, 54)
	modes_panel.add_child(title)
	menu_modes = ModeMenuScript.new()
	menu_modes.position = Vector2(20, 84)
	menu_modes.size = Vector2(1240, 530)
	modes_panel.add_child(menu_modes)
	menu_modes.setup(self, false)
	menu_modes.picked.connect(pick_mode)
	menu_modes.tour_pressed.connect(func() -> void: tour.open_setup(true))
	menu_modes.roulette_pressed.connect(func() -> void: tour.open_setup(true, true))
	var mback := _bar_button("Назад", 260, Color(0.2, 0.24, 0.3), func() -> void: modes_panel.visible = false)
	mback.position = Vector2(510, 644)
	mback.size = Vector2(260, 60)
	modes_panel.add_child(mback)
	UiFit.frame(modes_panel)

	# --- «С друзьями»: все способы играть по сети в одном окне ---
	friends_panel = _overlay(0.7)
	var fbox := _menu_window(friends_panel, "Играть с друзьями")
	var online := _bar_button("Играть онлайн", 420, Color("3fae5a"), func() -> void:
		friends_panel.visible = false
		if Net.relay_available():
			online_view.open()
		else:
			_quick_play())
	online.tooltip_text = "Быстрый матч «Раунды» с другими игроками через Steam.\nЕсли никого нет — сразу играете с ботами, а люди заменяют ботов по ходу игры."
	fbox.add_child(online)
	online.visible = Net.relay_available() or not Profile.on_phone()   # Steam на телефоне нет
	if Net.relay_available():
		online.tooltip_text = "Играть с кем угодно по интернету: своя комната, вход по коду или открытые игры."
		fbox.add_child(_menu_note("Своя комната, вход по коду друга или открытые игры."))
	steam_host_btn = _bar_button("Steam: лобби с друзьями", 420, Color("ff8a3d"), func() -> void:
		friends_panel.visible = false
		Net.leave()
		Net.host_steam())
	fbox.add_child(steam_host_btn)
	steam_host_btn.visible = not Profile.on_phone()
	fbox.add_child(_bar_button("Игра по IP", 420, Color("3aa0ff"), func() -> void:
		friends_panel.visible = false
		ip_panel.visible = true))
	fbox.add_child(_menu_note("Для одной домашней сети: один создаёт игру, другой вводит его адрес."))
	fbox.add_child(_bar_button("Назад", 420, Color(0.2, 0.24, 0.3), func() -> void: friends_panel.visible = false))

	# --- «Ещё» ---
	more_panel = _overlay(0.7)
	var mbox := _menu_window(more_panel, "Ещё")
	var close_more := func(cb: Callable) -> Callable:
		return func() -> void:
			more_panel.visible = false
			cb.call()
	for spec in [["Обучение", "3aa0ff", _start_tutorial], ["Рынок карт", "3fae5a", func() -> void: market.open()], ["Редактор", "ff8a3d", _open_editor],
			["Сообщить о баге", "8d5cf0", func() -> void: bugreport.open()]]:
		mbox.add_child(_bar_button(spec[0], 460, Color(spec[1]), close_more.call(spec[2])))
	mutator_btn = _bar_button("", 460, Color("c07be0"), func() -> void:
		Profile.mutator_on = not Profile.mutator_on
		Profile.save()
		_refresh_mutator_btns())
	mutator_btn.add_theme_font_size_override("font_size", 17)
	mbox.add_child(mutator_btn)
	mbox.add_child(_bar_button("Выход", 460, Color("d8432f"), _quit_game))
	mbox.add_child(_bar_button("Назад", 460, Color(0.2, 0.24, 0.3), func() -> void: more_panel.visible = false))
	help_label = _menu_note("")
	help_label.visible = not ControlsScript.touch
	mbox.add_child(help_label)
	# окно «Игра по IP»
	ip_panel = _overlay(0.6)
	ip_panel.visible = false
	ui.remove_child(ip_panel)
	menu_panel.add_child(ip_panel)
	var ibox := _card_box(ip_panel, 12, 460)
	var it := _make_label(30)
	it.text = "Игра по IP"
	ibox.add_child(it)
	var ih := _make_label(15)
	ih.text = "Через Radmin VPN / ZeroTier / Tailscale или с открытым UDP-портом 24567.\nКод Steam-лобби тоже можно вписать сюда."
	ih.modulate = Color(1, 1, 1, 0.7)
	ibox.add_child(ih)
	ibox.add_child(_bar_button("Создать игру (я хост)", 360, Color("ff8a3d"), func() -> void:
		ip_panel.visible = false
		_on_host_ip()))
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "IP хоста (по умолчанию 127.0.0.1)"
	ip_edit.custom_minimum_size = Vector2(360, 42)
	ip_edit.set_meta("pad_latin", true)
	ibox.add_child(ip_edit)
	ibox.add_child(_bar_button("Подключиться", 360, Color(0.2, 0.4, 0.3), func() -> void:
		ip_panel.visible = false
		_on_join_ip()))
	ibox.add_child(_bar_button("Назад", 360, Color(0.2, 0.24, 0.3), func() -> void: ip_panel.visible = false))
	online_view = OnlineView.new()
	online_view.game = self
	online_view.color = ip_panel.color
	online_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	online_view.mouse_filter = Control.MOUSE_FILTER_STOP
	online_view.visible = false
	menu_panel.add_child(online_view)
	online_view.setup()
	if not Net.steam_available():
		steam_host_btn.tooltip_text = Net.steam_problem()

	# --- редактор ---
	editor = MapEditorScript.new()
	editor.visible = false
	ui.add_child(editor)
	editor.closed.connect(func() -> void:
		menu_panel.visible = true
		_refresh_map_btns())
	editor.test_requested.connect(func(m: Dictionary) -> void:
		custom_map = m
		_start_bot_match())

	market = MarketScript.new()
	market.game = self
	market.visible = false
	ui.add_child(market)
	UiFit.frame(market)
	market.visibility_changed.connect(func() -> void:
		if not market.visible:
			_refresh_map_btns())

	# --- гараж ---
	garage_panel = _overlay(0.94)
	var groot := VBoxContainer.new()
	groot.position = Vector2(40, 16)
	groot.size = Vector2(1200, 690)
	groot.add_theme_constant_override("separation", 8)
	garage_panel.add_child(groot)
	var gt := _make_label(32)
	gt.text = "Гараж"
	groot.add_child(gt)
	var gcols := HBoxContainer.new()
	gcols.add_theme_constant_override("separation", 16)
	gcols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	groot.add_child(gcols)
	var gleftp := PanelContainer.new()
	gleftp.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.BG, 0.94), Color(1, 1, 1, 0.12), 14, 1, 16, 14))
	gcols.add_child(gleftp)
	var gleft := VBoxContainer.new()
	gleft.custom_minimum_size = Vector2(300, 0)
	gleft.add_theme_constant_override("separation", 10)
	gleftp.add_child(gleft)
	var prev: Control = PreviewScript.new()
	prev.custom_minimum_size = Vector2(300, 240)
	prev.clip_contents = true
	gleft.add_child(prev)
	garage_tokens = TokenTag.new()
	garage_tokens.setup(Profile.tokens, 18, true)
	garage_tokens.position = Vector2(8, 8)
	prev.add_child(garage_tokens)
	garage = GarageScript.new()
	garage.game = self
	garage.preview = prev
	add_child(garage)
	garage.slot_row = HBoxContainer.new()
	garage.slot_row.add_theme_constant_override("separation", 6)
	gleft.add_child(garage.slot_row)
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 6)
	gleft.add_child(grow)
	for gb in [_bar_button("Случайный вид", 147, Color(0.16, 0.34, 0.4), garage.randomize_look), _bar_button("Магазин", 147, Color(0.42, 0.26, 0.1), func() -> void: shop.open())]:
		gb.custom_minimum_size.y = 40
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.add_theme_font_size_override("font_size", 16)
		grow.add_child(gb)
	var nick := LineEdit.new()
	nick.text = Profile.nickname
	nick.max_length = 20
	nick.placeholder_text = "Ваш ник"
	nick.custom_minimum_size = Vector2(300, 42)
	nick.add_theme_font_size_override("font_size", 19)
	nick.alignment = HORIZONTAL_ALIGNMENT_CENTER
	nick.text_changed.connect(func(t: String) -> void:
		if t.strip_edges() != "":
			Profile.nickname = t.strip_edges()
			Profile.save())
	gleft.add_child(nick)
	garage_info = _make_label(17 if ControlsScript.touch else 14)
	garage_info.custom_minimum_size = Vector2(300, 0)
	garage_info.set_meta("phone_keep", true)   # крупнее — и «Назад» уедет за экран
	garage_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	garage_info.modulate = Color(1, 1, 1, 0.75)
	gleft.add_child(garage_info)
	var ggap := Control.new()
	ggap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gleft.add_child(ggap)
	var gback := _bar_button("Назад", 300, Color(0.2, 0.24, 0.3), func() -> void:
		garage_panel.visible = false
		menu_panel.visible = true
		_refresh_profile_label()
		refresh_shop_btn())
	gback.custom_minimum_size.y = 46
	gleft.add_child(gback)
	var grightp := PanelContainer.new()
	grightp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grightp.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.BG, 0.94), Color(1, 1, 1, 0.12), 14, 1, 18, 14))
	gcols.add_child(grightp)
	var gright := VBoxContainer.new()
	gright.add_theme_constant_override("separation", 12)
	grightp.add_child(gright)
	garage.tab_bar = HFlowContainer.new()
	garage.tab_bar.add_theme_constant_override("h_separation", 4)
	gright.add_child(garage.tab_bar)
	var gscroll := ScrollContainer.new()
	gscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	gright.add_child(gscroll)
	garage_rows = VBoxContainer.new()
	garage_rows.custom_minimum_size = Vector2(800, 0)
	garage_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	garage_rows.add_theme_constant_override("separation", 12)
	gscroll.add_child(garage_rows)
	garage.rows = garage_rows
	garage_panel.visible = false

	# --- лобби: слева игроки и кнопки лобби, справа выбор режима и его настройки ---
	lobby_panel = _overlay(0.9)
	var lroot := HBoxContainer.new()
	lroot.anchor_left = 0.5
	lroot.anchor_right = 0.5
	lroot.anchor_bottom = 1.0
	lroot.offset_left = -616
	lroot.offset_right = 616
	lroot.offset_top = 18
	lroot.offset_bottom = -18
	lroot.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lroot.add_theme_constant_override("separation", 20)
	lobby_panel.add_child(lroot)
	# левая колонка
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(320, 0)
	side.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.BG, 0.94), Color(1, 1, 1, 0.12), 14, 1, 18, 16))
	lroot.add_child(side)
	var sbx := VBoxContainer.new()
	sbx.add_theme_constant_override("separation", 10)
	side.add_child(sbx)
	var lt := Label.new()
	lt.text = "Лобби"
	lt.add_theme_font_size_override("font_size", 32)
	sbx.add_child(lt)
	lobby_players_head = UiTheme.section("", 18)
	sbx.add_child(lobby_players_head)
	lobby_players = VBoxContainer.new()
	lobby_players.add_theme_constant_override("separation", 6)
	sbx.add_child(lobby_players)
	lobby_label = Label.new()   # мутатор недели
	lobby_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_label.custom_minimum_size = Vector2(284, 0)
	lobby_label.add_theme_font_size_override("font_size", 15)
	lobby_label.modulate = Color(1, 1, 1, 0.7)
	sbx.add_child(lobby_label)
	var sgap := Control.new()
	sgap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sgap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sbx.add_child(sgap)
	share_btn = _bar_button("Позвать друга" if Profile.on_phone() else "Скопировать приглашение", 284, Color("3fae5a"), func() -> void: lobby_status.text = invite.send())
	share_btn.custom_minimum_size.y = 46
	share_btn.add_theme_font_size_override("font_size", 17)
	sbx.add_child(share_btn)
	invite_btn = _bar_button("Пригласить друга в Steam", 284, Color("ff8a3d"), _on_invite)
	invite_btn.custom_minimum_size.y = 46
	invite_btn.add_theme_font_size_override("font_size", 17)
	sbx.add_child(invite_btn)
	lobby_tools = HBoxContainer.new()   # «Фразы» и «Заглушить…» (emotes.gd)
	lobby_tools.add_theme_constant_override("separation", 8)
	sbx.add_child(lobby_tools)
	var lexit := _bar_button("Выйти из лобби", 284, Color(0.38, 0.14, 0.12), func() -> void: _back_to_menu(""))
	lexit.custom_minimum_size.y = 46
	lexit.add_theme_font_size_override("font_size", 17)
	lexit.set_meta("pad_back", "focus")  # B не выкидывает из лобби сразу
	sbx.add_child(lexit)
	# правая колонка
	var lbox := VBoxContainer.new()
	lbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbox.alignment = BoxContainer.ALIGNMENT_CENTER
	lbox.add_theme_constant_override("separation", 12)
	lroot.add_child(lbox)
	lobby_wait_label = _make_label(22)
	lobby_wait_label.text = "Хост настраивает матч — сейчас выбрано:"
	lobby_wait_label.modulate = Color(1, 1, 1, 0.75)
	lbox.add_child(lobby_wait_label)
	rules.build_guest_box(lbox)
	lobby_modes = ModeMenuScript.new()
	lbox.add_child(lobby_modes)
	lobby_modes.setup(self, true)
	lobby_modes.picked.connect(func(mi: int) -> void:
		lobby_mode = mi
		lobby_status.text = ""
		_refresh_settings())
	lobby_modes.tour_pressed.connect(func() -> void: tour.open_setup(false))
	lobby_modes.roulette_pressed.connect(func() -> void: tour.open_setup(false, true))
	lobby_opts = _build_mode_opts(lbox, false)
	lobby_start_btn = _bar_button("", 420, Color("3fae5a"), func() -> void: call(MENU_MODES[lobby_mode][5]))
	lobby_start_btn.custom_minimum_size.y = 58
	lobby_start_btn.add_theme_font_size_override("font_size", 22)
	lobby_start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lobby_start_btn.set_meta("pad_first", true)
	lbox.add_child(lobby_start_btn)
	lobby_status = _make_label(16)
	lobby_status.custom_minimum_size = Vector2(860, 22)
	lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_status.add_theme_color_override("font_color", Color(1, 0.85, 0.55))
	lbox.add_child(lobby_status)

	# --- окно «Режим»: выбрали карточку в меню — настройки этого режима и «Играть» ---
	setup_panel = _overlay(0.82)
	setup_panel.visible = false
	var sp := PanelContainer.new()
	sp.custom_minimum_size = Vector2(860, 0)
	sp.set_anchors_preset(Control.PRESET_CENTER)
	sp.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sp.grow_vertical = Control.GROW_DIRECTION_BOTH
	setup_panel.add_child(sp)
	var sbox := VBoxContainer.new()
	sbox.add_theme_constant_override("separation", 14)
	sp.add_child(sbox)
	setup_title = _make_label(34)
	sbox.add_child(setup_title)
	setup_desc = _make_label(17)
	setup_desc.modulate = Color(1, 1, 1, 0.7)
	sbox.add_child(setup_desc)
	setup_opts = _build_mode_opts(sbox, true)
	var srow2 := HBoxContainer.new()
	srow2.alignment = BoxContainer.ALIGNMENT_CENTER
	srow2.add_theme_constant_override("separation", 14)
	sbox.add_child(srow2)
	var play := _bar_button("Играть с ботами", 300, Color("3fae5a"), _play_mode_setup)
	setup_play_btn = play
	play.set_meta("pad_first", true)
	srow2.add_child(play)
	setup_fav_btn = _bar_button("", 210, Color(0.2, 0.24, 0.3), func() -> void: menu_modes.toggle_fav(setup_mode))
	srow2.add_child(setup_fav_btn)
	srow2.add_child(_bar_button("Назад", 160, Color(0.2, 0.24, 0.3), func() -> void: setup_panel.visible = false))
	ui.remove_child(setup_panel)
	menu_panel.add_child(setup_panel)
	_refresh_settings()

	# --- HUD ---
	hurt_overlay = ColorRect.new()
	hurt_overlay.color = Color(0.8, 0.05, 0.05, 0.0)
	hurt_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hurt_overlay)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	score_label = _make_label(18)
	score_label.position = Vector2(340, 0)
	score_label.size = Vector2(600, 22)
	score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	score_label.add_theme_constant_override("outline_size", 5)
	hud.add_child(score_label)
	center_label = _make_label(42)
	center_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	center_label.offset_left = 60
	center_label.offset_right = -60
	center_label.offset_bottom = -210   # камера держит свой танк в середине экрана — текст выше, чтобы не закрывать его
	center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_label.add_theme_color_override("font_outline_color", Color.BLACK)
	center_label.add_theme_constant_override("outline_size", 8)
	center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(center_label)
	death_label = _make_label(24)
	death_label.position = Vector2(340, 150)
	death_label.size = Vector2(600, 70)
	death_label.add_theme_color_override("font_outline_color", Color.BLACK)
	death_label.add_theme_constant_override("outline_size", 6)
	death_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(death_label)
	toast_label = _make_label(22)
	toast_label.position = Vector2(290, 104)
	toast_label.size = Vector2(700, 34)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # длинное задание не лезет за края
	toast_label.add_theme_color_override("font_color", Color("ffe08a"))
	toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
	toast_label.add_theme_constant_override("outline_size", 6)
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(toast_label)
	cards_left = Label.new()
	cards_left.position = Vector2(28, 560)
	cards_left.size = Vector2(260, 140)
	cards_left.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	cards_left.add_theme_color_override("font_color", PLAYER_COLORS[0])
	cards_left.add_theme_color_override("font_outline_color", Color.BLACK)
	cards_left.add_theme_constant_override("outline_size", 5)
	hud.add_child(cards_left)
	cards_right = Label.new()
	cards_right.position = Vector2(992, 560)
	cards_right.size = Vector2(260, 140)
	cards_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cards_right.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	cards_right.add_theme_color_override("font_color", PLAYER_COLORS[1])
	cards_right.add_theme_color_override("font_outline_color", Color.BLACK)
	cards_right.add_theme_constant_override("outline_size", 5)
	hud.add_child(cards_right)
	# --- «Полигон»: панель прокачки ---
	poly_panel = VBoxContainer.new()
	poly_panel.position = Vector2(14, 440)
	poly_panel.size = Vector2(300, 260)
	poly_panel.add_theme_constant_override("separation", 2)
	poly_panel.visible = false
	hud.add_child(poly_panel)
	var ph := _make_label(15)
	ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ph.add_theme_color_override("font_outline_color", Color.BLACK)
	ph.add_theme_constant_override("outline_size", 4)
	poly_panel.add_child(ph)
	poly_rows = [ph]
	var stat_cols := [Color("7ee0b0"), Color("ff8a8a"), Color("ff9f5a"), Color("8fd0ff"), Color("ffe066"), Color("ff6b6b"), Color("c9a0ff"), Color("6ec6ff")]
	for i in 8:
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(290, 25)
		sb.add_theme_font_size_override("font_size", 14)
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sb.focus_mode = Control.FOCUS_NONE
		_style_bar(sb, stat_cols[i].darkened(0.55))
		sb.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.75))
		var si: int = i
		sb.pressed.connect(func() -> void: arena.poly.request_stat(si))
		sb.tooltip_text = tr(arena.poly.STAT_HINTS[i]) + "\n★ " + tr(arena.poly.MASTERY[i][0]) + ": " + tr(arena.poly.MASTERY[i][1])
		poly_panel.add_child(sb)
		poly_rows.append(sb)
	var rb := Button.new()   # видна, пока ждём возрождения
	rb.text = "Собрать танк заново"
	rb.custom_minimum_size = Vector2(290, 25)
	rb.add_theme_font_size_override("font_size", 14)
	rb.focus_mode = Control.FOCUS_NONE
	_style_bar(rb, Color("4a4f66"))
	rb.visible = false
	rb.pressed.connect(func() -> void: arena.poly.request_rebuild())
	poly_panel.add_child(rb)
	poly_rows.append(rb)
	# --- «Штурм»: панель стройки ---
	siege_panel = Control.new()
	siege_panel.position = Vector2(0, 588)
	siege_panel.size = Vector2(1280, 110)
	siege_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	siege_panel.visible = false
	hud.add_child(siege_panel)
	siege_hint = _make_label(17)
	siege_hint.size = Vector2(1280, 26)
	siege_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	siege_hint.add_theme_constant_override("outline_size", 5)
	siege_panel.add_child(siege_hint)
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.add_theme_constant_override("separation", 10)
	srow.position = Vector2(0, 34)
	srow.size = Vector2(1280, 54)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	siege_panel.add_child(srow)
	for spec in [["wall", Color("6b6f78")], ["turret", Color("8a5a2b")], ["mini", Color("3a6b4a")], ["upgrade", Color("7a4ab0")], ["ready", Color("2f8a4a")]]:
		var key: String = spec[0]
		var sbtn := _bar_button("", 170 if key != "upgrade" else 230, spec[1], func() -> void: _siege_button(key))
		sbtn.add_theme_font_size_override("font_size", 16)
		sbtn.focus_mode = Control.FOCUS_NONE
		srow.add_child(sbtn)
		siege_btns[key] = sbtn
	var abh: Control = preload("res://scripts/ability_hud.gd").new()
	abh.game = self
	abh.position = Vector2(500, 632)
	abh.size = Vector2(280, 40)
	abh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(abh)
	var ch: Control = CannonHudScript.new()
	ch.mode = cannon
	cannon.hud = ch
	hud.add_child(ch)
	ch.build()
	minimap = MinimapScript.new()
	minimap.game = self
	minimap.position = Vector2(16, 16)
	minimap.size = Vector2(180, 120)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(minimap)
	var bb: Control = preload("res://scripts/boss_bar.gd").new()
	bb.game = self
	bb.size = Vector2(430, 100)
	bb.position = Vector2(425, 29)
	bb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bb)
	boss_bar = bb
	var fa: Control = preload("res://scripts/foe_arrows.gd").new()
	fa.name = "FoeArrows"
	fa.game = self
	fa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(fa)
	hud.move_child(fa, 0)
	board_label = Label.new()
	board_label.position = Vector2(960, 30)
	board_label.size = Vector2(300, 220)
	board_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	board_label.add_theme_color_override("font_outline_color", Color.BLACK)
	board_label.add_theme_constant_override("outline_size", 4)
	hud.add_child(board_label)
	level_label = _make_label(16)
	level_label.position = Vector2(340, 690)
	level_label.size = Vector2(600, 24)
	level_label.add_theme_color_override("font_outline_color", Color.BLACK)
	level_label.add_theme_constant_override("outline_size", 4)
	hud.add_child(level_label)
	var plates: Control = HudPlates.new()
	plates.game = self
	hud.add_child(plates)
	hud.move_child(plates, 0)
	offer_row = HBoxContainer.new()
	offer_row.position = Vector2(240, 570)
	offer_row.size = Vector2(800, 112)
	offer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	offer_row.add_theme_constant_override("separation", 12)
	offer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE  # пустой ряд не должен глотать клики (под ним кнопки стройки «Штурма»)
	hud.add_child(offer_row)
	offer_hint = _make_label(15)
	offer_hint.position = Vector2(340, 546)
	offer_hint.size = Vector2(600, 22)
	offer_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	offer_hint.add_theme_constant_override("outline_size", 4)
	offer_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(offer_hint)

	# --- выбор карточки (дуэль) ---
	pick_panel = _overlay(0.6)
	var pbox := _center_box(pick_panel, 20)
	pick_title = _make_label(32)
	pbox.add_child(pick_title)
	pick_hint = _make_label(18)
	pbox.add_child(pick_hint)
	pick_row = HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 24)
	pick_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pbox.add_child(pick_row)
	pick_confirm = _make_button("Взять", func() -> void: _card_screen_choose(_cs_sel))
	pick_confirm.custom_minimum_size = Vector2(320, 54)
	pick_confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pbox.add_child(pick_confirm)
	pick_owned = _make_label(16)
	pick_owned.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pick_owned.custom_minimum_size = Vector2(900, 0)
	pbox.add_child(pick_owned)

	# --- конец матча ---
	over_panel = _overlay(0.7)
	var obox := _card_box(over_panel, 10, 460)
	over_label = _make_label(OVER_FONT)
	obox.add_child(over_label)
	over_wait = _make_label(16)
	over_wait.modulate = Color(1, 1, 1, 0.7)
	obox.add_child(over_wait)
	continue_btn = _make_button("", host_continue)
	_style_bar(continue_btn, Color("3fae5a"))
	obox.add_child(continue_btn)
	first_btn = _make_button("В бой: «Раунды» с ботами", _start_bot_ffa)   # после обучения — сразу играть, а не искать режим в меню
	_style_bar(first_btn, Color("3fae5a"))
	first_btn.visible = false
	obox.add_child(first_btn)
	rematch_btn = _make_button("Реванш", _rematch)
	obox.add_child(rematch_btn)
	obox.add_child(_make_button("Итоги матча", show_recap))
	lobby_back_btn = _make_button("В лобби — выбрать другой режим", host_back_to_lobby)
	obox.add_child(lobby_back_btn)
	obox.add_child(_make_button("Выйти в меню", func() -> void: _back_to_menu("")))
	obox.add_child(_make_button("Выйти из игры", _quit_game))

	# --- итоги матча ---
	recap_panel = _overlay(0.93)
	recap_panel.visible = false
	recap_box = _card_box(recap_panel, 12, 1000)
	scoreboard = ScoreboardScript.new()
	scoreboard.game = self
	ui.add_child(scoreboard)
	tutorial.build_ui(ui)
	tour.build_ui()
	# растягиваемый интерфейс: меню — колонкой по центру, HUD — по краям экрана
	for pnl in [menu_panel, garage_panel, recap_panel]:
		UiFit.frame(pnl)
	UiFit.pin_children(hud)
	UiFit.pin_children(siege_panel)
	if ControlsScript.touch:
		_phone_layout()
	editor.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	editor.offset_left = -640
	editor.offset_top = -360
	editor.offset_right = 640
	editor.offset_bottom = 360
	bugreport = BugScript.new()
	bugreport.game = self
	ui.add_child(bugreport)
	bugreport.setup()
	UiFit.frame(bugreport, true)
	updater = UpdaterScript.new()
	updater.game = self
	ui.add_child(updater)
	updater.setup()
	UiFit.frame(updater, true)
	fps_label = Label.new()
	fps_label.position = Vector2(8, 698)
	fps_label.size = Vector2(200, 20)
	UiFit.pin(fps_label)
	fps_label.add_theme_font_size_override("font_size", 13)
	fps_label.modulate = Color(0.7, 1.0, 0.7, 0.8)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ui.add_child(fps_label)
	apply_graphics()

	# --- между раундами арены ---
	round_panel = _overlay(0.78)
	round_panel.visible = false
	var rbox := _center_box(round_panel, 10)
	round_title = _make_label(30)
	rbox.add_child(round_title)
	round_label = _make_label(17)
	rbox.add_child(round_label)
	round_cards = HBoxContainer.new()
	round_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	round_cards.add_theme_constant_override("separation", 18)
	rbox.add_child(round_cards)
	round_status = _make_label(16)
	rbox.add_child(round_status)
	var rrow := HBoxContainer.new()
	rrow.alignment = BoxContainer.ALIGNMENT_CENTER
	rrow.add_theme_constant_override("separation", 12)
	rbox.add_child(rrow)
	round_next_btn = _make_button("Следующий раунд", func() -> void: arena.host_next_round())
	round_finish_btn = _make_button("Закончить матч", func() -> void: arena.host_finish_rounds())
	rrow.add_child(round_next_btn)
	rrow.add_child(round_finish_btn)
	round_lobby_btn = _make_button("В лобби", host_back_to_lobby)
	rrow.add_child(round_lobby_btn)
	rrow.add_child(_make_button("Выйти в меню", func() -> void: _back_to_menu("")))

	# --- пауза (Esc) — игра по сети не останавливается ---
	pause_panel = _overlay(0.6)
	pause_panel.visible = false
	var pzbox := _card_box(pause_panel, 8, 440)
	var pt := _make_label(34)
	pt.text = "Пауза"
	pzbox.add_child(pt)
	var pt2 := _make_label(15)
	pt2.text = tr("матч идёт дальше, ваш танк стоит") + " · Rcft " + Profile.version_text()
	pt2.modulate = Color(1, 1, 1, 0.55)
	pzbox.add_child(pt2)
	var pgap := Control.new()
	pgap.custom_minimum_size = Vector2(0, 6)
	pzbox.add_child(pgap)
	pause_resume_btn = _make_button("Продолжить (Esc)", func() -> void: _set_pause(false))
	pause_resume_btn.set_meta("pad_back", true)
	pzbox.add_child(pause_resume_btn)
	if not ControlsScript.touch:
		pzbox.add_child(_make_button("Полный экран (F11)", _toggle_fullscreen))
	pzbox.add_child(_make_button("Настройки", open_settings))
	pzbox.add_child(_make_button("Сообщить о баге", func() -> void: bugreport.open()))
	pause_music_btn = _make_button("", func() -> void:
		Profile.music_on = not Profile.music_on
		Profile.save()
		Sfx.play_music(Sfx.wanted_music)
		_refresh_pause())
	pzbox.add_child(pause_music_btn)
	if not ControlsScript.touch:
		pzbox.add_child(_make_button("Папка с логами сети (F3 — таблица)", func() -> void: diag.open_logs_folder()))
	pause_finish_btn = _make_button("Закончить матч и показать итоги", func() -> void:
		_set_pause(false)
		host_finish_match())
	pzbox.add_child(pause_finish_btn)
	pause_lobby_btn = _make_button("Прервать матч — все в лобби", func() -> void:
		_set_pause(false)
		host_back_to_lobby())
	pzbox.add_child(pause_lobby_btn)
	pzbox.add_child(_make_button("Выйти в меню", func() -> void:
		_set_pause(false)
		_back_to_menu("")))
	pzbox.add_child(_make_button("Выйти из игры", _quit_game))


const HINTS := {
	"duel": "Дуэль: ЛКМ — огонь, ПКМ или E — щит. Снаряды отскакивают от стен.\nДва выигранных боя — раунд. Кто его проиграл, берёт карточку-улучшение.",
	"ffa": "«Раунды»: последний выживший выигрывает бой, два боя — раунд. Остальные берут карточку.\nКарточки копятся: ищите сочетания со звёздочкой ★.",
	"teams": "2 на 2: своих не раните. Два выигранных боя — раунд, проигравшие берут карточки.\nКолёсико мыши (G) — метка для напарника.",
	"ffa_arena": "«Арена»: собирайте жёлтую энергию — за уровни дают карточки (Tab или после гибели).\nНа 5-м уровне — класс танка. Shift — ускорение.",
	"coop": "«Оборона»: отбивайте волны врагов, красные стрелки показывают, откуда они идут.\nПосле волны — карточка, каждая 5-я волна — босс.",
	"poly": "«Полигон»: стреляйте по фигурам за опыт. Очков хватит на три характеристики из восьми (клавиши 1–8).\nНа 15, 30 и 45 уровне — новый класс (Tab).",
	"race": "«Гонки»: езжайте по стрелке через жёлтые кольца. Капсулы дают предметы, применить — ЛКМ или E.\nShift в повороте — занос: отпустите, когда искры сменят цвет, и будет рывок.",
	"race_tt": "Заезд на время: езжайте по стрелке через жёлтые кольца, три круга.\nПрозрачный танк — ваш лучший заезд. Shift в повороте — занос с рывком.",
	"live": "Живая карта: портал выпустит вас и снаряд из второго того же цвета.\nСтены с полосами ездят и толкают, лента тащит по стрелкам.",
	"football": "«Футбол»: толкайте мяч в чужие ворота корпусом, выстрелами и взрывами.\nПосле гола пропустившие берут карточку.",
	"hill": "«Царь горы»: стойте в круге в центре карты — по очку в секунду.\nПока рядом соперник, очков нет никому.",
	"cannon": "«Канонада»: зажмите ЛКМ и тяните от танка — направление и сила. Пробел — огонь.\nКолёсико — выбор снаряда, A / D — проехать. Следите за ветром.",
	"siege": "«Штурм»: сейчас стройка. Выберите постройку внизу и поставьте ЛКМ на своей базе.\nВ бою везите вражеский флаг к себе.",
	"trek": "«Поход»: вместе идёте по карте и сами выбираете путь. Здоровье, карточки и запчасти переходят из боя в бой.\nПодбитого поднимает союзник: постойте рядом 3 секунды. Запасной танк вернёт погибшего сам. Погибли все — поход начинается заново.",
}


func _hint_text(key: String) -> String:
	# про таблицу и фразы — один раз, в самой первой подсказке: длинный текст перед боем никто не дочитывает
	return ControlsScript.kt(HINTS[key]) + ("\n" + ControlsScript.kt("Держите Tab — таблица: счёт и карточки всех игроков.") + " " + emotes.hint() if Profile.hints_seen.size() <= 1 else "")


func maybe_show_hint(key: String) -> void:
	if autotest or tutorial.on or not Profile.hints_on or Profile.hints_seen.has(key) or not HINTS.has(key):
		return
	Profile.hints_seen.append(key)
	Profile.save()
	if hint_panel != null:
		hint_panel.queue_free()
	var p := PanelContainer.new()
	var sb := UiTheme.box(Color(0.06, 0.08, 0.12, 0.88), Color(1, 0.85, 0.4, 0.7), 10, 2, 14, 14)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(900, 0)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_top = 74
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	var l := Label.new()
	l.text = _hint_text(key)
	p.set_meta("key", key)
	p.set_meta("label", l)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(870, 0)
	l.add_theme_font_size_override("font_size", 17)
	box.add_child(l)
	var b := Button.new()
	b.text = "Понятно (B)" if ControlsScript.pad else "Понятно"
	p.set_meta("btn", b)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.pressed.connect(func() -> void: p.queue_free())
	box.add_child(b)
	ui.add_child(p)
	hint_panel = p
	var tw := p.create_tween()   # живёт вместе с подсказкой: закрыли раньше — таймера больше нет
	tw.tween_interval(25.0)
	tw.tween_callback(p.queue_free)


## Подсказки с названиями кнопок: переписать, когда взяли геймпад или вернулись к мыши.
func refresh_key_hints() -> void:
	refresh_mode_menus()
	help_label.text = ControlsScript.kt("WASD — езда · мышь — прицел · ЛКМ/пробел — огонь · ПКМ/E — способность · R — перезарядка · Shift — ускорение (арена) · Tab — таблица")
	_refresh_pause()
	tutorial.refresh_text()
	if card_screen_open() and _cs_ready:
		_refresh_pick_hint()
	for b in pick_row.get_children():
		b.queue_redraw()
	if is_instance_valid(hint_panel) and hint_panel.has_meta("key"):
		hint_panel.get_meta("label").text = _hint_text(hint_panel.get_meta("key"))
		hint_panel.get_meta("btn").text = "Понятно (B)" if ControlsScript.pad else "Понятно"
	refresh_arena_hud()


func _force_pad() -> void:
	pad_nav._set_pad(true)


func refresh_shop_btn() -> void:
	home.refresh()


func refresh_progress_btn() -> void:
	home.refresh()
	_refresh_mutator_btns()


func open_settings(tab := "") -> void:
	if settings_panel == null:
		settings_panel = SettingsScript.new()
		settings_panel.game = self
		ui.add_child(settings_panel)
	settings_panel.open(tab)
	settings_panel.move_to_front()


func _refresh_map_btns() -> void:
	var n: String = custom_map.get("name", "")
	for b in map_btns:
		var nm: String = n if n != "" else tr("случайная")
		b.text = nm if b.has_meta("short") else tr("Карта раундов: %s") % nm
		b.disabled = phase == Phase.WAITING and not multiplayer.is_server()


func _cycle_map() -> void:
	var names_list: Array = [""] + MapEditorScript.list_maps()
	var cur: String = custom_map.get("name", "")
	var i := (names_list.find(cur) + 1) % names_list.size()
	custom_map = {} if names_list[i] == "" else MapEditorScript.load_map(names_list[i])
	_refresh_map_btns()


func _editor_selftest() -> void:
	# отладка: имитирует мышь — рисует стену, ставит ящик, печатает, что попало в карту
	var send := func(pos: Vector2, pressed: bool, btn := MOUSE_BUTTON_LEFT) -> void:
		var m := InputEventMouseMotion.new()
		m.position = pos
		m.global_position = pos
		Input.parse_input_event(m)
		var e := InputEventMouseButton.new()
		e.button_index = btn
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
	send.call(Vector2(300, 200), true)
	await get_tree().process_frame
	send.call(Vector2(500, 260), false)
	await get_tree().process_frame
	await get_tree().process_frame
	var hovered := get_viewport().gui_get_hovered_control()
	print("[editor] rect=", editor.get_global_rect(), " vis=", editor.is_visible_in_tree(), " filter=", editor.mouse_filter)
	print("[editor] walls=%d hovered=%s" % [editor.map["walls"].size(), hovered.get_path() if hovered else "none"])
	editor._name_edit.text = "selftest"
	editor._save()
	print("[editor] status: ", editor._status.text, " maps=", MapEditorScript.list_maps())
	editor._test()
	await get_tree().create_timer(2.0).timeout
	print("[editor] after test: mode=%s tanks=%d custom=%s" % [mode, tanks.size(), custom_map.get("name", "")])


func _open_editor() -> void:
	menu_panel.visible = false
	editor.open_editor()


func _refresh_profile_label() -> void:
	home.refresh()


func _show_garage() -> void:
	garage.open()


## Выбор дизайна. Первый вход: только три новых; из настроек — и прежние стили тоже.
func open_design(done := Callable()) -> void:
	if phase != Phase.MENU:
		return
	if design_pick == null:
		design_pick = load("res://scripts/design_pick.gd").new()
		design_pick.game = self
		ui.add_child(design_pick)
	design_pick.open(done)


func set_gfx_style(id: String) -> void:
	Profile.gfx_style = id
	Profile.save()
	Art.set_style(id)
	if phase == Phase.MENU:
		set_world(DUEL_RECT, LAYOUTS[0]["walls"])


func _rematch() -> void:
	var humans: Array = []
	for id in players:
		if ai_driven(id):
			continue
		if id != 1 and not multiplayer.get_peers().has(id):
			continue
		humans.append(id)
	if mode == "arena":
		var ally := 0
		for id in players:
			if id < 0 and arena.score.has(id) and teams.get(id, 0) == 0 and not arena.bosses.has(id):
				ally += 1
		arena.host_start(humans, arena.submode, ally)
		return
	# состав прежний, если все люди на месте
	for id in players:
		if not ai_driven(id) and not humans.has(id):
			_back_to_menu("Игрок отключился.")
			return
	_start_duel(players.duplicate(), teams.duplicate(), race.on, sub_mode())


## Отладка: `--ability-test` — по очереди применяет каждую способность и проверяет результат.
var _volley_seen := 0


func _ability_test() -> void:
	live_maps = false
	debug_god = true   # иначе раунд иногда кончается посреди проверки
	debug_layouts = [0]
	_start_bot_match()
	while phase != Phase.FIGHT:
		await get_tree().process_frame
	var fails := 0
	for kind in Cards.ABILITIES.keys():
		var me: Node2D = tanks.get(1)
		var foe: Node2D = tanks.get(BOT_ID)
		if me == null or foe == null:
			break
		# карточка способности через обычный путь карточек
		Cards.apply(stats[1], "ab_" + kind)
		me.st = stats[1]
		me.use_ai = false
		foe.use_ai = false
		me.position = Vector2(400, 360)
		me.rotation = 0.0
		me.turret_angle = 0.0
		foe.position = Vector2(560, 360)
		foe.push = Vector2.ZERO
		me.hp = 40.0
		foe.hp = 9999.0
		me.ability_cd = 0.0
		if kind == "blink":
			_clear_temp_walls()
		var bullets_before := bullet_layer.get_child_count()
		var mines_before := mines.size()
		me._use_ability()
		await get_tree().process_frame
		_volley_seen = bullet_layer.get_children().filter(func(b): return String(b.name).begins_with("H_1_")).size()
		var rocket_seen: bool = bullet_layer.get_children().any(func(b): return String(b.name).begins_with("R_1_"))
		var hp_now: float = me.hp
		await get_tree().create_timer(0.12).timeout
		var ok := false
		match kind:
			"block": ok = me.block_left > 0.0
			"shield": ok = me.block_left > 1.5
			"dash": ok = me.push.length() > 100.0 or me.position.x > 430.0
			"mine": ok = mines.size() > mines_before
			"repair": ok = hp_now >= 79.0
			"aura": ok = hp_now >= 69.0
			"pulse": ok = foe.slow_left > 0.0 or foe.position.x > 600.0
			"volley": ok = _volley_seen >= 12
			"overdrive": ok = me.overdrive_left > 0.0
			"rocket": ok = rocket_seen
			"mirror": ok = me.reflect_left > 0.5
			"wall": ok = temp_walls.size() == 1
			"blink": ok = me.position.x > 465.0
		var cd_ok: bool = me.ability_cd > 0.5
		print(tr("[abtest] %s %s (перезарядка %.1f, в HUD «%s»)") % [kind, "OK" if ok and cd_ok else "FAIL", me.ability_cd, Cards.ABILITIES[kind][0]])
		if not (ok and cd_ok):
			fails += 1
		await get_tree().create_timer(0.3).timeout
	# сброс к новому раунду: таймеры способности не должны переезжать
	var t1: Node2D = tanks.get(1)
	t1.ability_cd = 5.0
	t1.overdrive_left = 3.0
	t1.block_left = 2.0
	_host_next_round()
	await get_tree().create_timer(0.3).timeout
	var t2: Node2D = tanks.get(1)
	var reset_ok: bool = t2.ability_cd == 0.0 and t2.overdrive_left == 0.0 and t2.block_left == 0.0
	print(tr("[abtest] сброс в новом раунде %s") % ("OK" if reset_ok else "FAIL"))
	if not reset_ok:
		fails += 1
	print("[abtest] DONE fails=%d" % fails)
	get_tree().quit()


func _poison_demo() -> void:
	_start_bot_ffa()
	while phase != Phase.FIGHT:
		await get_tree().process_frame
	var spots := [Vector2(430, 330), Vector2(640, 330), Vector2(850, 330)]
	var i := 0
	for id in tanks:
		var t: Node2D = tanks[id]
		t.use_ai = false
		t.position = spots[i % 3]
		t.rotation = 0.0
		stats[id]["cloud"] = 12.0
		i += 1
	var foe := BOT_ID
	host_cloud(Vector2(430, 480), 1)
	host_cloud(Vector2(850, 480), foe)
	host_poison(1, foe, 45.0)
	for id in tanks:
		if id != 1:
			rpc_status(id, 0.4, 3.0 if id == foe else 0.0, 0.0 if id == foe else 3.0, Vector2.ZERO)


## Отладка: `--poison-test` — проверяет правила яда: урон, сложение, щиты, облака, лечение, заражение, сброс.
func _poison_test() -> void:
	live_maps = false
	names = {1: my_name(), BOT_ID: "B", BOT_ID - 1: "C"}
	_start_duel([1, BOT_ID, BOT_ID - 1], {1: 0, BOT_ID: 1, BOT_ID - 1: 2})
	var fails := [0]
	var check := func(what: String, ok: bool, info: String = "") -> void:
		print("[poison] %s %s %s" % ["OK  " if ok else "FAIL", what, info])
		if not ok:
			fails[0] += 1
	var b := BOT_ID
	var c := BOT_ID - 1
	var prep := func(cards: Array) -> void:
		Cards.mutator = ""  # мутатор недели (например, «поджигает») исказил бы числа
		_host_next_round()
		countdown = 0.05
		while phase != Phase.FIGHT:
			await get_tree().process_frame
		for id in tanks:
			tanks[id].use_ai = false
			tanks[id].protect_left = 0.0
			stats[id] = Cards.base_stats()
			tanks[id].st = stats[id]
			tanks[id].hp = 100.0
			tanks[id].shield_left = 0
			tanks[id].position = {1: Vector2(100, 60), b: Vector2(640, 60), c: Vector2(1180, 660)}[id]
		for card in cards:
			Cards.apply(stats[1], card)
	var hit := func(id: int) -> void:   # попадание снарядом игрока через обычный путь
		var bl: Node2D = BulletScript.new()
		bl.game = self
		bl.owner_id = 1
		bl.effects = true
		bl.damage = float(stats[1]["damage"])
		bl.position = tanks[id].position
		bullet_layer.add_child(bl)
		host_check_bullet(bl)
	var wait := func(t: float) -> void:
		await get_tree().create_timer(t).timeout
	var base := float(Cards.BASE_STATS["damage"])

	await prep.call(["poison"])
	hit.call(b)
	var instant: float = 100.0 - tanks[b].hp
	check.call("сразу наносится 30%", absf(instant - base * 0.3) < 0.1, "%.1f" % instant)
	check.call("обречённое здоровье видно", absf(tanks[b].poison_pending - base * 1.7) < 0.1)
	await wait.call(5.0)
	check.call("всего ×2", absf(100.0 - tanks[b].hp - base * 2.0) < 0.2, "%.1f" % (100.0 - tanks[b].hp))
	check.call("яд закончился", not _poisons.has(b) and tanks[b].poison_left <= 0.0)

	await prep.call(["poison"])
	hit.call(b)
	await wait.call(1.0)
	hit.call(b)
	tanks[b].hp = 200.0
	var pend: float = tanks[b].poison_pending
	await wait.call(5.0)
	check.call("попадания складываются", _poisons.is_empty() and absf(200.0 - tanks[b].hp - pend) < 0.2 and pend > base * 1.7 * 1.5, "%.1f" % pend)

	await prep.call(["poison", "toxic"])
	tanks[b].shield_left = 1
	hit.call(b)
	check.call("щит не пропускает яд и облако", tanks[b].hp == 100.0 and tanks[b].shield_left == 0 and not _poisons.has(b) and clouds.is_empty())
	tanks[b].shield_left = 1
	host_cloud(tanks[b].position, 1)
	await wait.call(1.2)
	check.call("щит держит чужое облако", tanks[b].hp == 100.0 and tanks[b].shield_left == 1 and clouds.size() == 1)
	tanks[b].shield_left = 0
	tanks[b].block_left = 9.0
	await wait.call(1.0)
	check.call("«Блок» держит облако", tanks[b].hp == 100.0)

	await prep.call(["toxic"])
	host_cloud(tanks[b].position, 1)
	host_cloud(tanks[b].position + Vector2(40, 0), 1)
	host_cloud(tanks[1].position, 1)
	check.call("облака создаются", clouds.size() == 3)
	await wait.call(2.0)
	var lost: float = 100.0 - tanks[b].hp
	check.call("облака одного стрелка не складываются", lost > 11.0 and lost < 31.0, "%.1f за 2 с" % lost)
	check.call("своё облако не ранит", tanks[1].hp == 100.0)
	await wait.call(2.5)
	check.call("облака исчезают", clouds.is_empty() and cloud_layer.get_child_count() == 0)
	for i in 7:
		host_cloud(Vector2(150 + i * 120, 400), 1)
	check.call("не больше %d облаков" % CLOUD_MAX, clouds.size() == CLOUD_MAX)
	teams[b] = teams[1]
	host_cloud(tanks[b].position, 1)
	tanks[b].hp = 100.0
	_poisons.clear()
	await wait.call(1.2)
	check.call("союзника облако не ранит", tanks[b].hp == 100.0)
	teams[b] = 1

	await prep.call(["parasite"])
	tanks[1].hp = 50.0
	hit.call(b)
	await wait.call(5.0)
	check.call("паразит лечит на половину", absf(tanks[1].hp - 50.0 - base * 0.35 * 0.5) < 0.2, "+%.1f" % (tanks[1].hp - 50.0))

	await prep.call(["poison", "toxic", "syn_plague"])
	tanks[c].position = tanks[b].position + Vector2(120, 0)
	tanks[b].hp = base * 0.3 + 3.0
	hit.call(b)
	await wait.call(1.0)
	check.call("заражение соседа при гибели", tanks[b].dead and _poisons.has(c) and phase == Phase.FIGHT)
	var c_hp: float = tanks[c].hp
	await wait.call(1.0)
	check.call("заражённый теряет здоровье", tanks[c].hp < c_hp)

	hit.call(c)
	_host_next_round()
	check.call("новый раунд: яда и облаков нет", _poisons.is_empty() and clouds.is_empty() and tanks[c].poison_left == 0.0)
	countdown = 0.05
	for id in tanks:
		tanks[id].use_ai = false
	await wait.call(1.5)
	check.call("после сброса урона нет", tanks[c].hp >= float(tanks[c].st["max_hp"]) - 0.1)
	print("[poison] DONE fails=%d" % fails[0])
	get_tree().quit()


## Экран итогов матча (данные от хоста в recap.data).
func show_recap() -> void:
	if recap.data.is_empty() or recap_panel == null:
		return
	for c in recap_box.get_children():
		recap_box.remove_child(c)
		c.queue_free()
	var d: Dictionary = recap.data
	var title := _make_label(32)
	title.text = tr("Итоги матча — %s") % tr(d["mode"])
	recap_box.add_child(title)
	recap_show = WinnersScript.new()
	recap_show.game = self
	recap_box.add_child(recap_show)
	recap_show.box = recap_box
	recap_show.show_ids(match_winners)
	# награды — плашками в две колонки
	var awards := GridContainer.new()
	awards.columns = 2
	awards.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	awards.add_theme_constant_override("h_separation", 10)
	awards.add_theme_constant_override("v_separation", 8)
	recap_box.add_child(awards)
	for h in d["hl"]:
		var ap := PanelContainer.new()
		ap.custom_minimum_size = Vector2(470, 0)
		ap.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 0.78, 0.3, 0.08), Color(1, 0.78, 0.3, 0.35), 8, 1, 12, 6))
		var l := Label.new()
		l.text = "★  " + h
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # с длинными именами — в две строки, а не обрезать
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
		ap.add_child(l)
		awards.add_child(ap)
	var show_wins: bool = d["rows"].any(func(r): return int(r["wins"]) > 0)
	var cols := [["Игрок", 200], ["Победы", 80], ["Уничтожил", 100], ["Погиб", 70], ["Урон", 80], ["Карточки", 400]]
	if not show_wins:
		cols.remove_at(1)
	var table := VBoxContainer.new()
	table.add_theme_constant_override("separation", 4)
	recap_box.add_child(table)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var hpad := Control.new()
	hpad.custom_minimum_size = Vector2(14, 0)
	head.add_child(hpad)
	for c in cols:
		var hl := Label.new()
		hl.text = c[0]
		hl.custom_minimum_size = Vector2(c[1], 0)
		hl.add_theme_font_size_override("font_size", 14)
		hl.modulate = Color(1, 1, 1, 0.55)
		head.add_child(hl)
	table.add_child(head)
	var rows: Array = d["rows"].duplicate()
	rows.sort_custom(func(a, b): return int(a["wins"]) * 100000 + int(a["kills"]) * 1000 + int(a["dmg"]) > int(b["wins"]) * 100000 + int(b["kills"]) * 1000 + int(b["dmg"]))
	var me := multiplayer.get_unique_id()
	for i in rows.size():
		var r: Dictionary = rows[i]
		var mine := int(r["id"]) == me
		var rp := PanelContainer.new()
		rp.add_theme_stylebox_override("panel", UiTheme.box(Color(0.2, 0.42, 0.32, 0.35) if mine else Color(1, 1, 1, 0.05 if i % 2 == 0 else 0.025), Color(0.5, 1, 0.75, 0.4) if mine else Color(0, 0, 0, 0), 8, 1, 14, 6))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		rp.add_child(hb)
		var cards: Array = r["cards"]
		var vals := [("%d. " % (i + 1)) + str(r["name"]), str(r["wins"]), str(r["kills"]), str(r["deaths"]), str(r["dmg"]),
			", ".join(cards.slice(0, 6)) + (tr(" и ещё %d") % (cards.size() - 6) if cards.size() > 6 else "") if cards.size() > 0 else "—"]
		if not show_wins:
			vals.remove_at(1)
		for k in vals.size():
			var cl := Label.new()
			cl.text = vals[k]
			cl.custom_minimum_size = Vector2(cols[k][1], 0)
			var last: bool = k == vals.size() - 1
			cl.add_theme_font_size_override("font_size", 14 if last else 18)
			cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cl.size_flags_vertical = Control.SIZE_FILL
			if last:
				cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				cl.modulate = Color(1, 1, 1, 0.75)
			elif k == 0:
				cl.clip_text = true
				cl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			hb.add_child(cl)
		table.add_child(rp)
	var close := _bar_button("Дальше", 260, Color(0.2, 0.24, 0.3), func() -> void: recap_panel.visible = false)
	close.set_meta("pad_back", true)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	recap_box.add_child(row)
	# итоги открываются сами и закрывают собой «Реванш»: та же кнопка есть и здесь, чтобы не нажимать дважды
	if over_panel.visible and rematch_btn.visible and not tour.on:
		row.add_child(_bar_button("Реванш", 260, Color("3fae5a"), func() -> void:
			recap_panel.visible = false
			_rematch()))
	row.add_child(close)
	recap_panel.visible = true
	recap_panel.move_to_front()


## Первый запуск: предложить обучение (можно пропустить).
var offer_panel: Control


func _offer_tutorial() -> void:
	if phase != Phase.MENU or not menu_panel.visible:
		return
	var ov := _overlay(0.75)
	offer_panel = ov
	var box := _card_box(ov, 16, 700)
	var t := _make_label(30)
	t.text = "Впервые в Rcft?"
	box.add_child(t)
	var l := _make_label(18)
	l.text = "Короткое обучение (около 2 минут): езда, стрельба, способность\nи карточки между раундами. Его всегда можно пройти позже в меню."
	box.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	var go := _make_button("Пройти обучение", func() -> void:
		ov.queue_free()
		_start_tutorial())
	go.custom_minimum_size = Vector2(240, 50)
	_style_bar(go, Color("3fae5a"))
	row.add_child(go)
	var skip := func() -> void:
		ov.queue_free()
		Profile.tutorial_done = true
		Profile.save()
	var fight := _make_button("Сразу в бой", func() -> void:
		skip.call()
		_start_bot_ffa())
	fight.tooltip_text = "«Раунды» с лёгкими ботами"
	fight.custom_minimum_size = Vector2(200, 50)
	row.add_child(fight)
	var no := _make_button("В меню", skip)
	no.custom_minimum_size = Vector2(140, 50)
	row.add_child(no)


## Статус в списке друзей Steam: меню / лобби / режим и счёт.
func _update_presence() -> void:
	var t := "В меню"
	var n := names.size()
	if tutorial.on:
		t = "Проходит обучение"
	elif tour.on:
		t = tour.title() + " · " + tour.match_text(tour.idx + (0 if tour.finished() else 1))
	elif lobby_panel.visible:
		t = tr("В лобби (%d/%d) — можно присоединиться") % [n, MAX_PLAYERS]
	elif phase != Phase.MENU:
		var m: String = recap._mode_name()
		var humans := 0
		for id in players:
			if int(id) > 0:
				humans += 1
		t = "%s · %s" % [tr(m), tr("с ботами") if humans <= 1 else tr("%d игрока") % humans]
		if mode == "duel" and not race.on and not is_ffa() and wins.size() >= 2:
			t += tr(" · счёт %d:%d") % [int(wins.get(0, 0)), int(wins.get(1, 0))]
	if t != Net.presence_text:
		if autotest:
			print("[presence] ", t)
		Net.set_presence(t, n, MAX_PLAYERS)


# ---------- Мутатор недели ----------

func _refresh_mutator_btns() -> void:
	var m: Dictionary = Cards.week_mutator()
	if mutator_btn:
		mutator_btn.text = tr("Мутатор недели: %s — %s") % [tr(m["name"]), tr("вкл" if Profile.mutator_on else tr("выкл"))]
		mutator_btn.tooltip_text = tr("%s\nДействует в «Раундах», «Дуэли», «2 на 2», «Арене», «Обороне» и «Штурме», если вы хост.\nНажмите, чтобы включить или выключить.") % tr(str(m["desc"])).replace("\n", " ")
		mutator_btn.modulate = Color.WHITE if Profile.mutator_on else Color(1, 1, 1, 0.6)


## Хост решает, действует ли мутатор в этом матче, и сообщает всем.
func host_sync_mutator(allowed: bool) -> void:
	if not multiplayer.is_server():
		return
	var id: String = Cards.week_mutator()["id"] if allowed and Profile.mutator_on and not balance else ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mutator="):
			id = a.substr(10)
	rpc_set_mutator.rpc(id)


@rpc("authority", "call_local", "reliable")
func rpc_set_mutator(id: String) -> void:
	Cards.mutator = id
	var m: Dictionary = Cards.mutator_info(id)
	if m.is_empty():
		return
	if autotest:
		print("[mutator] ", id)
	flash_text(tr("Мутатор недели: «%s» — %s") % [tr(m["name"]), tr(str(m["desc"])).replace("\n", " ")], 4.0)


func _clean_st(st: Variant) -> Dictionary:
	if typeof(st) != TYPE_DICTIONARY:
		return {}
	return {"m": clampi(int(st.get("m", 0)), 0, 1000000), "w": clampi(int(st.get("w", 0)), 0, 1000000),
		"k": clampi(int(st.get("k", 0)), 0, 10000000), "lv": clampi(int(st.get("lv", 1)), 1, 999)}


# ---------- Ники ботов ----------
## Боты выглядят как обычные игроки: ник из списка, без повторов в одном матче.
const BOT_NICKS := ["Vortex", "Сокол", "Mira_7", "Grizzly", "Котик", "Nord", "Rex99", "Шмель", "Lynx", "Tumbler",
	"Барон", "Kasper", "Ёжик", "Blitz", "Morok", "Pixel", "Ворон", "Zefir", "Тайфун", "Orbit", "Dobro", "Kraken",
	"Луна", "Sparky", "Гром", "Neon", "Филин", "Rusty", "Батон", "Vega", "Comet", "Тундра", "Max_Power", "Shiro",
	"Медведь", "Flint", "Дрозд", "Ozzy", "Пират", "Raptor", "Кузя", "Atlas", "Snowy", "Хаски", "Jolt", "Север"]
var _bot_nick_order: Array = []


func bot_name(i: int) -> String:
	if i == 0 or _bot_nick_order.is_empty():
		_bot_nick_order = BOT_NICKS.duplicate()
		_bot_nick_order.shuffle()
		var mine := my_name()
		_bot_nick_order.erase(mine)
	return str(_bot_nick_order[i % _bot_nick_order.size()])


# ---------- Быстрый онлайн ----------
## «Играть онлайн»: ищем открытую игру Rcft в Steam; нет — создаём свою и сразу играем
## «Раунды» с ботами (4 танка). Новые люди ждут конца раунда и заменяют ботов.
const QUICK_TANKS := 4
var quick := false
var quick_waiting := false          # клиент: ждём своего раунда
var quick_queue: Array = []         # хост: подключившиеся во время матча
var quick_profiles: Dictionary = {}


func _quick_play() -> void:
	Net.leave()
	quick = true
	quick_waiting = false
	quick_queue.clear()
	quick_profiles.clear()
	if not Net.steam_available():
		quick = false
		status_label.text = tr("Онлайн работает через Steam (%s) — пока играем с ботами.") % Net.steam_problem()
		_start_quick_offline()
		return
	status_label.text = tr("Ищем открытую игру…")
	if not Net.quick_result.is_connected(_on_quick_result):
		Net.quick_result.connect(_on_quick_result)
	Net.quick_search()


func _on_quick_result(lobby: int) -> void:
	if not quick or phase != Phase.MENU:
		return
	if lobby != 0:
		status_label.text = tr("Нашли игру — подключаемся…")
		quick_waiting = true
		Net.join_steam_lobby(lobby)
	else:
		status_label.text = tr("Открытых игр нет — создаём свою, пока играем с ботами.")
		Net.host_steam_quick()


## Без Steam: тот же матч с ботами, только офлайн.
func _start_quick_offline() -> void:
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	var r := _quick_roster([1])
	_start_duel(r[0], r[1])


func _quick_roster(humans: Array) -> Array:
	var ids: Array = humans.duplicate()
	var bi := 0
	while ids.size() < QUICK_TANKS:
		var b: int = BOT_ID + bi
		names[b] = bot_name(bi)
		ids.append(b)
		bi += 1
	var t := {}
	for i in ids.size():
		t[ids[i]] = i
	return [ids, t]


func _quick_start_host() -> void:
	names = {1: my_name()}
	profiles = {1: Profile.public_info()}
	var r := _quick_roster([1])
	if autotest:
		print("[quick] хост: матч с ботами ", r[0])
	_start_duel(r[0], r[1])


func _quick_enqueue(id: int) -> void:
	var humans := 0
	for p in players:
		if not ai_driven(p):
			humans += 1
	if humans + quick_queue.size() >= QUICK_TANKS:
		_kick(id, tr("В этой игре нет мест."))
		return
	quick_queue.append(id)
	rpc_quick_wait.rpc_id(id, names)
	if autotest:
		print("[quick] в очереди: ", id)


@rpc("authority", "reliable")
func rpc_quick_wait(p_names: Dictionary) -> void:
	quick = true
	quick_waiting = true
	_show_lobby(false)
	var who: Array = p_names.values()
	lobby_status.text = tr("Идёт раунд — вы войдёте со следующего, вместо бота.\nСейчас играют: %s") % ", ".join(who)
	if autotest:
		print("[quick] жду раунда")


## Хост, между раундами: игроки из очереди занимают места ботов (с их карточками).
func _quick_swap_in() -> void:
	var saved_cards: Dictionary = cards_taken.duplicate(true)
	var saved_stats: Dictionary = stats.duplicate(true)
	var saved_wins: Dictionary = wins.duplicate(true)
	var saved_round := round_num
	var saved_recap: Dictionary = recap.pack()
	var p: Array = players.duplicate()
	var t: Dictionary = teams.duplicate()
	var joined: Array = []
	for id in quick_queue.duplicate():
		if not multiplayer.get_peers().has(id) or not quick_profiles.has(id):
			continue
		var slot := -1
		for i in p.size():
			if ai_driven(int(p[i])) and not joined.has(p[i]):
				slot = i
				break
		if slot < 0:
			break
		var old: int = p[slot]
		p[slot] = id
		t[id] = t[old]
		t.erase(old)
		saved_cards[id] = saved_cards.get(old, [])
		saved_cards.erase(old)
		saved_stats[id] = saved_stats.get(old, Cards.base_stats())
		saved_stats.erase(old)
		saved_wins[t[id]] = 0
		names.erase(old)
		takeover.erase(old)
		names[id] = quick_profiles[id]["name"]
		profiles[id] = quick_profiles[id]
		quick_queue.erase(id)
		quick_profiles.erase(id)
		joined.append(id)
	if joined.is_empty():
		return
	rpc_lobby.rpc(names, profiles)
	rpc_duel_init.rpc(p, names, t, false)
	cards_taken = saved_cards
	stats = saved_stats
	wins = saved_wins
	round_num = saved_round
	recap.restore(saved_recap)
	rpc_sync_cards.rpc(cards_taken)
	for id in joined:
		rpc_flash.rpc(tr("%s присоединился") % names[id])
	if autotest:
		print("[quick] вошли: ", joined, " игроки: ", players)


@rpc("authority", "call_local", "reliable")
func rpc_sync_cards(c: Dictionary) -> void:
	cards_taken = c
	quick_waiting = false
	_update_duel_hud()


@rpc("authority", "call_local", "reliable")
func rpc_flash(t: String) -> void:
	flash_text(t, 2.0)


## После конца матча хост сам начинает новый (с теми, кто остался, и очередью).
func _quick_next_match() -> void:
	if not quick or not multiplayer.is_server() or phase != Phase.MATCH_OVER:
		return
	var humans: Array = [1]
	for id in players:
		if id != 1 and not ai_driven(id) and multiplayer.get_peers().has(id):
			humans.append(id)
	for id in quick_queue:
		if quick_profiles.has(id) and multiplayer.get_peers().has(id) and humans.size() < QUICK_TANKS:
			humans.append(id)
			names[id] = quick_profiles[id]["name"]
			profiles[id] = quick_profiles[id]
	quick_queue.clear()
	quick_profiles.clear()
	for id in names.keys():
		if not humans.has(id):
			names.erase(id)
	var r := _quick_roster(humans)
	if autotest:
		print("[quick] новый матч: ", r[0], " ", r[0].map(func(i): return names.get(i, "?")))
	rpc_lobby.rpc(names, profiles)
	_start_duel(r[0], r[1])


func _test_quick_host() -> void:
	Net.leave()
	quick = true
	Net.host_enet()


## Клиент быстрого онлайна, который ещё ждёт места: игровые сообщения хоста пропускаем.
func _quick_spectator() -> bool:
	return quick_waiting and not players.has(multiplayer.get_unique_id())
