class_name Rules
extends RefCounted
## Spelregels zonder beeld: groepen op een rooster, poorten van twee vakken aan de rand.
## Een groep loopt vanzelf naar buiten zodra hij recht voor zijn eigen poort staat en er niemand tussen staat.

const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]   # zijde 0..3
const LETTERS := "RBYGPK"
const WALL := 999

var kinds: Array[int] = []
var shapes: Array = []                   # per groep de vakken vanaf (0, 0)
var sizes: Array[Vector2i] = []
var at: Array = []                       # plek per groep, null = weg
var gates: Array = []                    # [zijde, eerste vak, kleur]
var walls: Array = []                    # vakken met een plantenbak of een kist
var wall_waits: Array[int] = []          # kist verdwijnt als er zoveel groepen weg zijn; 0 = blijft altijd staan
var waits: Array[int] = []               # groep zit op slot tot er zoveel groepen weg zijn
var axes: Array[int] = []                # 1 = schuift alleen opzij, 2 = alleen op en neer
var under: Array[int] = []               # kleur van de groep die hieronder nog staat, of -1
var gate_wide: Array[int] = []           # twee vakken breed, of één
var gate_waits: Array[int] = []          # poort blijft dicht tot er zoveel groepen weg zijn
var layers := 0                          # zoveel groepen stonden er bij het begin onder een andere
var time := 90.0
var cols := 6                            # moeilijke levels hebben een groter veld: "size" in het bestand
var rows := 8


static func path(id: int) -> String:
	return "res://levels/level_%03d.json" % id


static func read(id: int) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path(id)))


static func count_levels() -> int:
	var n := 0
	while FileAccess.file_exists(path(n + 1)):
		n += 1
	return n


func _init(d: Dictionary) -> void:
	time = d.time
	if d.has("size"):
		cols = int(d.size[0])
		rows = int(d.size[1])
	for b: Array in d.blocks:
		kinds.append(LETTERS.find(b[0]))
		shapes.append(b[1].map(func(c: Array) -> Vector2i: return Vector2i(int(c[0]), int(c[1]))))
		at.append(Vector2i(int(b[2]), int(b[3])))
		var size := Vector2i.ONE
		for c: Vector2i in shapes.back():
			size = size.max(c + Vector2i.ONE)
		sizes.append(size)
		waits.append(int(b[4]) if b.size() > 4 else 0)
		var extra: String = b[5] if b.size() > 5 else ""
		axes.append("-|".find(extra) + 1 if extra != "" else 0)
		under.append(LETTERS.find(extra) if extra != "" else -1)
		layers += int(under.back() >= 0)
	for w: Array in d.get("walls", []):
		walls.append(Vector2i(int(w[0]), int(w[1])))
		wall_waits.append(int(w[2]) if w.size() > 2 else 0)
	for g: Array in d.gates:
		gates.append([int(g[0]), int(g[1]), LETTERS.find(g[2])])
		gate_waits.append(int(g[3]) if g.size() > 3 else 0)
		gate_wide.append(int(g[4]) if g.size() > 4 else 2)


func locked(i: int) -> bool:
	return waits[i] > gone()


func closed(g: int) -> bool:
	return gate_waits[g] > gone()


## Bakken en kisten die er nog staan.
func blocks() -> int:
	var left := gone()
	return wall_waits.filter(func(w: int) -> bool: return w == 0 or w > left).size()


## Zoveel groepen zijn er weg.
func gone() -> int:
	return at.count(null) + layers - (under.size() - under.count(-1))


## Alle groepen, ook die er nog onder staan.
func total() -> int:
	return at.size() + layers


## De groep gaat weg. Stond er een onder, dan komt die tevoorschijn op dezelfde plek.
func take(i: int) -> void:
	if under[i] >= 0:
		kinds[i] = under[i]
		under[i] = -1
	else:
		at[i] = null


## Bezette vakken: vak -> groep, of WALL.
func grid(but := -1) -> Dictionary:
	var out := {}
	var left := gone()
	for w in walls.size():
		if wall_waits[w] == 0 or wall_waits[w] > left:
			out[walls[w]] = WALL
	for i in shapes.size():
		if i != but and at[i] != null:
			for c: Vector2i in shapes[i]:
				out[c + at[i]] = i
	return out


func fits(i: int, where: Vector2i, taken: Dictionary) -> bool:
	for c: Vector2i in shapes[i]:
		var p := c + where
		if p.x < 0 or p.y < 0 or p.x >= cols or p.y >= rows or taken.get(p, i) != i:
			return false
	return true


