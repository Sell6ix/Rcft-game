extends Node
## Карточки улучшений и базовые характеристики танка.

const BASE_STATS := {
	"max_hp": 100.0,
	"speed": 170.0,        # пикс/с
	"turn_speed": 3.0,     # рад/с
	"damage": 37.0,        # 3 попадания на 100–111 здоровья: прибавка в +10 сама по себе не даёт лишний удар
	"bullet_speed": 560.0,
	"bounces": 2,
	"cooldown": 0.3,       # между выстрелами
	"ammo": 3,
	"reload": 1.4,
	"shots": 1,
	"spread": 0.12,        # рад между снарядами
	"bullet_size": 5.0,
	"lifesteal": 0.0,
	"explode": 0.0,        # радиус взрыва
	"shield": 0,
	"bounce_dmg": 0.0,     # +доля урона за каждый рикошет
	"homing": 0.0,         # рад/с доворота
	"wagon_hp": 1.0,       # множитель прочности вагончиков (арена)
	"wagon_dmg": 1.0,      # множитель урона вагончиков
	# классы арены
	"class": "",
	"wagon_rate": 1.0,     # множитель частоты стрельбы вагонов
	"wagon_cap": 0,        # доп. лимит вагонов
	"wagon_extra": 0,      # вагоны сверх числа карточек
	"ram_dmg": 0.0,        # урон тараном
	"zoom": 1.0,           # дальность обзора
	# синергии
	"no_self": 0,          # свои снаряды не ранят
	"split": 0,            # снаряд делится при первом рикошете
	"pierce": 0,           # снаряд пробивает танки насквозь
	"shield_regen": 0.0,   # щит восстанавливается раз в N секунд
	"spikes": 0,           # ответный залп при попадании
	# эффекты попадания и прочее
	"slow": 0.0,           # замедление цели (доля) на 1.5 с
	"burn": 0.0,           # поджог: урон в секунду, 3 с
	"knock": 0.0,          # отбрасывание цели (пикс)
	"regen": 0.0,          # лечение в секунду, если 3 с без урона
	"back_shots": 0,       # снаряды назад
	"wagon_regen": 0,      # сбитые вагончики возвращаются
	"bullet_life": 6.0,    # сколько живёт снаряд (дальность)
	"aoe_status": 0,       # взрывы тоже накладывают эффекты
	"boost_cheap": 0,      # своё ускорение без энергии (запас 2 с)
	"ability": "block",    # активная способность (ПКМ / E)
	"ab_cd_mult": 1.0,     # множитель перезарядки способности
	"phase_boost": 0,      # во время ускорения снаряды проходят сквозь
	"bounce_speed": 0.0,   # +доля скорости снаряда за рикошет
	"crit": 0.0,           # шанс двойного урона
	"crit_mult": 2.0,
	"execute": 0.0,        # +доля урона по целям ниже 35% здоровья
	"kill_heal": 0.0,      # лечение за уничтожение
	"rage": 0,             # чем меньше здоровья, тем быстрее стрельба
	"death_blast": 0.0,    # радиус взрыва при гибели
	"death_dmg": 0.0,
	# карточки 18.12
	"chain": 0.0,          # попадание перескакивает на ближайшего врага (доля урона)
	"chain_jumps": 1,
	"stun": 0.0,           # шанс почти остановить цель на 0.6 с
	"pull": 0.0,           # попадание притягивает цель к стрелку
	"accel": 0.0,          # снаряд разгоняется в полёте (доля скорости в секунду)
	"range_dmg": 0.0,      # +доля урона за каждые 300 пикс полёта (до ×3)
	"kill_reset": 0,       # уничтожение врага сразу перезаряжает способность и даёт щит
	"knock_res": 0.0,      # сопротивление отбрасыванию и притягиванию
	"adrenaline": 0.0,     # после попадания по вам +скорость на 1.5 с
	"glance": 0.0,         # шанс, что вражеский снаряд соскользнёт с брони
	# яд
	"direct": 1.0,         # доля урона снаряда, которая наносится сразу
	"poison": 0.0,         # доля урона снаряда, которая наносится ядом за 4 с
	"poison_heal": 0.0,    # доля урона ядом, которая лечит стрелка
	"cloud": 0.0,          # снаряд оставляет ядовитое облако: урон в секунду
	"plague": 0,           # отравленный при гибели заражает врагов рядом
	# карточки 22.12
	"phase_walls": 0,      # сквозь сколько внутренних стен и ящиков проходит снаряд
	"sticky": 0.0,         # снаряд прилипает и взрывается через секунду (доля урона)
	"last_shot": 1.0,      # множитель урона последнего снаряда в магазине
	"charge": 0.0,         # удержание выстрела: прибавка к урону при полном заряде
	"phoenix": 0,          # раз за жизнь возрождение на месте
	"fire_trail": 0,       # на разгоне за танком горит полоса
	"toxblast": 0,         # огонь подрывает отравленную вами цель
	"shatter": 0,          # по замедленным: больше урона и осколки
	# «Гонки»
	"nitro_k": 1.0,        # длительность нитро
	"item_slots": 0,       # доп. место под предмет
	"item_luck": 0.0,      # предметы как у отстающего
	"stun_res": 0.0,       # оглушение короче
	"all_terrain": 0,      # грязь и лёд не мешают
	"pick_r": 1.0,         # радиус подбора капсул
	# «Канонада»
	"cn_dmg": 1.0,         # урон снарядов
	"cn_rad": 1.0,         # радиус взрывов
	"cn_wind": 1.0,        # как сильно ветер сносит свои снаряды
	"cn_sight": 1.0,       # длина пунктира прицела
	"cn_fuel": 1.0,        # запас хода
	"cn_fall": 1.0,        # урон от падения
	"cn_heal": 0.0,        # ремонт в начале своего хода
	"cn_ammo": 0,          # +к запасу каждого особого снаряда
	"cn_twice": 0,         # «Болванка» летит вдогонку ещё раз
	"cn_last": 0.0,        # взрыв при гибели
	"cnk_rain": 0, "cnk_napalm": 0, "cnk_seeker": 0, "cnk_pit": 0, "cnk_fan": 0,   # запас снарядов от карточек
}

