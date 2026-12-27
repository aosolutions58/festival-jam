class_name Solver
extends RefCounted
## Exacte oplosser: rekent alle bereikbare standen door met de echte spelregels.

const LIMIT := 60000        # meer standen dan dit: level te groot om te garanderen

var _level: LevelData
var _memo := {}


func _init(level: LevelData) -> void:
	_level = level


## {ok: oplossing mogelijk, chance: winkans bij willekeurig tikken, moves: goede kolommen}
func analyse(state: GameState = null) -> Dictionary:
	if state == null:
		state = GameState.new(_level)
	if state.is_won():
		return {"ok": true, "chance": 1.0, "moves": []}
	if state.lost or _memo.size() > LIMIT:
		return {"ok": false, "chance": 0.0, "moves": []}
	var key := state.key()
	if _memo.has(key):
		return _memo[key]
	var options := 0
	var chance := 0.0
	var moves: Array = []
	for c in state.tops.size():
		if not state.can_play(c):
			continue
		options += 1
		var next := state.copy()
		next.play(c)
		var sub := analyse(next)
		chance += sub.chance
		if sub.ok:
			moves.append(c)
	var out := {"ok": not moves.is_empty(), "chance": chance / maxi(options, 1), "moves": moves}
	_memo[key] = out
	return out


func good_moves(state: GameState) -> Array:
	return analyse(state).moves


func solution() -> Array:
	var state := GameState.new(_level)
	var out: Array = []
	while not state.is_won():
		var moves := good_moves(state)
		if moves.is_empty():
			return out
		out.append(moves[0])
		state.play(moves[0])
	return out


## Speelt zonder vooruitkijken: steeds de kleur van de voorste persoon, anders de eerste kolom.
func simple_wins() -> bool:
	var state := GameState.new(_level)
	while not state.lost and not state.is_won():
		var pick := -1
		for c in state.tops.size():
			if not state.can_play(c):
				continue
			if pick < 0 or _level.columns[c][state.tops[c]].x == _level.queue[state.head]:
				pick = c
				if _level.columns[c][state.tops[c]].x == _level.queue[state.head]:
					break
		state.play(pick)
	return state.is_won()