## Vakken waar de groep overheen loopt op weg naar buiten.
func lane(i: int, where: Vector2i, side: int) -> Dictionary:
	var out := {}
	for c: Vector2i in shapes[i]:
		var p := c + where
		while p.x >= 0 and p.y >= 0 and p.x < cols and p.y < rows:
			out[p] = true
			p += DIRS[side]
	return out


## De poort waar de groep tegenaan staat en doorheen kan, of -1.
func way_out(i: int, where: Vector2i, taken: Dictionary) -> int:
	for g in gates.size():
		if gates[g][2] != kinds[i] or closed(g):
			continue
		var side: int = gates[g][0]
		var from := where.x if side % 2 == 0 else where.y
		var wide := sizes[i].x if side % 2 == 0 else sizes[i].y
		if from < gates[g][1] or from + wide > gates[g][1] + gate_wide[g]:
			continue
		var gap: int = [where.y, cols - sizes[i].x - where.x, rows - sizes[i].y - where.y, where.x][side]
		if gap == 0 and lane(i, where, side).keys().all(func(p: Vector2i) -> bool: return taken.get(p, i) == i):
			return g
	return -1


## Alle plekken waar de groep heen kan schuiven, dichtstbijzijnde eerst: plek -> vorige plek.
func reach(i: int) -> Dictionary:
	var taken := grid(i)
	var from := {at[i]: null}
	var open: Array = [at[i]]
	var next := 0
	while next < open.size():
		var p: Vector2i = open[next]
		next += 1
		for d in DIRS:
			if axes[i] > 0 and d[2 - axes[i]] != 0:
				continue
			if not from.has(p + d) and fits(i, p + d, taken):
				from[p + d] = p
				open.append(p + d)
	return from


## Kortste weg van vak naar vak om alles heen, of leeg.
func route(i: int, start: Vector2i, to: Vector2i, taken: Dictionary) -> Array:
	var from := {start: null}
	var open: Array = [start]
	var next := 0
	while next < open.size() and not from.has(to):
		var p: Vector2i = open[next]
		next += 1
		for d in DIRS:
			if axes[i] > 0 and d[2 - axes[i]] != 0:
				continue
			if not from.has(p + d) and fits(i, p + d, taken):
				from[p + d] = p
				open.append(p + d)
	if not from.has(to):
		return []
	var out: Array = [to]
	while from[out[0]] != null:
		out.push_front(from[out[0]])
	return out


## Iedereen die kan gaan, gaat; ook wie daardoor pas vrij komt.
func let_go() -> void:
	var again := true
	while again:
		again = false
		var taken := grid()
		for i in shapes.size():
			if at[i] != null and not locked(i) and way_out(i, at[i], taken) >= 0:
				take(i)
				again = true
				break


## Eén keer schuiven waarna de groep zelf naar buiten kan: [groep, plek] of leeg.
func easy_step() -> Array:
	for i in shapes.size():
		if at[i] == null or locked(i):
			continue
		var taken := grid(i)
		for p: Vector2i in reach(i):
			if way_out(i, p, taken) >= 0:
				return [i, p]
	return []


## Oplossing als [[groep, plek], ...]; leeg = niet gevonden. Iemand weghalen kan nooit kwaad en schuiven kan
## altijd terug, dus vastlopen bestaat niet: telkens de kortste manier zoeken om weer iemand weg te krijgen.
## Wie daarvoor eerst opzij moet, staat erin als [groep, plek, true]. limit = zoveel standen per keer.
func solve(limit := 60) -> Array:
	var begin := [at.duplicate(), kinds.duplicate(), under.duplicate()]
	var out: Array = []
	while true:
		let_go()
		if at.count(null) == at.size():
			break
		var step := easy_step()
		if not step.is_empty():
			out.append(step)
			at[step[0]] = step[1]
			continue
		var way := _make_room(limit)
		if way.is_empty():
			out = []
			break
		for s: Array in way:
			out.append(s)
			at[s[0]] = s[1]
	at = begin[0]
	kinds = begin[1]
	under = begin[2]
	return out


## De minste groepen opzij waarna er weer iemand weg kan.
func _make_room(limit: int) -> Array:
	var here := at
	var open: Array = [[at, []]]
	var seen := {str(at): true}
	var next := 0
	while next < open.size() and next < limit:
		var now: Array = open[next]
		next += 1
		for i in shapes.size():
			at = now[0]
			if at[i] == null or locked(i):
				continue
			for p: Vector2i in reach(i):
				if p == now[0][i]:
					continue
				at = now[0].duplicate()
				at[i] = p
				var key := str(at)
				if seen.has(key):
					continue
				seen[key] = true
				var steps: Array = now[1] + [[i, p, true]]
				if not easy_step().is_empty():
					at = here
					return steps
				open.append([at, steps])
	at = here
	return []
