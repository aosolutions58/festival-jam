class_name LoopRules
extends RefCounted
## Regels van het polonaise-rondje, zonder beeld. Een plaatje van mensen, kolommen met beren
## [kleur, aantal]. Een beer loopt één rondje met de klok mee en neemt langs elke rij en kolom
## de buitenste persoon mee als die zijn kleur heeft.

const SPOTS := 2
const PICTURE_W := 5.9          # breedte van het plaatje in beeld
const START_X := -1.0           # hier begint en eindigt het rondje, aan de bovenkant

var id := 0
var width := 0
var height := 0
var cells := PackedInt32Array()          # -1 = leeg
var columns: Array = []                  # per kolom een rij Vector2i(kleur, aantal)


static func load_level(number: int) -> LoopRules:
	return from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://proto/levels/p%d.json" % number)))


static func from_dict(d: Dictionary) -> LoopRules:
	var out := LoopRules.new()
	out.id = int(d.id)
	out.height = d.picture.size()
	out.width = String(d.picture[0]).length()
	for row: String in d.picture:
		for ch in row:
			out.cells.append("RBYGPK".find(ch))
	for col: Array in d.columns:
		var list: Array = []
		for text: String in col:
			list.append(Vector2i("RBYGPK".find(text[0]), text.substr(1).to_int()))
		out.columns.append(list)
	return out


func column_x(n: int) -> float:
	return (n - (width - 1) / 2.0) * PICTURE_W / width


func first_column() -> int:
	var n := 0
	while column_x(n) < START_X + .05:
		n += 1
	return n


## Volgorde waarin een beer langs de lijnen komt: [zijde, nummer].
## Zijde 0 = boven, 1 = rechts, 2 = onder, 3 = links. Start boven, bij de eerste kolom na START_X.
func lines() -> Array:
	var out: Array = []
	var first := first_column()
	for x in range(first, width): out.append([0, x])
	for y in height: out.append([1, y])
	for x in range(width - 1, -1, -1): out.append([2, x])
	for y in range(height - 1, -1, -1): out.append([3, y])
	for x in first: out.append([0, x])
	return out


## De buitenste persoon op een lijn, of -1.
func outer(on: PackedInt32Array, side: int, n: int) -> int:
	var size := height if side % 2 == 0 else width
	for i in size:
		var cell := 0
		match side:
			0: cell = i * width + n
			1: cell = n * width + width - 1 - i
			2: cell = (height - 1 - i) * width + n
			3: cell = n * width + i
		if on[cell] >= 0:
			return cell
	return -1


## Wie een beer in één rondje meeneemt: [[nummer van de lijn, vakje], ...].
func plan(on: PackedInt32Array, bear: Vector2i, order: Array) -> Array:
	var out: Array = []
	var rest := on.duplicate()
	for i in order.size():
		if out.size() == bear.y:
			break
		var cell := outer(rest, order[i][0], order[i][1])
		if cell >= 0 and rest[cell] == bear.x:
			rest[cell] = -1
			out.append([i, cell])
	return out


## Eén rondje. Past `on` aan en geeft terug hoeveel er over is.
func lap(on: PackedInt32Array, bear: Vector2i, order: Array) -> int:
	var list := plan(on, bear, order)
	for take: Array in list:
		on[take[1]] = -1
	return bear.y - list.size()


func validate() -> String:
	var need := {}
	for c in cells:
		if c >= 0:
			need[c] = need.get(c, 0) + 1
	for col: Array in columns:
		for b: Vector2i in col:
			need[b.x] = need.get(b.x, 0) - b.y
	for k: int in need:
		if need[k] != 0:
			return "kleur %d klopt niet: verschil %d" % [k, need[k]]
	return ""
