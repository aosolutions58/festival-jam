class_name Wallet
extends RefCounted
## Munten, hulpjes en startvoordelen. Alle prijzen en beloningen staan hier bij elkaar.

enum { PAUSE, SURF, ARTIST }

const PRICE: Array[int] = [80, 120, 200]  # klok stil, één groep, hele kleur
const PAUSE_TIME := 10.0
const EXTRA_TIME := 30.0
const EXTRA_PRICE := 100
const START := 100
const GIFT := 1                          # van elk hulpje bij het begin, na de gratis eerste keer
const FROM_LEVEL: Array[int] = [3, 5, 7] # vanaf hier wordt het hulpje uitgelegd

# Startvoordelen kies je alleen vooraf, hulpjes alleen tijdens het spel.
enum Boon { TIME, FLYING, DOUBLE }
const BOON_PRICE: Array[int] = [80, 200, 20]
const BOON_FROM: Array[int] = [8, 10, 12]
const BOON_TIME := 15.0
const BOON_GROUPS := 2

var boons: Array[int] = [1, 1, 1]        # de eerste van elk is gratis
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


## 0 = gewoon, 1 = moeilijk (elk vijfde), 2 = heel moeilijk (elk tiende). De tijd volgt uit tools/make_levels.cpp.
static func hard(level: int) -> int:
	return 0 if level < 10 or level % 5 else 2 if level % 10 == 0 else 1


## Nog eens spelen levert bijna niets op. Verdubbelen kan met een filmpje.
static func reward(level: int, first_time: bool) -> int:
	return [10, 25, 50][hard(level)] if first_time else 2


# --- winkel ------------------------------------------------------------------------------
# De prijzen hier zie je alleen in de testversie; in de app komen ze van Google. De id's staan ook in de Play Console.

# hours: zo lang oneindig levens.
const SHOP: Array[Dictionary] = [
	{"id": "starter", "coins": 1500, "help": 3, "hours": 1, "no_ads": false, "price": "€ 1,99"},
	{"id": "friends", "coins": 2500, "help": 5, "hours": 3, "no_ads": false, "price": "€ 4,99"},
	{"id": "festival", "coins": 6000, "help": 10, "hours": 12, "no_ads": true, "price": "€ 9,99"},
	{"id": "vip", "coins": 14000, "help": 25, "hours": 48, "no_ads": true, "price": "€ 19,99"},
	{"id": "small", "coins": 1000, "help": 0, "hours": 0, "no_ads": false, "price": "€ 1,99"},
	{"id": "medium", "coins": 3000, "help": 0, "hours": 0, "no_ads": false, "price": "€ 4,99"},
	{"id": "large", "coins": 8000, "help": 0, "hours": 0, "no_ads": false, "price": "€ 9,99"},
	{"id": "no_ads", "coins": 0, "help": 0, "hours": 0, "no_ads": true, "price": "€ 3,99"},
]
const DOUBLE_FROM := 3                    # vanaf dit level kan je winst keer twee met een filmpje
const FILM_COINS := 20
const FILMS_A_DAY := 5
const GIFT_EVERY := 10                   # cadeau na elke tien gehaalde levels
const GIFT_COINS := 50
const ADS_FROM := 10                     # reclame tussen levels: niet eerder, niet vaker
const ADS_EVERY := 3
const ADS_GAP := 120.0

var no_ads := false
# Deze koop je één keer; Google onthoudt ze, dus na opnieuw installeren zijn ze er weer.
const ONCE: Array[String] = ["starter", "festival", "vip", "no_ads"]
var owned := {}
var gifts := 0                           # al gekregen cadeaus
var film_day := 0
var films := 0


func films_left(day: int) -> int:
	return FILMS_A_DAY - (films if film_day == day else 0)


func count_film(day: int) -> void:
	films = films + 1 if film_day == day else 1
	film_day = day


## kind: alleen dit hulpje; anders van elk.
func add(more_coins: int, help: int, only := -1) -> void:
	coins += more_coins
	for kind in stock.size():
		if only < 0 or kind == only:
			stock[kind] += help
			if only < 0:
				boons[kind] += help


func bought(id: String, now: int) -> void:
	for item in SHOP:
		if item.id == id:
			add(item.coins, item.help)
			no_ads = no_ads or item.no_ads
			if item.hours > 0:
				endless_until = maxi(endless_until, now) + item.hours * 3600
	restore(id)


## Al eerder gekocht: geen reclame blijft, munten krijg je maar één keer.
func restore(id: String) -> void:
	if ONCE.has(id):
		owned[id] = true
	for item in SHOP:
		if item.id == id:
			no_ads = no_ads or item.no_ads


# --- levens ------------------------------------------------------------------------------
# Je verliest er alleen een als je een level niet haalt of halverwege stopt.

const LIVES := 5
const LIFE_TIME := 20 * 60               # zo snel komt er een bij
const LIFE_PRICE := 60                   # per leven; je koopt alles wat je mist

var lives := LIVES
var life_from := 0                       # sinds wanneer het volgende leven onderweg is
var endless_until := 0


func refresh_lives(now: int) -> void:
	# Klok van de telefoon teruggezet? Dan begint het wachten gewoon opnieuw.
	life_from = mini(life_from, now)
	while lives < LIVES and now - life_from >= LIFE_TIME:
		lives += 1
		life_from += LIFE_TIME


func lives_price() -> int:
	return (LIVES - lives) * LIFE_PRICE


func endless(now: int) -> bool:
	return now < endless_until


func can_play(now: int) -> bool:
	refresh_lives(now)
	return lives > 0 or endless(now)


func lose_life(now: int) -> void:
	refresh_lives(now)
	if endless(now) or lives == 0:
		return
	if lives == LIVES:
		life_from = now
	lives -= 1


## Seconden tot het volgende leven.
func life_left(now: int) -> int:
	return life_from + LIFE_TIME - now


# --- vrijspelen --------------------------------------------------------------------------

const CARDS_FROM := 4                    # collectie
const RANKING_FROM := 6                  # ranglijst
