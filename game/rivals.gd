class_name Rivals
extends RefCounted
## Ranglijst van drie dagen tegen verzonnen festivalgangers. Hun punten volgen uit de klok, dus er is geen
## internet nodig. Het zijn geen echte spelers en dat staat er ook bij (tekst BOTS).

const NAMES := ["Luna", "Miso", "Koko", "Ziggy", "Pip", "Nova", "Bobbi", "Taco", "Mimi", "Jazz", "Otis", "Fizz", "Lola", "Momo", "Remy", "Kiki", "Dino", "Suki", "Toto"]
const ROUND := 3 * 86400
const PRIZES := [300, 200, 150]          # nummer 1, 2 en 3
const TOP_TEN := 50

var began := 0
var points := 0


func start(now: int) -> void:
	began = now
	points = 0


func over(now: int) -> bool:
	return now >= began + ROUND


## Punten van rivaal i; loopt met sprongetjes op, de een wat eerder dan de ander.
func rival(i: int, now: int) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = hash([began, i])
	var goal := lerpf(60, 1500, pow(i / float(NAMES.size() - 1), 1.5)) * r.randf_range(.88, 1.12)
	var part := clampf((now - began) / float(ROUND), 0.0, 1.0)
	var swing := r.randf_range(0.0, TAU)
	part = clampf(part + .02 * (sin(part * 40.0 + swing) - sin(swing)) * minf(1.0, (1.0 - part) * 20.0), 0.0, 1.0)
	var hop := r.randi_range(24, 44)
	# Een kleine voorsprong: er is meteen iemand om in te halen.
	return int(goal * (.12 + .88 * part) / hop + .5) * hop


## [[naam, punten, soort, ben jij het], ...] van hoog naar laag. Bij gelijke stand sta jij boven.
func table(now: int, face := 0) -> Array:
	var out: Array = [["", points, face, true]]
	for i in NAMES.size():
		out.append([NAMES[i], rival(i, now), i, false])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and a[3] and not b[3]))
	return out


func rank(now: int) -> int:
	var above := 1
	for i in NAMES.size():
		above += int(rival(i, now) > points)
	return above


static func prize(place: int) -> int:
	return PRIZES[place - 1] if place <= PRIZES.size() else TOP_TEN if place <= 10 else 0
