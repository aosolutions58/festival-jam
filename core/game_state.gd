class_name GameState
extends RefCounted
## De spelregels, zonder beeld. Het spel én de levelcontrole gebruiken deze klasse,
## dus een level dat hier oplosbaar is, is dat in het spel ook.
##
## Een zet = een kolom kiezen. Het voorste vak daarvan komt op een vrije plek op het plein.
## Daarna loopt de rij door zolang de voorste persoon in een open vak past; anders wacht
## de rij. Een vol vak vertrekt en maakt zijn plek vrij.
## Verloren: alle plekken bezet terwijl de voorste persoon nergens in past.

enum Ev { ENTER, FULL, STUCK }

var level: LevelData
var head := 0                      # index van de voorste in de rij
var tops := PackedInt32Array()     # per kolom: hoeveel vakken al gekozen
var open: Array = []               # per plek [kleur, plekken, bezet, volgnummer] of null
var lost := false
var _serial := 0


func _init(data: LevelData) -> void:
	level = data
	tops.resize(data.columns.size())
	open.resize(data.spots)


func copy() -> GameState:
	var out := GameState.new(level)
	out.head = head
	out.tops = tops.duplicate()
	out.open = open.duplicate(true)
	out.lost = lost
	out._serial = _serial
	return out


func is_won() -> bool:
	return not lost and head == level.queue.size()


func can_play(col: int) -> bool:
	return not lost and col >= 0 and col < tops.size() \
		and tops[col] < level.columns[col].size() and free_spots() > 0


func free_spots() -> int:
	return open.count(null)


## Speelt een zet en geeft de gebeurtenissen terug in volgorde: [soort, persoon, plek, stoel]
func play(col: int, spot := -1) -> Array:
	var events: Array = []
	if not can_play(col):
		return events
	if spot < 0 or open[spot] != null:
		spot = open.find(null)
	var zone: Vector2i = level.columns[col][tops[col]]
	tops[col] += 1
	_serial += 1
	open[spot] = [zone.x, zone.y, 0, _serial]
	while head < level.queue.size():
		var at := _spot_for(level.queue[head])
		if at < 0:
			break
		events.append([Ev.ENTER, head, at, open[at][2]])
		head += 1
		open[at][2] += 1
		if open[at][2] == open[at][1]:
			open[at] = null
			events.append([Ev.FULL, -1, at, -1])
	if head < level.queue.size() and free_spots() == 0:
		lost = true
		events.append([Ev.STUCK, head, -1, -1])
	return events


## Bij twee open vakken van dezelfde kleur loopt het oudste eerst vol.
func _spot_for(kind: int) -> int:
	var best := -1
	for i in open.size():
		if open[i] != null and open[i][0] == kind and (best < 0 or open[i][3] < open[best][3]):
			best = i
	return best


## Unieke omschrijving van de stand; op welke plek een vak staat maakt niet uit.
func key() -> String:
	var rows: Array = open.filter(func(z: Variant) -> bool: return z != null)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3] if a[0] == b[0] else a[0] < b[0])
	var out := str(tops)
	for z: Array in rows:
		out += "|%d.%d" % [z[0], z[1] - z[2]]
	return out