## Находки «Похода»: выглядят как карточки, но в обычный выбор не попадают. Здоровье между боями, запчасти
## и запасные танки меняет trek.gd, прочность — apply().
const TREK_ITEMS := [
	{"id": "tk_repair", "name": "Ремонт", "desc": "+60% здоровья", "color": Color("7ee081")},
	{"id": "tk_armor", "name": "Укрепление", "desc": "+15 здоровья\nдо конца похода", "color": Color("b0b8c8")},
	{"id": "tk_parts", "name": "Запчасти", "desc": "+25 запчастей\nдля магазина", "color": Color("ffb347")},
	{"id": "tk_spare", "name": "Запасной танк", "desc": "один на всех:\nпогибший вернётся в бой", "color": Color("5ad1ff")},
	{"id": "tk_pact", "name": "Кровавый договор", "desc": "две карточки сразу\n−20 здоровья\nдо конца похода", "color": Color("ff4d6d")},
	{"id": "tk_loan", "name": "Заём", "desc": "+60 запчастей\n−15 здоровья\nдо конца похода", "color": Color("ffd84a")},
	{"id": "tk_skip", "name": "Пройти мимо", "desc": "ничего не отдавать\n+15% здоровья\nза передышку", "color": Color("9aa4b8")},
	# реликвии: действуют до конца похода, каждая — по одной на танк
	{"id": "tk_r_tools", "name": "Набор механика", "desc": "реликвия:\nпосле боя ещё +20%\nздоровья", "color": Color("7ee081"), "icon": "medkit"},
	{"id": "tk_r_magnet", "name": "Сборщик лома", "desc": "реликвия:\nза бои на 40% больше\nзапчастей", "color": Color("ffb347"), "icon": "rc_magnet"},
	{"id": "tk_r_coupon", "name": "Скидочная карта", "desc": "реликвия:\nв магазине всё\nдешевле на четверть", "color": Color("5ad1ff"), "icon": "trek_shop"},
	{"id": "tk_r_dome", "name": "Походный купол", "desc": "реликвия:\n+1 щит в каждом бою", "color": Color("5ad1ff"), "icon": "shield"},
	{"id": "tk_r_medic", "name": "Санитарная сумка", "desc": "реликвия:\nподнимаете союзника\nвдвое быстрее и крепче", "color": Color("7ee081"), "icon": "nano"},
	{"id": "tk_r_banner", "name": "Боевое знамя", "desc": "реликвия:\n+1.5% урона за каждый\nвыигранный бой похода", "color": Color("e0525a"), "icon": "ach_trek"},
	{"id": "tk_r_medal", "name": "Медаль за стойкость", "desc": "реликвия:\n+2 здоровья за каждый\nвыигранный бой похода", "color": Color("ffd84a"), "icon": "ach_trek_clean"},
	# варианты в событиях
	{"id": "tk_e_search", "name": "Обыскать всё", "desc": "поровну шансов:\n+55 запчастей\nили мина, −30% здоровья", "color": Color("ffb347"), "icon": "ab_mine"},
	{"id": "tk_e_top", "name": "Взять что сверху", "desc": "+20 запчастей\nбез риска", "color": Color("9aa4b8"), "icon": "tk_parts"},
	{"id": "tk_e_reforge", "name": "Перековать", "desc": "отдать последнюю\nкарточку и выбрать\nдве новые", "color": Color("c58bff"), "icon": "mode_random"},
	{"id": "tk_e_sharpen", "name": "Расточить ствол", "desc": "+12% урона\n−15 здоровья\nдо конца похода", "color": Color("e0525a"), "icon": "heavy"},
	{"id": "tk_e_plate", "name": "Наварить плиты", "desc": "+25 здоровья\nно танк на 7%\nмедленнее", "color": Color("b0b8c8"), "icon": "plate"},
	{"id": "tk_e_help", "name": "Прийти на помощь", "desc": "+1 запасной танк\nно в следующем бою\nждёт командир", "color": Color("7ee081"), "icon": "tk_spare"},
	{"id": "tk_e_cargo", "name": "Забрать груз", "desc": "+45 запчастей\nно в следующем бою\nврагов больше", "color": Color("ffb347"), "icon": "tk_loan"},
	{"id": "tk_e_bet", "name": "Поставить запчасти", "desc": "ставка 30 запчастей:\nпоровну шансов получить\n80 или ничего", "color": Color("ffd84a"), "icon": "tk_parts"},
	{"id": "tk_e_dare", "name": "Поставить танк", "desc": "−20% здоровья:\nпоровну шансов получить\nкарточку или ничего", "color": Color("ff4d6d"), "icon": "lucky"},
	{"id": "tk_e_curse", "name": "Принять дар", "desc": "редкая карточка сейчас\nно до конца акта враги\nна 15% сильнее", "color": Color("c58bff"), "icon": "tk_pact"},
	{"id": "tk_e_touch", "name": "Коснуться", "desc": "перезарядка на 15%\nбыстрее, −10 здоровья\nдо конца похода", "color": Color("5ad1ff"), "icon": "loader"},
	{"id": "tk_e_heal", "name": "Полный ремонт", "desc": "за 20 запчастей\nтанк как новый", "color": Color("7ee081"), "icon": "tk_repair"},
	{"id": "tk_e_graft", "name": "Операция", "desc": "+30 здоровья до конца\nпохода, но сейчас\n−35% здоровья", "color": Color("ff4d6d"), "icon": "tk_armor"},
	{"id": "tk_e_vial", "name": "Выпить пробирку", "desc": "две случайные карточки\n−10 здоровья\nдо конца похода", "color": Color("8ee05a"), "icon": "poison"},
	{"id": "tk_e_notes", "name": "Разобрать записи", "desc": "карточка на выбор\nно провозитесь:\n−20% здоровья", "color": Color("5ad1ff"), "icon": "tactician"},
	{"id": "tk_e_buy", "name": "Купить реликвию", "desc": "25 запчастей:\nреликвия на выбор", "color": Color("ffb347"), "icon": "tk_parts"},
	{"id": "tk_e_swap", "name": "Обменять карточку", "desc": "отдать последнюю\nкарточку и выбрать\nреликвию", "color": Color("c58bff"), "icon": "trek_deal"},
]

## Редкие карточки-синергии: появляются, только если у игрока уже есть обе нужные карточки.
const SYNERGIES := [
	{"id": "syn_boomerang", "needs": ["rubber", "homing"], "name": "★ Бумеранг", "desc": "+1 рикошет, сильнее\nсамонаведение, свои снаряды\nвас больше не ранят", "color": Color("ffd84a")},
	{"id": "syn_cluster", "needs": ["twin", "boom"], "name": "★ Кассета", "desc": "при первом рикошете\nснаряд делится на три", "color": Color("ffd84a")},
	{"id": "syn_rail", "needs": ["rail", "heavy"], "name": "★ Рельсотрон", "desc": "снаряды пробивают\nтанки насквозь\n+25% урона", "color": Color("ffd84a")},
	{"id": "syn_bloodshield", "needs": ["vampire", "shield"], "name": "★ Кровавый щит", "desc": "+1 щит, щит сам\nвосстанавливается\nкаждые 28 сек", "color": Color("ffd84a")},
	{"id": "syn_squall", "needs": ["rapid", "mag"], "name": "★ Шквал", "desc": "+4 снаряда в магазине\nперезарядка ×0.4", "color": Color("ffd84a")},
	{"id": "syn_blizzard", "needs": ["frost", "boom"], "name": "★ Вьюга", "desc": "взрывы замораживают\nвсех вокруг\nзамедление сильнее\nвзрыв больше\n+15% урона", "color": Color("ffd84a")},
	{"id": "syn_inferno", "needs": ["fire", "rapid"], "name": "★ Пекло", "desc": "поджог ×2\nвзрывы и осколки\nтоже поджигают", "color": Color("ffd84a")},
	{"id": "syn_executioner", "needs": ["lucky", "execute"], "name": "★ Палач", "desc": "шанс крита 30%\nкрит ×2.5", "color": Color("ffd84a")},
	{"id": "syn_bastion", "needs": ["barrier", "armor"], "name": "★ Бастион", "desc": "+20 здоровья\nщиты восстанавливаются\nкаждые 10 сек", "color": Color("ffd84a")},
	{"id": "syn_pinball", "needs": ["bouncer", "spring"], "name": "★ Пинбол", "desc": "+1 рикошет, +25% урона\nза каждый отскок\nсвои снаряды не ранят", "color": Color("ffd84a")},
	{"id": "syn_supernova", "needs": ["nova", "boom"], "name": "★ Сверхновая", "desc": "взрыв при гибели\nвдвое больше и сильнее", "color": Color("ffd84a")},
	{"id": "syn_storm", "needs": ["chain", "stun"], "name": "★ Гроза", "desc": "молния прыгает\nдважды, 60% урона\nи тоже контузит", "color": Color("9ae0ff")},
	{"id": "syn_plague", "needs": ["poison", "toxic"], "name": "★ Эпидемия", "desc": "яд сильнее на 30%\nотравленный танк при\nгибели заражает врагов\nрядом", "color": Color("8fd14a")},
	{"id": "syn_toxblast", "needs": ["poison", "fire"], "name": "★ Токсичный взрыв", "desc": "огонь взрывает яд:\nвесь оставшийся урон\nсразу, и половина —\nврагам рядом", "color": Color("c8d83a")},
	{"id": "syn_shatter", "needs": ["frost", "heavy"], "name": "★ Осколки льда", "desc": "по замедленным целям\n+30% урона, и от них\nразлетаются 5 льдинок", "color": Color("9be7ff")},
	{"id": "syn_hedgehog", "needs": ["armor", "angry"], "name": "★ Ёж", "desc": "+30 здоровья; при попадании\nпо вам — 8 снарядов\nво все стороны", "color": Color("ffd84a")},
]

## Классы выбираются один раз на арене при достижении CLASS_LEVEL.
const CLASS_LEVEL := 5
const CLASSES := [
	{"id": "cls_ram", "name": "Таран", "desc": "+35 здоровья, +20% скорости\nудар с разгона — 40 урона\nчужие хвосты не ранят", "color": Color("ff6b3d")},
	{"id": "cls_sniper", "name": "Дальнобой", "desc": "урон +40%, снаряд ×1.6\nпробивает одну цель\nстреляет реже\nвидит дальше", "color": Color("d0f4ff")},
	{"id": "cls_mortar", "name": "Мортира", "desc": "снаряды взрываются\n(большой радиус)\nмедленные, без рикошетов", "color": Color("ffb347")},
	{"id": "cls_buckshot", "name": "Картечь", "desc": "залп из 5 снарядов вблизи,\nотбрасывает врагов\n+35 здоровья\nперезарядка быстрее", "color": Color("ffcf6b")},
	{"id": "cls_phantom", "name": "Призрак", "desc": "+15% скорости\nускорение без энергии\n(2 с, копится заново)\nв ускорении неуязвим", "color": Color("b9a6ff")},
	{"id": "cls_hive", "name": "Улей", "desc": "+2 вагона сразу, лимит +4\nвагоны стреляют ×2 чаще\nи прочнее в 1.5 раза\n−10% урона пушки", "color": Color("a3ff6b")},
]

