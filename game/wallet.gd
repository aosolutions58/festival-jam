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
