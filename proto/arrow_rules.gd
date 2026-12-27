class_name ArrowRules
extends RefCounted
## Proef 3, wie kan eruit: een groep loopt recht vooruit weg, als er niemand in de weg staat.

const W := 7
const H := 10

var kinds: Array[int] = []
var dirs: Array[Vector2i] = []
var cells: Array = []                    # per groep de vakken, voorste eerst
var gone := {}


func _init(d: Dictionary) -> void:
	for g: Array in d.groups:
		add("RBYGPK".find(g[0]), BlockRules.DIRS[int(g[1])], Vector2i(int(g[2]), int(g[3])), int(g[4]))


func add(kind: int, dir: Vector2i, front: Vector2i, size: int) -> void:
	kinds.append(kind)
	dirs.append(dir)
	cells.append(range(size).map(func(n: int) -> Vector2i: return front - dir * n))


func grid() -> Dictionary:
	var out := {}
	for i in cells.size():
		if not gone.has(i):
			for c: Vector2i in cells[i]:
				out[c] = i
	return out


## Aantal vrije vakken vóór de groep; -1 = helemaal vrij tot de rand.
func room(i: int, taken: Dictionary) -> int:
	var p: Vector2i = cells[i][0] + dirs[i]
	var n := 0
	while p.x >= 0 and p.y >= 0 and p.x < W and p.y < H:
		if taken.has(p):
			return n
		n += 1
		p += dirs[i]
	return -1


func movable() -> Array:
	var taken := grid()
	return range(cells.size()).filter(func(i: int) -> bool: return not gone.has(i) and room(i, taken) < 0)