const CARDS := [
	{"id": "twin", "name": "Сдвоенный ствол", "desc": "+1 снаряд за выстрел\n−25% урона", "color": Color("ffb347")},
	{"id": "rubber", "name": "Резиновые снаряды", "desc": "+2 рикошета", "color": Color("7ee081")},
	{"id": "turbo", "name": "Турбонаддув", "desc": "+30% скорости\n+20% поворота", "color": Color("6ec6ff")},
	{"id": "armor", "name": "Толстая броня", "desc": "+40 здоровья\n−12% скорости", "color": Color("b0b0b0")},
	{"id": "rapid", "name": "Скорострельность", "desc": "−40% задержки выстрела\n+1 снаряд в магазине\n−10% урона", "color": Color("ffe066")},
	{"id": "heavy", "name": "Тяжёлый калибр", "desc": "+60% урона\nкрупные снаряды\n−20% скорости снаряда\n−20% темпа перезарядки", "color": Color("ff6b6b")},
	{"id": "mag", "name": "Большой магазин", "desc": "+3 снаряда в магазине", "color": Color("c9a0ff")},
	{"id": "loader", "name": "Автомат заряжания", "desc": "+80% темпа перезарядки", "color": Color("9ad0c2")},
	{"id": "vampire", "name": "Вампир", "desc": "Лечит 25% нанесённого урона\n+10 здоровья", "color": Color("e05a8a")},
	{"id": "boom", "name": "Фугас", "desc": "Снаряды взрываются\nурон по площади\n(свой взрыв не ранит)", "color": Color("ff8c42")},
	{"id": "shield", "name": "Энергощит", "desc": "Блокирует первое\nпопадание; щит\nвосстанавливается\nкаждый раунд/волну", "color": Color("5ad1ff")},
	{"id": "angry", "name": "Злой рикошет", "desc": "+1 рикошет\n+30% урона за каждый отскок", "color": Color("ff4d6d")},
	{"id": "rail", "name": "Рельса", "desc": "+45% скорости снаряда\nточнее разброс", "color": Color("d0f4ff")},
	{"id": "frost", "name": "Ледяные снаряды", "desc": "попадание замедляет\nцель на 40% (1.5 с)\n+5% урона", "color": Color("9be7ff")},
	{"id": "fire", "name": "Зажигалка", "desc": "попадание поджигает:\n9 урона в секунду, 3 с", "color": Color("ff7a2a")},
	{"id": "knock", "name": "Ударный снаряд", "desc": "попадание отбрасывает цель\n+10% урона", "color": Color("e8c07a")},
	{"id": "stern", "name": "Кормовое орудие", "desc": "+1 снаряд назад\n(вас не ранит)\n+1 рикошет", "color": Color("8fb3ff")},
	{"id": "drone", "name": "Ремдрон", "desc": "лечит 6 здоровья в секунду,\nесли 3 с не получали урон", "color": Color("7ee0b0")},
	{"id": "glass", "name": "Стеклянная пушка", "desc": "+55% урона\n−25 здоровья\n−30% темпа перезарядки", "color": Color("e0f0ff")},
	{"id": "optics", "name": "Оптика", "desc": "+35% скорости снаряда\n+20% урона\n−1 снаряд в магазине", "color": Color("c0e8ff")},
	{"id": "tracks", "name": "Спортивные гусеницы", "desc": "+50% поворота\n+12% скорости", "color": Color("ffd27a")},
	{"id": "spring", "name": "Пружина", "desc": "каждый рикошет\nразгоняет снаряд на 30%\n+1 рикошет", "color": Color("b6ff7a")},
	{"id": "cannonball", "name": "Ядро", "desc": "снаряды вдвое крупнее\n+25% урона\n−10% скорости снаряда", "color": Color("8a8a9a")},
	{"id": "overclock", "name": "Разгон", "desc": "вдвое быстрее стреляет\n+1 снаряд в магазине\n−20% темпа перезарядки", "color": Color("ff9a3d")},
	{"id": "medkit", "name": "Аптечка", "desc": "+10 здоровья\nуничтожение врага\nлечит 45 здоровья", "color": Color("ff8a8a")},
	{"id": "lucky", "name": "Счастливый снаряд", "desc": "15% шанс\nнанести двойной урон", "color": Color("ffe38a")},
	{"id": "execute", "name": "Добивание", "desc": "+80% урона по целям\nс здоровьем ниже 35%", "color": Color("c0392b")},
	{"id": "barrier", "name": "Живой щит", "desc": "+1 щит; сбитый щит\nвозвращается через 20 с\n−12% скорости", "color": Color("7ad7ff")},
	{"id": "quickload", "name": "Быстрая обойма", "desc": "+25% темпа перезарядки\n+1 снаряд в магазине", "color": Color("a0e0c0")},
	{"id": "longbarrel", "name": "Длинный ствол", "desc": "+25% скорости снаряда\n+12% урона\nразброс вдвое меньше", "color": Color("d8d0ff")},
	{"id": "rage", "name": "Ярость", "desc": "чем меньше здоровья,\nтем быстрее стрельба\n(до ×2.5), +10 здоровья", "color": Color("ff3b3b")},
	{"id": "bouncer", "name": "Попрыгунчик", "desc": "+3 рикошета\n+5% урона", "color": Color("7affc4")},
	{"id": "nova", "name": "Последний довод", "desc": "при гибели танк\nвзрывается:\n45 урона вокруг", "color": Color("ffb000")},
	{"id": "ab_dash", "name": "Рывок", "desc": "СПОСОБНОСТЬ (ПКМ / E)\nрезкий бросок вперёд\nперезарядка 4 с", "color": Color("6effe0")},
	{"id": "ab_mine", "name": "Мина", "desc": "СПОСОБНОСТЬ (ПКМ / E)\n3 мины позади, по 65 урона,\nвраг видит их только вблизи\nперезарядка 5 с", "color": Color("ff9f5a")},
	{"id": "ab_repair", "name": "Ремкомплект", "desc": "СПОСОБНОСТЬ (ПКМ / E)\n+40 здоровья сразу\nперезарядка 14 с", "color": Color("8aff8a")},
	{"id": "ab_pulse", "name": "Импульс", "desc": "СПОСОБНОСТЬ (ПКМ / E)\nотталкивает и замедляет\nврагов рядом на 2 с\nперезарядка 10 с", "color": Color("b48aff")},
	{"id": "ab_volley", "name": "Круговой залп", "desc": "СПОСОБНОСТЬ (ПКМ / E)\n12 снарядов во все\nстороны, перезарядка 6 с", "color": Color("ffd36b")},
	{"id": "ab_overdrive", "name": "Форсаж", "desc": "СПОСОБНОСТЬ (ПКМ / E)\n4 с: стрельба ×2,\nскорость +20%\nперезарядка 15 с", "color": Color("ff7040")},
	{"id": "ab_shield", "name": "Силовой щит", "desc": "СПОСОБНОСТЬ (ПКМ / E)\n2 с полной\nнеуязвимости\nперезарядка 8 с", "color": Color("4ad6ff")},
	{"id": "ab_rocket", "name": "Ракета", "desc": "СПОСОБНОСТЬ (ПКМ / E)\nсамонаводящаяся ракета:\n×1.6 урона и взрыв\nперезарядка 9 с", "color": Color("ff5a5a")},
	{"id": "ab_aura", "name": "Полевой ремонт", "desc": "СПОСОБНОСТЬ (ПКМ / E)\nлечит себя и союзников\nрядом на 30\nперезарядка 12 с", "color": Color("9dff9d")},
	{"id": "plate", "name": "Броневая плита", "desc": "+45 здоровья\n−20% скорости\n−10% поворота", "color": Color("8c8c8c")},
	{"id": "scatter", "name": "Дробовик", "desc": "+2 снаряда, шире разброс\n−20% урона\nближняя дальность", "color": Color("ffb870")},
	{"id": "magnum", "name": "Магнум", "desc": "+100% урона\n−2 снаряда в магазине\n+40% задержки выстрела", "color": Color("d94f4f")},
	{"id": "minigun", "name": "Пулемёт", "desc": "−55% задержки выстрела\n+4 снаряда в магазине\n−28% урона", "color": Color("ffe48a")},
	{"id": "light", "name": "Облегчённый корпус", "desc": "+25% скорости\n+15% поворота\n−20 здоровья", "color": Color("a8f0ff")},
	{"id": "nano", "name": "Нанобронь", "desc": "+10 здоровья\nлечит 4 в секунду,\nесли 3 с без урона", "color": Color("6fe8a8")},
	{"id": "deadeye", "name": "Меткость", "desc": "разброс втрое меньше\n+15% урона\n+15% скорости снаряда", "color": Color("f0f0ff")},
	{"id": "frag", "name": "Осколочные", "desc": "снаряд делится\nпри рикошете", "color": Color("ffa94d")},
	{"id": "tactician", "name": "Тактик", "desc": "способность (ПКМ)\nперезаряжается\nна 40% быстрее", "color": Color("b0c4ff")},
	{"id": "wg_armor", "arena": true, "name": "Бронированный состав", "desc": "ВАГОНЧИКИ\nвдвое прочнее\n+1 вагончик", "color": Color("b0b8c8")},
	{"id": "wg_guns", "arena": true, "name": "Пушки на вагонах", "desc": "ВАГОНЧИКИ\nурон ×1.8\nстреляют на 40% чаще", "color": Color("ff9f6b")},
	{"id": "wg_long", "arena": true, "name": "Длинный состав", "desc": "ВАГОНЧИКИ\n+2 вагончика сразу\nлимит +3", "color": Color("9fe0a0")},
	{"id": "wg_repair", "arena": true, "name": "Ремонт в пути", "desc": "ВАГОНЧИКИ\nсбитый вагончик\nвозвращается через 12 с", "color": Color("8affd0")},
	{"id": "chain", "name": "Цепная молния", "desc": "попадание перескакивает\nна ближайшего врага\n(до 180 пикс, 45% урона)", "color": Color("8ad8ff")},
	{"id": "stun", "name": "Контузия", "desc": "20% шанс почти\nостановить цель на 0.6 с\n+5% урона", "color": Color("ffe08a")},
	{"id": "gravity", "name": "Грависнаряд", "desc": "попадание притягивает\nцель к вам\n+10% урона", "color": Color("b48aff")},
	{"id": "jet", "name": "Ускоритель", "desc": "снаряд вылетает медленно,\nно разгоняется\nдо ×1.8 скорости", "color": Color("ff8a5a")},
	{"id": "scope", "name": "Прицел", "desc": "чем дальше летит\nснаряд, тем больнее:\nдо +60% урона", "color": Color("d8f0ff")},
	{"id": "scavenger", "name": "Мародёр", "desc": "уничтожение врага\nсразу перезаряжает\nспособность и даёт щит", "color": Color("c8a060")},
	{"id": "anchor", "name": "Якорь", "desc": "+15 здоровья\nвас почти не сдвинуть:\nотброс −70%\n−5% скорости", "color": Color("7a8a9a")},
	{"id": "adrenaline", "name": "Адреналин", "desc": "после попадания по вам\n+35% скорости на 1.5 с\n+10 здоровья", "color": Color("ff5a8a")},
	{"id": "glance", "name": "Покатая броня", "desc": "20% шанс, что\nвражеский снаряд\nсоскользнёт без урона", "color": Color("a0b8c8")},
	{"id": "poison", "name": "Ядовитые снаряды", "desc": "урон ×2, но почти\nвесь — ядом за 4 с\nпопадания складываются", "color": Color("7fc93f")},
	{"id": "toxic", "name": "Токсичное облако", "desc": "снаряд оставляет там,\nкуда попал, облако яда:\n12 урона в секунду, 3 с", "color": Color("a8c832")},
	{"id": "parasite", "name": "Паразит", "desc": "+35% урона ядом за 4 с\nваш яд лечит вас на\nполовину своего урона", "color": Color("4fae6a")},
	{"id": "phase", "name": "Фазовый снаряд", "desc": "проходит сквозь первую\nстену или ящик\n−50% урона после стены", "color": Color("a98aff")},
	{"id": "sticky", "name": "Липкая бомба", "desc": "снаряд прилипает и\nвзрывается через 1 с\nурон ×1.4 по площади\n−рикошеты", "color": Color("e87a5a")},
	{"id": "lastshot", "name": "Последний патрон", "desc": "последний снаряд\nв магазине бьёт ×2.5\n(магазин от 2)", "color": Color("ffc93a")},
	{"id": "charge", "name": "Заряд", "desc": "держите выстрел:\nполный заряд — урон ×2.5\nбыстрый клик — обычный", "color": Color("6ad0ff")},
	{"id": "ab_mirror", "name": "Отражатель", "desc": "СПОСОБНОСТЬ (ПКМ / E)\n1 с отбивает снаряды\nобратно во врага\nперезарядка 11 с", "color": Color("c0f0ff")},
	{"id": "ab_wall", "name": "Стена", "desc": "СПОСОБНОСТЬ (ПКМ / E)\nукрытие впереди на 6 с,\nснаряды отскакивают\nперезарядка 8 с", "color": Color("b8a888")},
	{"id": "ab_blink", "name": "Телепорт", "desc": "СПОСОБНОСТЬ (ПКМ / E)\nпрыжок по прицелу,\nдаже сквозь стену\nперезарядка 4 с", "color": Color("d08aff")},
	{"id": "phoenix", "rare": true, "name": "Феникс", "desc": "раз за жизнь оживаете\nс половиной здоровья\n−50 здоровья", "color": Color("ff9a3a")},
	{"id": "firetrail", "name": "Огненный след", "desc": "1 с хода без остановки —\nразгон: +20% скорости,\nза танком горит полоса", "color": Color("ff6a3a")},
	{"id": "rc_tank", "race": true, "name": "Большой баллон", "desc": "ГОНКИ\nнитро длится\nвдвое дольше", "color": Color("ff9a3d")},
	{"id": "rc_pockets", "race": true, "name": "Второй отсек", "desc": "ГОНКИ\nможно везти\nдва предмета", "color": Color("c9a0ff")},
	{"id": "rc_luck", "race": true, "name": "Счастливая капсула", "desc": "ГОНКИ\nпредметы сильнее,\nкак у отстающих", "color": Color("ffe066")},
	{"id": "rc_gyro", "race": true, "name": "Гироскоп", "desc": "ГОНКИ\nоглушение\nвтрое короче", "color": Color("8ad8ff")},
	{"id": "rc_tires", "race": true, "name": "Шипы на шинах", "desc": "ГОНКИ\nгрязь и лёд\nне мешают", "color": Color("a0b8c8")},
	{"id": "rc_engine", "race": true, "name": "Тюнинг мотора", "desc": "ГОНКИ\n+5% скорости\n+15% поворота", "color": Color("ff6b6b")},
	{"id": "rc_drift", "race": true, "name": "Подвеска", "desc": "ГОНКИ\n+40% поворота\n+4% скорости", "color": Color("ffd27a")},
	{"id": "rc_magnet", "race": true, "name": "Магнит", "desc": "ГОНКИ\nкапсулы подбираются\nиздалека", "color": Color("7affc4")},
	{"id": "cn_rain", "cannon": true, "name": "Ливень", "desc": "НОВЫЙ СНАРЯД ×2\nотмечает место, и туда\nпадают шесть снарядов", "color": Color("6ec6ff")},
	{"id": "cn_napalm", "cannon": true, "name": "Жидкий огонь", "desc": "НОВЫЙ СНАРЯД ×2\nгорящая лужа\nстекает по склону", "color": Color("ff7a2a")},
	{"id": "cn_seeker", "cannon": true, "name": "Ищейка", "desc": "НОВЫЙ СНАРЯД ×2\nна спуске доворачивает\nк ближайшему врагу", "color": Color("ff5ad1")},
	{"id": "cn_pit", "cannon": true, "name": "Провал", "desc": "НОВЫЙ СНАРЯД ×2\nогромная яма: враг\nранится, падая", "color": Color("8f9bff")},
	{"id": "cn_fan", "cannon": true, "name": "Веер", "desc": "НОВЫЙ СНАРЯД ×2\nсемь осколков\nшироким веером", "color": Color("ff6b6b")},
	{"id": "cn_powder", "cannon": true, "name": "Крепкий порох", "desc": "+18% урона\nвсех снарядов", "color": Color("ffb347")},
	{"id": "cn_crater", "cannon": true, "name": "Большая воронка", "desc": "+25% радиуса\nвсех взрывов", "color": Color("d9a066")},
	{"id": "cn_crate", "cannon": true, "name": "Лишний ящик", "desc": "+1 штука каждого\nособого снаряда\nв раунде", "color": Color("c9a0ff")},
	{"id": "cn_vane", "cannon": true, "name": "Флюгер", "desc": "ветер сносит ваши\nснаряды вдвое слабее\n+5% урона", "color": Color("9be7ff")},
	{"id": "cn_sight", "cannon": true, "name": "Дальномер", "desc": "пунктир прицела\nв 2 раза длиннее", "color": Color("a3ff6b")},
	{"id": "cn_tank", "cannon": true, "name": "Полный бак", "desc": "+80% топлива\n+15 здоровья", "color": Color("7ee081")},
	{"id": "cn_springs", "cannon": true, "name": "Рессоры", "desc": "падение не ранит\n+20 здоровья", "color": Color("ffe066")},
	{"id": "cn_plate", "cannon": true, "name": "Лобовая плита", "desc": "+35 здоровья", "color": Color("b0b0b0")},
	{"id": "cn_dome", "cannon": true, "name": "Купол", "desc": "+1 щит: первое\nпопадание в раунде\nне ранит", "color": Color("5ad1ff")},
	{"id": "cn_repair", "cannon": true, "name": "Ремонт на ходу", "desc": "+8 здоровья в начале\nкаждого своего хода", "color": Color("7affc4")},
	{"id": "cn_twice", "cannon": true, "name": "Дуплет", "desc": "«Болванка» стреляет\nдважды: второй снаряд\nвдогонку, 60% урона", "color": Color("e8c07a")},
	{"id": "cn_last", "cannon": true, "name": "Последнее слово", "desc": "при гибели танк\nвзрывается: 45 урона\nвсем рядом", "color": Color("ff4d6d")},
	{"id": "rr_titan", "rare": true, "name": "Колосс", "desc": "+55 здоровья\n−10% скорости", "color": Color("ff9d5c")},
	{"id": "rr_storm", "rare": true, "name": "Стальной дождь", "desc": "+3 снаряда за выстрел\n−55% урона", "color": Color("8fd0ff")},
	{"id": "rr_gauss", "rare": true, "name": "Гаусс-пушка", "desc": "+15% урона\n+25% скорости снаряда\nпробивает танки насквозь", "color": Color("7af0e0")},
	{"id": "rr_leech", "rare": true, "name": "Кровопийца", "desc": "лечит 45% нанесённого\nурона\n+20 здоровья", "color": Color("ff5a7a")},
	{"id": "rr_ricochet", "rare": true, "name": "Вечный рикошет", "desc": "+5 рикошетов, +25% урона\n+20% урона за каждый\nсвои снаряды не ранят", "color": Color("b6ff5a")},
	{"id": "rr_reactor", "rare": true, "name": "Реактор", "desc": "способность (ПКМ)\nв 2 раза чаще\n+20 здоровья", "color": Color("ffe45a")},
	{"id": "rr_aegis", "rare": true, "name": "Эгида", "desc": "+1 щит\nщиты возвращаются\nчерез 14 с", "color": Color("6fb8ff")},
	{"id": "rr_nuke", "rare": true, "name": "Боеголовка", "desc": "огромный взрыв\n+25% урона\n−20% темпа перезарядки", "color": Color("ff7a4a")},
	{"id": "homing", "name": "Самонаведение", "desc": "Снаряды доворачивают\nк противнику\n−25% урона", "color": Color("a3ff6b")},
]


