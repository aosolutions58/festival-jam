class_name Solver
extends RefCounted
## Exacte oplosser.
##
## Wie er wacht, hangt alleen af van WELKE vakken klaar zijn, niet van de volgorde.
## Een toestand is dus gewoon `tops`; dat zijn er hooguit een paar duizend, zodat we
## alles kunnen doorrekenen in plaats van te gokken.

var _level: LevelData
var _nth: Array = []      # _nth[kleur][n] = lengte van de rij t/m de n-de van die kleur
var _memo := {}


func _init(level: LevelData) -> void:
	_level = level
	for k in LevelData.LETTERS.length():
		_nth.append(PackedInt32Array([0]))
	for i in level.queue.size():
		_nth[level.queue[i]].append(i + 1)


## Aantal wachtenden nadat vakken `tops` klaar zijn; -1 = onbereikbaar (te vol).
func waiting_after(tops: PackedInt32Array) -> int:
	var per_kind := PackedInt32Array()
	per_kind.resize(_nth.size())
	var seated := 0
	for c in tops.size():
		for i in tops[c]:
			var z: Vector2i = _level.columns[c][i]
			per_kind[z.x] += z.y
			seated += z.y
	var walked := 0
	for k in per_kind.size():
		walked = maxi(walked, _nth[k][per_kind[k]])
	return walked - seated


## Past de zet? Terwijl de rij loopt komen er alleen wachtenden bij, en de laatste
## gast stapt meteen in: de stand na de zet is dus ook de piek.
func fits(after: PackedInt32Array) -> bool:
	return waiting_after(after) <= _level.wait


## {ok: oplossing mogelijk, chance: winkans bij willekeurig tikken}
func analyse(tops: PackedInt32Array) -> Dictionary:
	if _memo.has(tops):
		return _memo[tops]
	var options := 0
	var good := 0
	var chance := 0.0
	var moves: Array = []
	for c in tops.size():
		if tops[c] >= _level.columns[c].size():
			continue
		options += 1
		var next := tops.duplicate()
		next[c] += 1
		if not fits(next):
			continue
		var sub := analyse(next)
		chance += sub.chance
		if sub.ok:
			good += 1
			moves.append(c)
	var out := {"ok": options == 0 or good > 0, "chance": 1.0 if options == 0 else chance / options,
		"moves": moves, "options": options}
	_memo[tops] = out
	return out


func start() -> PackedInt32Array:
	var t := PackedInt32Array()
	t.resize(_level.columns.size())
	return t


func good_moves(tops: PackedInt32Array) -> Array:
	return analyse(tops).moves


func solution() -> Array:
	var t := start()
	var out: Array = []
	while true:
		var m := good_moves(t)
		if m.is_empty():
			return out
		out.append(m[0])
		t = t.duplicate()
		t[m[0]] += 1
	return out


## Speelt "dom slim": steeds het vak dat nú de minste wachtenden geeft.
func greedy_wins() -> bool:
	var t := start()
	while true:
		var best := -1
		var best_wait := 999
		var left := false
		for c in t.size():
			if t[c] >= _level.columns[c].size():
				continue
			left = true
			var n := t.duplicate()
			n[c] += 1
			var w := waiting_after(n)
			if fits(n) and w < best_wait:
				best_wait = w
				best = c
		if not left:
			return true
		if best < 0:
			return false
		t[best] += 1
	return false
