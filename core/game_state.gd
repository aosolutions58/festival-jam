class_name GameState
extends RefCounted
## De spelregels, zonder beeld. Het spel én de levelcontrole gebruiken deze klasse,
## dus een level dat hier oplosbaar is, is dat in het spel ook.
##
## Een zet = een kolom kiezen. Het voorste vak daarvan gaat open:
##  1. wachtenden met die kleur gaan er als eersten in;
##  2. daarna loopt de rij door tot het vak vol is; wie een andere kleur heeft,
##     gaat naar een wachtplek. Is er geen plek meer, dan is het verloren.

enum Ev { FROM_WAIT, FROM_QUEUE, TO_WAIT, OVERFLOW, ZONE_FULL }

var level: LevelData
var head := 0                      # index van de voorste in de rij
var tops := PackedInt32Array()     # per kolom: hoeveel vakken al klaar
var slots := PackedInt32Array()    # per wachtplek: persoon-index of -1
var lost := false


func _init(data: LevelData) -> void:
	level = data
	tops.resize(data.columns.size())
	slots.resize(data.wait)
	slots.fill(-1)


func is_won() -> bool:
	if lost:
		return false
	for c in tops.size():
		if tops[c] < level.columns[c].size():
			return false
	return true


func can_play(col: int) -> bool:
	return not lost and col >= 0 and col < tops.size() and tops[col] < level.columns[col].size()


func waiting_count() -> int:
	return slots.size() - slots.count(-1)


## Speelt een zet en geeft de gebeurtenissen terug in volgorde: [soort, persoon, plek]
func play(col: int) -> Array:
	var events: Array = []
	if not can_play(col):
		return events
	var zone: Vector2i = level.columns[col][tops[col]]
	var filled := 0
	for s in slots.size():
		if filled < zone.y and slots[s] >= 0 and level.queue[slots[s]] == zone.x:
			events.append([Ev.FROM_WAIT, slots[s], filled, s])
			slots[s] = -1
			filled += 1
	while filled < zone.y:
		var person := head
		head += 1
		if level.queue[person] == zone.x:
			events.append([Ev.FROM_QUEUE, person, filled])
			filled += 1
			continue
		var free := slots.find(-1)
		if free < 0:
			lost = true
			events.append([Ev.OVERFLOW, person, -1])
			return events
		slots[free] = person
		events.append([Ev.TO_WAIT, person, free])
	tops[col] += 1
	events.append([Ev.ZONE_FULL, -1, -1])
	return events