func base_stats() -> Dictionary:
	var s: Dictionary = BASE_STATS.duplicate()
	s["max_hp"] *= hp_k
	if mutator != "":
		_apply_mutator(s, mutator)
	return s


# ---------- Свои правила хоста (см. rules.gd) ----------
var hp_k := 1.0            # множитель здоровья танков
var off: Dictionary = {}   # id выключенных карточек


## Только включённые карточки из списка (может выйти пусто).
func enabled(ids: Array) -> Array:
	return ids.filter(func(x): return not off.has(x))


## Включённые карточки; если их меньше need, добираем случайными выключенными — экран выбора не бывает пустым.
func _enabled_or_fill(ids: Array, need: int, rng: RandomNumberGenerator) -> Array:
	var out := enabled(ids)
	if out.size() < need:
		var rest: Array = ids.filter(func(x): return off.has(x))
		while out.size() < need and not rest.is_empty():
			out.append(rest.pop_at(rng.randi_range(0, rest.size() - 1)))
	return out


# ---------- Мутатор недели ----------
## Каждую неделю (с понедельника) у всех одно и то же правило; хост может выключить.
const MUTATORS := [
	{"id": "rockets", "name": "Ракетный день", "desc": "у всех способность «Ракета»,\nперезарядка вдвое быстрее"},
	{"id": "glass", "name": "Стеклянные пушки", "desc": "урон ×2, здоровье −40%"},
	{"id": "bouncy", "name": "Попрыгунчики", "desc": "+3 рикошета,\nкаждый рикошет +15% урона"},
	{"id": "turbo", "name": "Турбо", "desc": "танки быстрее на 35%,\nперезарядка быстрее"},
	{"id": "heavy", "name": "Тяжёлые снаряды", "desc": "снаряды медленные и крупные,\nурон +30%"},
	{"id": "fire", "name": "Огненная неделя", "desc": "каждое попадание поджигает"},
	{"id": "vampire", "name": "Вампиры", "desc": "30% урона лечит стрелка,\nздоровье −20%"},
	{"id": "smart", "name": "Умные пули", "desc": "все снаряды слегка\nсамонаводятся"},
]
var mutator := ""   # активный мутатор матча (ставит хост, см. main.rpc_set_mutator)


