class_name Cards
extends RefCounted
## Verzamelkaarten: vier bands van zes. Je krijgt er een bij elk level dat je voor het eerst haalt.
## Ze zijn niet te koop.

const PER_SET := 6
const SETS := [["DJs", Color("7b4fe0")], ["Summer", Color("f59a23")], ["Rock", Color("e2455f")], ["Royal", Color("1f9fd8")]]
const SET_COINS := 100
const DOUBLE := 5                        # munten voor een kaart die je al hebt

var have := {}
var paid := 0                            # al beloonde volle bands


static func total() -> int:
	return SETS.size() * PER_SET


## Geeft [kaart, nieuw]. Vaker een nieuwe dan een dubbele, dus het loopt nooit vast.
func draw() -> Array:
	var missing := range(total()).filter(func(i: int) -> bool: return not have.has(i))
	var id: int = missing.pick_random() if not missing.is_empty() and (have.is_empty() or randf() < .7) else have.keys().pick_random()
	var fresh := not have.has(id)
	have[id] = true
	return [id, fresh]


func in_set(s: int) -> int:
	return range(PER_SET).filter(func(i: int) -> bool: return have.has(s * PER_SET + i)).size()


func full_sets() -> int:
	return range(SETS.size()).filter(func(s: int) -> bool: return in_set(s) == PER_SET).size()
