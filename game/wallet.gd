class_name Wallet
extends RefCounted
## Munten en hulpjes. Alle prijzen en beloningen staan hier bij elkaar.

enum { PAUSE, SURF, ARTIST }

const PRICE: Array[int] = [40, 60, 100]  # klok stil, één groep, hele kleur
const PAUSE_TIME := 10.0
const EXTRA_TIME := 30.0
const EXTRA_PRICE := 50
const START := 100
const GIFT := 1                          # van elk hulpje bij het begin, na de gratis eerste keer
const FROM_LEVEL: Array[int] = [3, 5, 7] # vanaf hier wordt het hulpje uitgelegd

var coins := START
var stock: Array[int] = [GIFT, GIFT, GIFT]
var learned: Array[bool] = [false, false, false]


func can(kind: int) -> bool:
	return stock[kind] > 0 or coins >= PRICE[kind]


func use(kind: int) -> void:
	if stock[kind] > 0:
		stock[kind] -= 1
	else:
		coins -= PRICE[kind]


## Het hulpje dat in dit level aan de beurt is voor uitleg, of -1. Eén per keer.
func lesson(level: int) -> int:
	for kind in learned.size():
		if not learned[kind]:
			return kind if level >= FROM_LEVEL[kind] else -1
	return -1


## Elk vijfde level is het grote feest. Nog eens spelen levert een beetje op.
static func reward(level: int, first_time: bool) -> int:
	if not first_time:
		return 5
	return 50 if level % 5 == 0 else 20


# --- winkel ------------------------------------------------------------------------------
# Prijzen zijn voorbeelden; in de echte apps komen ze van Google en Apple.

const SHOP: Array[Dictionary] = [
	{"id": "starter", "coins": 1500, "help": 3, "price": "€ 1,99"},
	{"id": "no_ads", "coins": 0, "help": 0, "price": "€ 3,99"},
	{"id": "small", "coins": 1000, "help": 0, "price": "€ 1,99"},
	{"id": "medium", "coins": 3000, "help": 0, "price": "€ 4,99"},
	{"id": "large", "coins": 8000, "help": 0, "price": "€ 9,99"},
]
const FILM_COINS := 30
const FILMS_A_DAY := 5
const GIFT_EVERY := 10                   # cadeau na elke tien gehaalde levels
const GIFT_COINS := 100
const ADS_FROM := 10                     # reclame tussen levels: niet eerder, niet vaker
const ADS_EVERY := 3
const ADS_GAP := 120.0

var no_ads := false
var starter_bought := false
var gifts := 0                           # al gekregen cadeaus
var film_day := 0
var films := 0


func films_left(day: int) -> int:
	return FILMS_A_DAY - (films if film_day == day else 0)


func count_film(day: int) -> void:
	films = films + 1 if film_day == day else 1
	film_day = day


func add(more_coins: int, help: int) -> void:
	coins += more_coins
	for kind in stock.size():
		stock[kind] += help


func bought(id: String) -> void:
	for item in SHOP:
		if item.id == id:
			add(item.coins, item.help)
	no_ads = no_ads or id == "no_ads"
	starter_bought = starter_bought or id == "starter"