func week_mutator() -> Dictionary:
	var week := int((Time.get_unix_time_from_system() + 3 * 86400) / 604800.0)  # недели с понедельника
	return MUTATORS[week % MUTATORS.size()]


func mutator_info(id: String) -> Dictionary:
	for m in MUTATORS:
		if m["id"] == id:
			return m
	return {}


func _apply_mutator(s: Dictionary, id: String) -> void:
	match id:
		"rockets":
			s["ability"] = "rocket"
			s["ab_cd_mult"] *= 0.5
		"glass":
			s["damage"] *= 2.0
			s["max_hp"] *= 0.6
		"bouncy":
			s["bounces"] += 3
			s["bounce_dmg"] += 0.15
		"turbo":
			s["speed"] *= 1.35
			s["turn_speed"] *= 1.2
			s["reload"] *= 0.7
			s["cooldown"] *= 0.8
		"heavy":
			s["bullet_speed"] *= 0.6
			s["bullet_size"] *= 1.8
			s["damage"] *= 1.3
		"fire":
			s["burn"] += 6.0
		"vampire":
			s["lifesteal"] += 0.3
			s["max_hp"] *= 0.8
		"smart":
			s["homing"] += 1.4


## Режим «Полигон»: своя ветка классов (15 → 30 → 45 уровень).
const POLY_CLASSES := [
	{"id": "pc_twin", "name": "Спарка", "desc": "КЛАСС, ур. 15\n2 ствола рядом\n−25% урона, стреляет реже", "color": Color("ffb347")},
	{"id": "pc_long", "name": "Дальнобой", "desc": "КЛАСС, ур. 15\nурон +30%, видит дальше\nснаряд быстрее\nстреляет вдвое реже\n−40 здоровья, −10% хода", "color": Color("d0f4ff")},
	{"id": "pc_gatling", "name": "Шквал", "desc": "КЛАСС, ур. 15\nстрельба ×2 чаще\n+4 в магазине\n−30% урона", "color": Color("ffe066")},
	{"id": "pc_ram", "name": "Бронелоб", "desc": "КЛАСС, ур. 15\n+60 здоровья, +15% хода\nудар корпусом +34\n−30% урона пушки", "color": Color("ff6b3d")},
	{"id": "pc_hive", "name": "Улей", "desc": "КЛАСС, ур. 15\n3 вагона-турели\nстреляют сами", "color": Color("a3ff6b")},
	{"id": "pc_triple", "name": "Трезубец", "desc": "КЛАСС, ур. 30\n+1 ствол веером", "color": Color("ffc870")},
	{"id": "pc_flank", "name": "Кормач", "desc": "КЛАСС, ур. 30\n+2 ствола назад\n+30 здоровья", "color": Color("8fb3ff")},
	{"id": "pc_hunter", "name": "Охотник", "desc": "КЛАСС, ур. 30\nснаряд пробивает цели\nи сбивает встречный\n−8% урона", "color": Color("e8f8ff")},
	{"id": "pc_howitzer", "name": "Гаубица", "desc": "КЛАСС, ур. 30\nснаряды взрываются\n+25% урона\nснаряд медленнее", "color": Color("ffb347")},
	{"id": "pc_storm", "name": "Ураган", "desc": "КЛАСС, ур. 30\nещё −25% задержки\n+4 в магазине", "color": Color("fff08a")},
	{"id": "pc_buck", "name": "Дробь", "desc": "КЛАСС, ур. 30\n+4 снаряда веером\nближняя дальность\n−25% урона\n+40 здоровья", "color": Color("ffcf6b")},
	{"id": "pc_dozer", "name": "Бульдозер", "desc": "КЛАСС, ур. 30\n+60 здоровья, броня\nудар корпусом +20", "color": Color("ff8a5a")},
	{"id": "pc_mirage", "name": "Мираж", "desc": "КЛАСС, ур. 30\nShift — рывок,\nв рывке неуязвим\n−45 здоровья", "color": Color("b9a6ff")},
	{"id": "pc_queen", "name": "Матка", "desc": "КЛАСС, ур. 30\n+3 вагона,\nвагоны стреляют ×2", "color": Color("c8ff8a")},
	{"id": "pc_miner", "name": "Минёр", "desc": "КЛАСС, ур. 30\nмины вдвое чаще\n+60% урона, вагоны ×1.5\n+50 здоровья", "color": Color("ff9f5a")},
	{"id": "pc_star", "name": "Звезда", "desc": "КЛАСС, ур. 45\n+2 ствола вперёд, +3 назад\nзалп сильнее на 20%\n−25% здоровья", "color": Color("ffe38a")},
	{"id": "pc_titan", "name": "Титан", "desc": "КЛАСС, ур. 45\n+70 здоровья, +15% урона\nкрупнее, −25% хода", "color": Color("c0c0c0")},
	{"id": "pc_comet", "name": "Комета", "desc": "КЛАСС, ур. 45\n+25% хода\nудар корпусом +15\nспособности ×2 чаще\n−30 здоровья", "color": Color("7fd4ff")},
]
const POLY_TREE := {
	"": ["pc_twin", "pc_long", "pc_gatling", "pc_ram", "pc_hive"],
	"pc_twin": ["pc_triple", "pc_flank"],
	"pc_long": ["pc_hunter", "pc_howitzer"],
	"pc_gatling": ["pc_storm", "pc_buck"],
	"pc_ram": ["pc_dozer", "pc_mirage"],
	"pc_hive": ["pc_queen", "pc_miner"],
}
const POLY_FINAL := ["pc_star", "pc_titan", "pc_comet"]


