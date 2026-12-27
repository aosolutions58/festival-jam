class_name PileRules
extends RefCounted
## Proef 1, kaartjesstapel: alleen een kaart waar niets op ligt mag naar een vrije poort.

const GATES := 3
const HALF := Vector2(1.16, .78)

var queue := PackedInt32Array()
var size := 1.25                         # schaal van een kaart in de stapel
var hidden := false                      # bedekte kaarten liggen omgekeerd
var cards: Array = []                    # {kind, size, x, z, layer, turn}
var above: Array = []                    # per kaart: welke kaarten erop liggen


func _init(d: Dictionary) -> void:
	size = d.size
	hidden = d.hidden
	for ch: String in d.queue:
		queue.append("RBYGPK".find(ch))
	for c: Array in d.cards:
		cards.append({"kind": "RBYGPK".find(c[0]), "size": int(c[1]), "x": c[2], "z": c[3], "layer": int(c[4]), "turn": c[5], "scale": size})
	above = covers(cards)


static func outline(c: Dictionary, shrink := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		out.append((corner * (HALF * float(c.scale) - Vector2.ONE * shrink)).rotated(-deg_to_rad(c.turn)) + Vector2(c.x, c.z))
	return out


static func covers(list: Array) -> Array:
	var out: Array = []
	for a: Dictionary in list:
		var on: Array = []
		for i in list.size():
			if list[i].layer > a.layer and not Geometry2D.intersect_polygons(outline(a, .1), outline(list[i], .1)).is_empty():
				on.append(i)
		out.append(on)
	return out


func is_free(i: int, gone: Dictionary) -> bool:
	return not gone.has(i) and above[i].all(func(j: int) -> bool: return gone.has(j))


## Speelt een reeks kaarten; geeft het aantal mensen dat nog buiten staat.
## choose(vrije kaarten, kleur vooraan) -> kaart
func simulate(choose: Callable) -> int:
	var gone := {}
	var gates: Array = []                # [kleur, plekken over]
	var head := 0
	while true:
		var moved := true
		while moved and head < queue.size():
			moved = false
			for g: Array in gates:
				if g[0] == queue[head]:
					g[1] -= 1
					head += 1
					moved = true
					if g[1] == 0:
						gates.erase(g)
					break
		if head == queue.size() or gates.size() == GATES:
			break
		var free := range(cards.size()).filter(func(i: int) -> bool: return is_free(i, gone))
		if free.is_empty():
			break
		var pick: int = choose.call(free, queue[head])
		gone[pick] = true
		gates.append([cards[pick].kind, cards[pick].size])
	return queue.size() - head
