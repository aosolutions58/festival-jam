class_name LevelData
extends RefCounted
## Eén level, gelezen uit levels/level_NNN.json.
##
## Formaat:
##   spots    aantal plekken op het plein voor open vakken
##   queue    de rij bezoekers, één letter per persoon (voorste eerst)
##   columns  per kolom een stapel vakken, voorste eerst; "R4" = rood, 4 plekken

const LETTERS := "RBYGPK"  # rood, blauw, geel, groen, paars, roze

var id := 0
var spots := 3
var queue := PackedInt32Array()
var columns: Array = []  # Array[Array[Vector2i(kleur, plekken)]]


static func path_for(level_id: int) -> String:
	return "res://levels/level_%03d.json" % level_id


static func load_level(level_id: int) -> LevelData:
	var text := FileAccess.get_file_as_string(path_for(level_id))
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return null
	return from_dict(parsed)


static func count_levels() -> int:
	var n := 0
	while FileAccess.file_exists(path_for(n + 1)):
		n += 1
	return n


static func from_dict(d: Dictionary) -> LevelData:
	var out := LevelData.new()
	out.id = int(d.get("id", 0))
	out.spots = int(d.get("spots", 0))
	for ch in str(d.get("queue", "")):
		out.queue.append(LETTERS.find(ch))
	for col: Array in d.get("columns", []):
		var stack: Array = []
		for z: String in col:
			stack.append(Vector2i(LETTERS.find(z[0]), int(z.substr(1))))
		out.columns.append(stack)
	return out


func to_dict() -> Dictionary:
	var q := ""
	for k in queue:
		q += LETTERS[k]
	var cols: Array = []
	for stack: Array in columns:
		var c: Array = []
		for z: Vector2i in stack:
			c.append("%s%d" % [LETTERS[z.x], z.y])
		cols.append(c)
	return {"id": id, "spots": spots, "queue": q, "columns": cols}


## Controleert de structuur. Lege tekst = in orde.
func validate() -> String:
	if spots < 1 or spots > 4:
		return "spots moet 1 t/m 4 zijn"
	if columns.is_empty() or columns.size() > 4:
		return "1 t/m 4 kolommen nodig"
	var need := {}
	for stack: Array in columns:
		if stack.is_empty():
			return "lege kolom"
		for z: Vector2i in stack:
			if z.x < 0:
				return "onbekende kleur in een vak"
			if z.y < 3 or z.y > 6:
				return "een vak heeft 3 t/m 6 plekken"
			need[z.x] = need.get(z.x, 0) + z.y
	for k in queue:
		if k < 0:
			return "onbekende kleur in de rij"
		need[k] = need.get(k, 0) - 1
	for k: int in need:
		if need[k] != 0:
			return "kleur %s: aantal bezoekers en plekken verschilt" % LETTERS[k]
	return ""