var _by_id: Dictionary = {}   # id → карточка: поиск перебором делал каждый выбор карточек заметным рывком


func get_card(card_id: String) -> Dictionary:
	if _by_id.is_empty():
		for c in CARDS + CLASSES + SYNERGIES + POLY_CLASSES + TREK_ITEMS:
			if not _by_id.has(c["id"]):
				_by_id[c["id"]] = c
	return _by_id.get(card_id, {})


func available_synergies(owned: Array) -> Array:
	var out: Array = []
	for s in SYNERGIES:
		if owned.has(s["id"]) or off.has(s["id"]):
			continue
		if owned.has(s["needs"][0]) and owned.has(s["needs"][1]):
			out.append(s["id"])
	return out


const RARE_MAX := 1          # одна на игрока: две редкие вместе выигрывали 80–90% боёв
const RARE_CHANCE := 0.07   # на одно место: из 5 карточек редкая есть примерно в трети случаев


func is_rare(id: String) -> bool:
	return id.begins_with("rr_") or id == "phoenix"   # вторая жизнь сильнее любой обычной карточки


## Синергия, до которой игроку не хватает только этой карточки: [синергия, вторая карточка пары] или [].
func synergy_step(card_id: String, owned: Array) -> Array:
	if owned.has(card_id):
		return []
	for s in SYNERGIES:
		var k: int = s["needs"].find(card_id)
		if k >= 0 and owned.has(s["needs"][1 - k]) and not owned.has(s["id"]) and not off.has(s["id"]):
			return [s["id"], s["needs"][1 - k]]
	return []


## owned — карточки игрока: если собрана пара, с шансом 70% одна из опций станет синергией.
## Карточки для вагончиков есть только там, где у танков вагончики (арена, оборона).
var arena_cards := false
var race_cards := false   # «Гонки»: предлагаются только гоночные карточки
var cannon_cards := false # «Канонада»: только её карточки
var football := false     # «Футбол»: снаряды не отскакивают, карточки на рикошет усиливают удар по мячу

## Что пишем на карточках в «Футболе». Проценты сверяет с kick_mult() проверка --cards-test.
const FOOTBALL_DESC := {
	"rubber": "+30% к удару\nснарядом по мячу",
	"angry": "+45% к удару\nснарядом по мячу",
	"stern": "+1 снаряд назад\n(вас не ранит)\n+15% к удару по мячу",
	"spring": "+45% к удару\nснарядом по мячу",
	"bouncer": "+45% к удару\nснарядом по мячу\n+5% урона",
	"frag": "+30% к удару\nснарядом по мячу",
	"rr_ricochet": "+95% к удару\nснарядом по мячу\n+25% урона",
	"syn_boomerang": "+15% к удару по мячу\nсильнее самонаведение",
	"syn_cluster": "+30% к удару\nснарядом по мячу",
	"syn_pinball": "+40% к удару\nснарядом по мячу",
	"ab_wall": "СПОСОБНОСТЬ (ПКМ / E)\nукрытие впереди на 6 с,\nне пускает и мяч\nперезарядка 8 с",
}


## Описание карточки (без перевода) с учётом режима.
func desc(id: String) -> String:
	if football and FOOTBALL_DESC.has(id):
		return FOOTBALL_DESC[id]
	return str(get_card(id)["desc"])


## Во сколько раз сильнее снаряд бьёт по мячу: сюда уходит всё, что карточки дают рикошетам.
func kick_mult(s: Dictionary) -> float:
	var extra := maxi(0, int(s.get("bounces", 0)) - int(base_stats()["bounces"]))
	return 1.0 + 0.15 * extra + float(s.get("bounce_dmg", 0.0)) + float(s.get("bounce_speed", 0.0)) + (0.3 if int(s.get("split", 0)) > 0 else 0.0)


## rare — шанс редкой карточки на каждое место; в одном выборе она не больше одной.
func random_options(count: int, rng: RandomNumberGenerator, owned: Array = [], pool: Array = [], rare: float = 0.0) -> Array:
	var ids: Array = pool.duplicate()
	if ids.is_empty():
		for c in CARDS:
			ids.append(c["id"])
	else:
		for c in CARDS:
			if c.get("arena", false) and not ids.has(c["id"]):
				ids.append(c["id"])  # новые карточки не нужно открывать в профиле
	if not arena_cards:
		ids = ids.filter(func(x): return not get_card(str(x)).get("arena", false))
	if race_cards or cannon_cards:
		ids = []
		for c in CARDS:
			if c.get("race" if race_cards else "cannon", false):
				ids.append(c["id"])
		# обычные карточки скорости («Турбонаддув», «Облегчённый корпус», «Спортивные гусеницы») сюда не входят:
		# по прогонам ботов они решали гонку сами по себе
		ids = _enabled_or_fill(ids, count, rng)
		var fresh0: Array = ids.filter(func(x): return not owned.has(x))
		var out0: Array = []
		var pool0: Array = fresh0 if fresh0.size() >= count else ids
		while out0.size() < count and pool0.size() > 0:
			out0.append(pool0.pop_at(rng.randi_range(0, pool0.size() - 1)))
		return out0
	ids = ids.filter(func(x): return not get_card(str(x)).get("race", false) and not get_card(str(x)).get("cannon", false) and not is_rare(str(x)))
	ids = _enabled_or_fill(ids, count, rng)
	# меньше повторов: уже взятые карточки не предлагаем, пока есть из чего выбирать
	var fresh: Array = ids.filter(func(x): return not owned.has(x))
	if fresh.size() >= count + 2:
		ids = fresh
	elif enabled(ids).size() > count:
		# длинный матч: новых почти не осталось — добавляем повторы, но только те, что ещё что-то дают
		var s := base_stats()
		for c in owned:
			apply(s, str(c))
		var useful: Array = ids.filter(func(x): return not owned.has(x) or _changes(s, str(x)))
		if useful.size() >= count:
			ids = useful
	var out: Array = []
	var syn := available_synergies(owned)
	if syn.size() > 0 and rng.randf() < 0.7:
		out.append(syn[rng.randi_range(0, syn.size() - 1)])
	if owned.filter(is_rare).size() < RARE_MAX and rng.randf() < 1.0 - pow(1.0 - rare, count - out.size()):
		var rares: Array = CARDS.map(func(c): return c["id"]).filter(func(x): return is_rare(x) and not owned.has(x) and not off.has(x))
		if not rares.is_empty():
			out.append(rares[rng.randi_range(0, rares.size() - 1)])
	while out.size() < count and ids.size() > 0:
		var i := rng.randi_range(0, ids.size() - 1)
		out.append(ids[i])
		ids.remove_at(i)
	return out


## Даст ли карточка хоть что-нибудь танку с такими характеристиками.
func _changes(s: Dictionary, card_id: String) -> bool:
	var after := s.duplicate()
	apply(after, card_id)
	return after != s


func class_ids() -> Array:
	var out: Array = []
	for c in CLASSES:
		out.append(c["id"])
	return out


