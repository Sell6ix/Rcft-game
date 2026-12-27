extends RefCounted
## Что продаётся в магазине и сколько стоит. Только внешний вид: на бой ничего отсюда не влияет.
## Всё, чего здесь нет, бесплатно (часть раскрасок и эмблем открывает уровень, см. Profile.UNLOCKS).
## Нельзя переносить сюда то, что уже было бесплатным в вышедшей версии: у игроков бы это отняло.

## «ключ/деталь» → цена в жетонах. Ключи — те же, что в гараже: skin, emblem и Look.SLOTS.
const ITEMS := {
	"body/retro": 200, "body/hover": 350, "body/crawler": 350,
	"tower/ring": 200, "tower/claw": 350,
	"muz/fang": 100, "muz/hot": 200, "muz/pencil": 200,
	"skin/web": 100, "skin/topo": 100, "skin/leopard": 200, "skin/circuit": 200, "skin/splash": 200, "skin/gradient": 200, "skin/lightning": 350,
	"decal/paws": 100, "decal/splat": 100, "decal/shark": 200,
	"emblem/radiation": 100, "emblem/diamond": 200,
	"deco/tophat": 200, "deco/santa": 200, "deco/halo": 350, "deco/duck": 350, "deco/propeller": 350, "deco/siren": 350,
	"rear/fox": 200, "rear/cape": 200, "rear/rockets": 350, "rear/chest": 350,
	"pal/cat": 200, "pal/bee": 350, "pal/drone": 350, "pal/mini": 600, "pal/ufo": 600,
	"glow/pulse": 200, "glow/duo": 350,
	"trail/paws": 100, "trail/stars": 200, "trail/flowers": 200, "trail/fire": 350,
	"flash/ring": 100, "flash/bolts": 200, "flash/confetti": 200,
	"boom/bolts": 200, "boom/coins": 200, "boom/ghost": 350, "boom/firework": 350,
	"win/dance": 200, "win/coins": 200, "win/firework": 350, "win/king": 600,
}

## Новичку — на первую покупку. Кто играл до магазина, получает и за прошлый опыт, но не больше OLD_XP_MAX.
const START := 100
const OLD_XP_MAX := 900
## Жетонов за матч столько же, сколько опыта, но не больше этого за минуту игры: «Полигон» за десять минут даёт
## тысячи опыта, а «Раунды» — полсотни. Мгновенно законченный матч ничего не приносит.
const PER_MINUTE := 8.0


static func for_match(xp: int, seconds: float) -> int:
	return clampi(xp, 0, int(seconds / 60.0 * PER_MINUTE))


static func name_of(item: String) -> String:
	var key := item.get_slice("/", 0)
	var id := item.get_slice("/", 1)
	for e in list(key):
		if e[0] == id:
			return e[1]
	return id


## Все детали раздела: [[id, название], …].
static func list(key: String) -> Array:
	match key:
		"skin": return Profile.SKINS.map(func(s): return [s["id"], s["name"]])
		"emblem": return Profile.EMBLEMS
		"exhaust": return Profile.EXHAUSTS
	return Profile.Look.SLOTS[key]
