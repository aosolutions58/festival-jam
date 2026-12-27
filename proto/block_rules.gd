class_name BlockRules
extends RefCounted
## Proef 2, schuif naar je poort: groepen op een rooster, poorten van twee vakken aan de rand.

const W := 6
const H := 8
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]   # zijde 0..3

var kinds: Array[int] = []
var shapes: Array = []                   # per groep de vakken vanaf (0, 0)
var at: Array = []                       # plek per groep, null = weg
var gates: Array = []                    # [zijde, eerste vak, kleur]
var time := 90.0


func _init(d: Dictionary) -> void:
	time = d.time
	for b: Array in d.blocks:
		kinds.append("RBYGPK".find(b[0]))
		shapes.append(b[1].map(func(c: Array) -> Vector2i: return Vector2i(int(c[0]), int(c[1]))))
		at.append(Vector2i(int(b[2]), int(b[3])))
	for g: Array in d.gates:
		gates.append([int(g[0]), int(g[1]), "RBYGPK".find(g[2])])


func grid(but: int) -> Dictionary:
	var out := {}
	for i in shapes.size():
		if i != but and at[i] != null:
			for c: Vector2i in shapes[i]:
				out[c + at[i]] = i
	return out


func fits(i: int, where: Vector2i, taken: Dictionary) -> bool:
	for c: Vector2i in shapes[i]:
		var p := c + where
		if p.x < 0 or p.y < 0 or p.x >= W or p.y >= H or taken.has(p):
			return false
	return true


func extent(i: int) -> Vector2i:
	var out := Vector2i.ONE
	for c: Vector2i in shapes[i]:
		out = out.max(c + Vector2i.ONE)
	return out


## Staat de groep tegen zijn eigen poort en past hij erdoor? Geeft de poort, of -1.
func exit_at(i: int, where: Vector2i) -> int:
	var size := extent(i)
	for g in gates.size():
		var side: int = gates[g][0]
		if gates[g][2] != kinds[i]:
			continue
		var touching: bool = [where.y == 0, where.x + size.x == W, where.y + size.y == H, where.x == 0][side]
		var from := where.x if side % 2 == 0 else where.y
		var wide := size.x if side % 2 == 0 else size.y
		if touching and from >= gates[g][1] and from + wide <= gates[g][1] + 2:
			return g
	return -1


## Alle plekken waar de groep heen kan schuiven: plek -> vorige plek.
func reach(i: int) -> Dictionary:
	var taken := grid(i)
	var from := {at[i]: null}
	var open: Array = [at[i]]
	while not open.is_empty():
		var p: Vector2i = open.pop_front()
		for d in DIRS:
			if not from.has(p + d) and fits(i, p + d, taken):
				from[p + d] = p
				open.append(p + d)
	return from


func _clear_easy(steps: Array) -> void:
	var again := true
	while again:
		again = false
		for i in shapes.size():
			if at[i] == null:
				continue
			for p: Vector2i in reach(i):
				if exit_at(i, p) >= 0:
					steps.append([i, p])
					at[i] = null
					again = true
					break


## Oplossing als [[groep, plek], ...]; leeg = niet gevonden. `moves` = keren opzij schuiven.
func solve(limit := 300) -> Array:
	var begin := at.duplicate()
	var open: Array = [[at.duplicate(), []]]
	var seen := {}
	var out: Array = []
	while not open.is_empty() and seen.size() < limit:
		var now: Array = open.pop_front()
		at = now[0]
		var steps: Array = now[1]
		_clear_easy(steps)
		if at.count(null) == at.size():
			out = steps
			break
		var key := str(at)
		if seen.has(key):
			continue
		seen[key] = true
		var here := at
		for i in shapes.size():
			if here[i] == null:
				continue
			for p: Vector2i in reach(i):
				if p != here[i]:
					var next := here.duplicate()
					next[i] = p
					open.append([next, steps + [[i, p]]])
	at = begin
	return out