## Активные способности: id → [название, перезарядка, с].
const ABILITIES := {
	"block": ["Щит", 4.0],
	"dash": ["Рывок", 4.0],
	"mine": ["Мина", 5.0],
	"repair": ["Ремкомплект", 14.0],
	"pulse": ["Импульс", 10.0],
	"volley": ["Круговой залп", 6.0],
	"overdrive": ["Форсаж", 15.0],
	"shield": ["Силовой щит", 8.0],
	"rocket": ["Ракета", 9.0],
	"aura": ["Полевой ремонт", 12.0],
	"mirror": ["Отражатель", 11.0],
	"wall": ["Стена", 8.0],
	"blink": ["Телепорт", 4.0],
}


## Чаще этого способность не включить, сколько бы карточек её ни ускоряло. Без предела «Тактик» и «Реактор»
## делали «Силовой щит» вечным, а «Импульс» не давал уехать.
const ABILITY_MIN_CD := {"shield": 6.0, "mirror": 4.0, "block": 2.5, "pulse": 6.0, "repair": 7.0, "aura": 6.0, "wall": 4.0}


func ability_cooldown(s: Dictionary, kind: String) -> float:
	var base := float(ABILITIES.get(kind, ["", 5.0])[1])
	return maxf(base * float(s.get("ab_cd_mult", 1.0)), float(ABILITY_MIN_CD.get(kind, 1.5)))


func apply(s: Dictionary, card_id: String) -> void:
	if card_id.begins_with("ab_"):
		s["ability"] = card_id.substr(3)  # способность одна: новая заменяет старую
		return
	if card_id.begins_with("pc_"):
		s["class"] = card_id
		_apply_poly_class(s, card_id)
		return
	match card_id:
		"tk_armor":
			s["max_hp"] += 15.0
		"tk_pact":
			s["max_hp"] = maxf(35.0, s["max_hp"] - 20.0)
		"tk_loan":
			s["max_hp"] = maxf(35.0, s["max_hp"] - 15.0)
		"tk_r_dome":
			s["shield"] += 1
		"tk_e_sharpen":
			s["damage"] *= 1.12
			s["max_hp"] = maxf(35.0, s["max_hp"] - 15.0)
		"tk_e_plate":
			s["max_hp"] += 25.0
			s["speed"] *= 0.93
		"tk_e_touch":
			s["reload"] *= 0.85
			s["max_hp"] = maxf(35.0, s["max_hp"] - 10.0)
		"tk_e_graft":
			s["max_hp"] += 30.0
		"tk_e_vial":
			s["max_hp"] = maxf(35.0, s["max_hp"] - 10.0)
		"rc_tank":
			s["nitro_k"] *= 2.0
		"rc_pockets":
			s["item_slots"] += 1
		"rc_luck":
			s["item_luck"] += 1.0
		"rc_gyro":
			s["stun_res"] = maxf(s["stun_res"], 0.67)
		"rc_tires":
			s["all_terrain"] = 1
		"rc_engine":
			s["speed"] *= 1.05
			s["turn_speed"] *= 1.15
		"rc_drift":
			s["turn_speed"] *= 1.4
			s["speed"] *= 1.04
		"rc_magnet":
			s["pick_r"] *= 2.0
		"chain":
			s["chain"] = maxf(s["chain"], 0.45)
		"stun":
			s["stun"] = minf(0.4, s["stun"] + 0.2)
			s["damage"] *= 1.05
		"gravity":
			s["pull"] += 110.0
			s["damage"] *= 1.1
		"jet":
			s["accel"] += 0.9
			s["bullet_speed"] *= 0.7
		"scope":
			s["range_dmg"] += 0.2
		"scavenger":
			s["kill_reset"] = 1
		"anchor":
			s["max_hp"] += 15.0
			s["knock_res"] = 0.7
			s["speed"] *= 0.95
		"adrenaline":
			s["adrenaline"] += 0.35
			s["max_hp"] += 10.0
		"glance":
			s["glance"] = minf(0.4, s["glance"] + 0.2)
		"phase":
			s["phase_walls"] += 1
		"sticky":
			s["direct"] *= 0.3
			s["sticky"] += 1.1
		"lastshot":
			s["last_shot"] = 2.5
		"charge":
			s["charge"] = 1.5
		"phoenix":
			s["phoenix"] = 1
			s["max_hp"] = minf(s["max_hp"], maxf(30.0, float(s["max_hp"]) - 50.0))
		"firetrail":
			s["fire_trail"] = 1
		"syn_toxblast":
			s["toxblast"] = 1
		"syn_shatter":
			s["shatter"] = 1
		"poison":
			s["direct"] *= 0.3
			s["poison"] += 1.7
		"toxic":
			s["cloud"] += 12.0
		"parasite":
			s["poison"] += 0.35
			s["poison_heal"] += 0.5
		"syn_plague":
			s["poison"] *= 1.3
			s["cloud"] *= 1.3
			s["plague"] = 1
		"syn_storm":
			s["chain"] = 0.6
			s["chain_jumps"] = 2
		"syn_boomerang":
			s["bounces"] += 1
			s["homing"] += 0.6
			s["no_self"] = 1
		"syn_cluster":
			s["split"] = 1
		"syn_rail":
			s["pierce"] = 1
			s["damage"] *= 1.25
		"syn_bloodshield":
			s["shield"] += 1
			s["shield_regen"] = _faster_regen(s, 28.0)
		"syn_squall":
			s["ammo"] += 4
			s["reload"] *= 0.4
		"syn_blizzard":
			s["aoe_status"] = 1
			s["slow"] = minf(0.6, s["slow"] + 0.15)
			s["explode"] += 25.0
			s["damage"] *= 1.15
		"syn_inferno":
			s["burn"] *= 2.0
			s["aoe_status"] = 1
		"cls_buckshot":
			s["class"] = card_id
			s["shots"] += 4
			s["max_hp"] += 35.0
			s["spread"] = maxf(s["spread"], 0.15)
			s["damage"] *= 0.7
			s["bullet_life"] = 1.0
			s["bounces"] = mini(s["bounces"], 1)
			s["reload"] *= 0.8
			s["knock"] += 25.0
		"cls_phantom":
			s["class"] = card_id
			s["speed"] *= 1.15
			s["boost_cheap"] = 1
			s["phase_boost"] = 1
		"frost":
			s["slow"] = minf(0.6, s["slow"] + 0.4)
			s["damage"] *= 1.05
		"fire":
			s["burn"] += 9.0
		"knock":
			s["knock"] += 120.0
			s["damage"] *= 1.1
		"stern":
			s["back_shots"] += 1
			s["bounces"] += 1
		"drone":
			s["regen"] += 6.0
		"glass":
			s["damage"] *= 1.55
			s["max_hp"] = minf(s["max_hp"], maxf(40.0, s["max_hp"] - 25.0))
			s["reload"] *= 1.45
		"optics":
			s["bullet_speed"] *= 1.35
			s["damage"] *= 1.2
			s["ammo"] = maxi(1, s["ammo"] - 1)
		"tracks":
			s["turn_speed"] *= 1.5
			s["speed"] *= 1.12
		"syn_executioner":
			s["crit"] += 0.15
			s["crit_mult"] = 2.5
		"syn_bastion":
			s["max_hp"] += 20.0
			s["shield_regen"] = _faster_regen(s, 10.0)
		"syn_pinball":
			s["bounces"] += 1
			s["bounce_dmg"] += 0.25
			s["no_self"] = 1
		"syn_supernova":
			s["death_blast"] *= 2.0
			s["death_dmg"] *= 2.0
		"spring":
			s["bounce_speed"] += 0.3
			s["bounces"] += 1
		"cannonball":
			s["bullet_size"] *= 2.0
			s["damage"] *= 1.25
			s["bullet_speed"] *= 0.9
		"overclock":
			s["cooldown"] *= 0.5
			s["ammo"] += 1
			s["reload"] *= 1.25
		"medkit":
			s["kill_heal"] += 45.0
			s["max_hp"] += 10.0
		"lucky":
			s["crit"] += 0.15
		"execute":
			s["execute"] += 0.8
		"barrier":
			s["shield"] += 1
			s["shield_regen"] = _faster_regen(s, 20.0)
			s["speed"] *= 0.88
		"plate":
			s["max_hp"] += 45.0
			s["speed"] *= 0.8
			s["turn_speed"] *= 0.9
		"scatter":
			s["shots"] += 2
			s["spread"] *= 2.0
			s["damage"] *= 0.8
			s["bullet_life"] = minf(float(s["bullet_life"]), 0.9)
		"magnum":
			s["damage"] *= 2.0
			s["ammo"] = maxi(1, int(s["ammo"]) - 2)
			s["cooldown"] *= 1.4
		"minigun":
			s["cooldown"] *= 0.45
			s["ammo"] += 4
			s["damage"] *= 0.72
		"light":
			s["speed"] *= 1.25
			s["turn_speed"] *= 1.15
			s["max_hp"] = minf(s["max_hp"], maxf(30.0, float(s["max_hp"]) - 20.0))
		"nano":
			s["max_hp"] += 10.0
			s["regen"] += 4.0
		"deadeye":
			s["spread"] *= 0.33
			s["damage"] *= 1.15
			s["bullet_speed"] *= 1.15
		"frag":
			s["split"] = 1
		"tactician":
			s["ab_cd_mult"] *= 0.6
		"quickload":
			s["reload"] *= 0.8
			s["ammo"] += 1
		"longbarrel":
			s["bullet_speed"] *= 1.25
			s["damage"] *= 1.12
			s["spread"] *= 0.5
		"rage":
			s["rage"] = 1
			s["max_hp"] += 10.0
		"bouncer":
			s["bounces"] += 3
			s["damage"] *= 1.05
		"nova":
			s["death_blast"] = maxf(s["death_blast"], 90.0)
			s["death_dmg"] = maxf(s["death_dmg"], 45.0)
		"syn_hedgehog":
			s["spikes"] = 8
			s["max_hp"] += 30.0
		"cls_ram":
			s["class"] = card_id
			s["max_hp"] += 35.0
			s["speed"] *= 1.2
			s["turn_speed"] *= 1.3
			s["ram_dmg"] += 40.0
		"cls_sniper":
			s["class"] = card_id
			s["damage"] *= 1.4
			s["bullet_speed"] *= 1.6
			s["cooldown"] *= 2.3
			s["reload"] *= 1.5
			s["pierce"] += 1
			s["zoom"] = 1.35
		"cls_mortar":
			s["class"] = card_id
			s["explode"] += 80.0
			s["damage"] *= 1.2
			s["bullet_size"] *= 1.5
			s["bullet_speed"] *= 0.7
			s["bounces"] = 0
		"cls_hive":
			s["class"] = card_id
			s["wagon_extra"] += 2
			s["wagon_cap"] += 4
			s["wagon_hp"] *= 1.5
			s["wagon_rate"] *= 2.0
			s["damage"] *= 0.9
		"twin":
			s["shots"] += 1
			s["damage"] *= 0.75
		"rubber":
			s["bounces"] += 2
		"turbo":
			s["speed"] *= 1.3
			s["turn_speed"] *= 1.2
		"armor":
			s["max_hp"] += 40.0
			s["speed"] *= 0.88
		"rapid":
			s["cooldown"] *= 0.6
			s["ammo"] += 1
			s["damage"] *= 0.9
		"heavy":
			s["damage"] *= 1.6
			s["bullet_size"] *= 1.6
			s["bullet_speed"] *= 0.8
			s["reload"] *= 1.25
		"mag":
			s["ammo"] += 3
		"loader":
			s["reload"] *= 0.55
		"vampire":
			s["lifesteal"] += 0.25
			s["max_hp"] += 10.0
		"boom":
			s["explode"] += 70.0
		"shield":
			s["shield"] += 1
		"angry":
			s["bounces"] += 1
			s["bounce_dmg"] += 0.3
		"rail":
			s["bullet_speed"] *= 1.45
			s["spread"] *= 0.5
		"wg_armor":
			s["wagon_hp"] *= 2.0
			s["wagon_extra"] += 1
		"wg_guns":
			s["wagon_dmg"] *= 1.8
			s["wagon_rate"] *= 1.4
		"wg_long":
			s["wagon_extra"] += 2
			s["wagon_cap"] += 3
		"wg_repair":
			s["wagon_regen"] = 1
		"cn_rain", "cn_napalm", "cn_seeker", "cn_pit", "cn_fan":
			s["cnk_" + card_id.substr(3)] += 2
		"cn_powder":
			s["cn_dmg"] *= 1.18
		"cn_crater":
			s["cn_rad"] *= 1.25
		"cn_crate":
			s["cn_ammo"] += 1
		"cn_vane":
			s["cn_wind"] *= 0.5
			s["cn_dmg"] *= 1.05
		"cn_sight":
			s["cn_sight"] *= 2.0
		"cn_tank":
			s["cn_fuel"] *= 1.8
			s["max_hp"] += 15.0
		"cn_springs":
			s["cn_fall"] = 0.0
			s["max_hp"] += 20.0
		"cn_plate":
			s["max_hp"] += 35.0
		"cn_dome":
			s["shield"] += 1
		"cn_repair":
			s["cn_heal"] += 8.0
		"cn_twice":
			s["cn_twice"] += 1
		"cn_last":
			s["cn_last"] += 45.0
		"rr_titan":
			s["max_hp"] += 55.0
			s["speed"] *= 0.9
		"rr_storm":
			s["shots"] += 3
			s["damage"] *= 0.45
		"rr_gauss":
			s["damage"] *= 1.15
			s["bullet_speed"] *= 1.25
			s["pierce"] = maxi(1, int(s["pierce"]))
		"rr_leech":
			s["lifesteal"] += 0.45
			s["max_hp"] += 20.0
		"rr_ricochet":
			s["bounces"] += 5
			s["bounce_dmg"] += 0.2
			s["damage"] *= 1.25
			s["no_self"] = 1
		"rr_reactor":
			s["ab_cd_mult"] *= 0.5
			s["max_hp"] += 20.0
		"rr_aegis":
			s["shield"] += 1
			s["shield_regen"] = _faster_regen(s, 14.0)
		"rr_nuke":
			s["explode"] += 110.0
			s["damage"] *= 1.25
			s["reload"] *= 1.25
		"homing":
			s["homing"] += 0.55
			s["damage"] *= 0.75


## Восстановление щита: из нескольких карточек действует самая быстрая.
func _faster_regen(s: Dictionary, sec: float) -> float:
	var cur := float(s["shield_regen"])
	return sec if cur <= 0.0 else minf(cur, sec)


func _apply_poly_class(s: Dictionary, c: String) -> void:
	match c:
		"pc_twin":
			s["shots"] += 1
			s["spread"] = 0.09
			s["damage"] *= 0.75
			s["cooldown"] *= 1.35
		"pc_long":
			s["damage"] *= 1.3
			s["bullet_speed"] *= 1.35
			s["cooldown"] *= 2.2
			s["zoom"] = 1.3
			s["max_hp"] -= 40.0
			s["speed"] *= 0.9
		"pc_gatling":
			s["cooldown"] *= 0.5
			s["ammo"] += 4
			s["damage"] *= 0.7
			s["spread"] *= 1.5
		"pc_ram":
			s["max_hp"] += 60.0
			s["speed"] *= 1.15
			s["ram_dmg"] += 34.0
			s["damage"] *= 0.7
		"pc_hive":
			s["wagon_extra"] += 3
			s["wagon_dmg"] *= 1.6
		"pc_triple":
			s["shots"] += 1
			s["spread"] *= 1.3
		"pc_flank":
			s["back_shots"] += 2
			s["max_hp"] += 30.0
		"pc_hunter":
			s["pierce"] = 1
			s["damage"] *= 0.92
			s["pen"] = 1   # сбивает встречный снаряд и летит дальше
		"pc_howitzer":
			s["damage"] *= 1.25
			s["explode"] = maxf(float(s["explode"]), 60.0)
			s["bullet_speed"] *= 0.8
			s["no_self"] = 1
		"pc_storm":
			s["cooldown"] *= 0.75
			s["ammo"] += 4
		"pc_buck":
			s["shots"] += 4
			s["spread"] = 0.14
			s["bullet_life"] = minf(float(s["bullet_life"]), 0.95)
			s["damage"] *= 0.75
			s["max_hp"] += 40.0
		"pc_dozer":
			s["max_hp"] += 60.0
			s["armor"] = float(s.get("armor", 0.0)) + 3.0
			s["ram_dmg"] += 20.0
		"pc_mirage":
			s["boost_cheap"] = 1
			s["phase_boost"] = 1
			s["max_hp"] -= 45.0
			s["speed"] *= 1.1
		"pc_queen":
			s["wagon_extra"] += 3
			s["wagon_rate"] *= 2.0
		"pc_miner":
			s["ability"] = "mine"
			s["max_hp"] += 50.0
			s["damage"] *= 1.6
			s["wagon_rate"] *= 1.5
			s["ab_cd_mult"] *= 0.5
		"pc_star":
			# залп сильнее на 20% при любом числе стволов, иначе однозарядным он выгоднее всех
			var n := float(s["shots"])
			s["damage"] *= 1.2 * n / (n + 2.0)
			s["shots"] += 2
			s["back_shots"] += 3
			s["spread"] *= 1.4
			s["max_hp"] *= 0.75
		"pc_titan":
			s["max_hp"] += 70.0
			s["damage"] *= 1.15
			s["speed"] *= 0.75
		"pc_comet":
			s["speed"] *= 1.25
			s["ram_dmg"] += 15.0
			s["ab_cd_mult"] *= 0.5
			s["max_hp"] -= 30.0
