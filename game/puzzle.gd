class_name Puzzle
extends Node3D
## Het veld met groepen. Schuif een groep met je vinger recht voor de poort van zijn kleur:
## is de weg ernaartoe vrij, dan lopen ze zelf naar buiten en over de rondweg naar het festival.

const NORMAL := 1.3                      # maat van een vak op 6 bij 8
const SMALL := 1.15                      # op 7 bij 9: zo past het grote veld binnen dezelfde rondweg
const WALL := .19                        # hart van de muur, vanaf de rand van het veld
const RING := Vector2(5.0, 6.35)         # hart van de rondweg, gelijk aan art/build_art.py
const PULL := 1.0                        # zo dichtbij (in vakken) zuigt een poort zijn kleur aan
const LOOK_FREE := 3.0                    # verkeerd level geopend? Zo lang mag je nog gratis weg
const CLOCK := Color("26324f")

var unit := NORMAL
var edge := Vector2.ZERO                 # halve maat van het veld
var board: Board
var rules: Rules
var done := 0
var total := 0

var _mats: Array[PeopleMat] = []
var _gates: Array[Gate] = []
var _cases := {}                         # vak -> kist met een getal
var _held := -1
var _grab := Vector2.ZERO
var _spot := Vector2.ZERO                # plek van de vastgepakte groep, in vakken
var _want := Vector2.ZERO
var _leaving: Array = []                 # [vakken die nog bezet zijn, poort, tijd tot vrij, vroegste volgende]
var _look := true                        # er is iets veranderd: kijk wie er kan gaan
var _left := 0.0
var _started := false                    # echt begonnen: stoppen kost nu een leven
var _ran := 0.0                          # zo lang loopt de klok al
var _hint: Array = []
var aiming := -1                         # hulpje dat wacht tot je een groep aantikt
var _no_until := 0.0
var _slide_after := 0.0
var frozen := 0.0                        # zo lang staat de klok nog stil
var _second := 0


func start(d: Dictionary, with_hint: bool) -> void:
	rules = Rules.new(d)
	unit = NORMAL if rules.cols == 6 else SMALL
	edge = Vector2(rules.cols, rules.rows) * unit / 2.0
	total = rules.total()
	_left = rules.time
	_build_floor()
	for g in rules.gates.size():
		var side: int = rules.gates[g][0]
		var out: Vector2i = Rules.DIRS[side]
		var gate := Gate.new()
		add_child(gate)
		gate.setup(rules.gates[g][2], rules.gate_wide[g] * unit, [.95, .8, .62, .8][side])
		gate.position = _gate_pos(g)
		gate.rotation.y = atan2(out.x, out.y)
		gate.appear(.15 + .11 * g)
		board.after(.2 + .11 * g, Sound.play.bind("pop", 1.0 + .1 * g))
		_gates.append(gate)
	for i in rules.at.size():
		var m := PeopleMat.new()
		add_child(m)
		m.setup(board, rules.kinds[i], rules.shapes[i].map(func(c: Vector2i) -> Vector3: return Vector3(c.x, 0, c.y) * unit), unit, unit / NORMAL, _world(Vector2(rules.at[i])), rules.axes[i], rules.under[i])
		_mats.append(m)
	_locks()
	if with_hint:
		_hint = rules.easy_step()


## Sloten bijwerken; geeft terug of er een openging.
func _locks() -> bool:
	var opened := false
	var gone := rules.gone()
	for g in _gates.size():
		if rules.gate_waits[g] > 0:
			_gates[g].shut(maxi(0, rules.gate_waits[g] - gone), rules.gate_wide[g] * unit)
			if rules.gate_waits[g] <= gone:
				rules.gate_waits[g] = 0
				opened = true
	for w in rules.walls.size():
		if _cases.has(rules.walls[w]):
			var left := rules.wall_waits[w] - gone
			_cases[rules.walls[w]][1].count(maxi(0, left))
			if left <= 0:
				_open_case(rules.walls[w])
				opened = true
	for i in rules.at.size():
		if rules.waits[i] > 0 and rules.at[i] != null:
			var mid := Vector2(rules.sizes[i] - Vector2i.ONE) / 2.0 * unit
			_mats[i].lock(maxi(0, rules.waits[i] - gone), Vector3(mid.x, 0, mid.y))
			if rules.waits[i] <= gone:
				rules.waits[i] = 0
				opened = true
	return opened


## Genoeg groepen weg: de kist rolt op en het vak is vrij.
func _open_case(where: Vector2i) -> void:
	var box: MeshInstance3D = _cases[where][0]
	_cases[where][1].vanish()
	_cases.erase(where)
	var tw := create_tween()
	tw.tween_property(box, "position:y", box.position.y + .7, .16).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(box, "rotation:y", PI, .3)
	tw.tween_property(box, "scale", Vector3.ONE * .001, .16)
	tw.tween_callback(box.queue_free)


func _build_floor() -> void:
	var k := MeshKit.new().use(MeshKit.Mat.FIXED, Color("2c3753"))
	k.prism(Palette.round_rect(edge.x * 2 + .3, edge.y * 2 + .3, .1), .08, .01, MeshKit.flat())
	for x in rules.cols:
		for y in rules.rows:
			k.use(MeshKit.Mat.FIXED, Color("3b4869") if (x + y) % 2 else Color("435175")).prism(
				Palette.round_rect(unit - .07, unit - .07, .18), .02, .008, MeshKit.flat(_world(Vector2(x, y)) - Vector3(0, .02, 0)))
	for n in rules.walls.size():
		var w: Vector2i = rules.walls[n]
		var box := MeshInstance3D.new()
		box.mesh = Art.mesh("case" if rules.wall_waits[n] > 0 else "planter")
		box.material_override = Art.toy()
		box.position = _world(Vector2(w))
		box.scale = Vector3.ONE * unit / NORMAL
		add_child(box)
		if rules.wall_waits[n] > 0:
			var badge := Badge.new(box.position + Vector3(0, .55, .25)).as_lock()
			badge.scale = Vector3.ONE * .8
			add_child(badge)
			badge.count(rules.wall_waits[n])
			_cases[w] = [box, badge]
	# Muur rondom, met openingen bij de poorten.
	k.use(MeshKit.Mat.FIXED, Color("6b7ba3"))
	for side in 4:
		var long := side % 2 == 0
		var cells := rules.cols if long else rules.rows
		var from := -1.0                 # -1 en cells + 1: tot en met de hoek
		var stops: Array = range(rules.gates.size()).filter(func(g: int) -> bool: return rules.gates[g][0] == side).map(func(g: int) -> Array: return [rules.gates[g][1], rules.gate_wide[g]])
		stops.sort()
		for stop: Array in stops + [[99, 0]]:
			var to := minf(stop[0], cells + 1.0)
			var a := maxf(from * unit, -WALL * 1.9)
			var b := minf(to * unit, cells * unit + WALL * 1.9)
			if b - a > .1:
				var half := cells * unit / 2
				var mid := (a + b) / 2 - half
				var across := (edge.y if long else edge.x) + WALL
				var out: Vector2i = Rules.DIRS[side]
				var at := Vector3(mid, .02, out.y * across) if long else Vector3(out.x * across, .02, mid)
				k.prism(Palette.round_rect(b - a if long else WALL * 1.8, WALL * 1.8 if long else b - a, .15), .42, .07, MeshKit.flat(at))
			from = stop[0] + stop[1]
	var m := MeshInstance3D.new()
	m.mesh = k.build()
	m.material_override = Art.toy()
	add_child(m)


func _world(p: Vector2) -> Vector3:
	return Vector3(p.x - (rules.cols - 1) / 2.0, 0, p.y - (rules.rows - 1) / 2.0) * unit + Vector3(0, .1, 0)


func _gate_pos(g: int) -> Vector3:
	var out: Vector2i = Rules.DIRS[rules.gates[g][0]]
	var mid := _world(Vector2.ONE * (rules.gates[g][1] + (rules.gate_wide[g] - 1) / 2.0))
	if out.x == 0:
		return Vector3(mid.x, 0, out.y * (edge.y + WALL))
	return Vector3(out.x * (edge.x + WALL), 0, mid.z)


func _cell_at(screen: Vector2, y: float) -> Vector2:
	var p := board.ground_at(screen, y)
	return Vector2(p.x / unit + (rules.cols - 1) / 2.0, p.y / unit + (rules.rows - 1) / 2.0)


# --- schuiven ----------------------------------------------------------------------------

func press(screen: Vector2) -> void:
	if board.teaching and aiming < 0:
		return
	# Op de mat zelf, of op iemand die erop staat.
	for y: float in [.4, 1.1]:
		var at := _cell_at(screen, y)
		var who: int = rules.grid().get(Vector2i(at.round()), -1)
		if who >= 0 and who < rules.at.size():
			if board.now < _mats[who].ready_at:
				return
			if aiming >= 0:
				_help(who)
				return
			if rules.locked(who):
				_mats[who].refuse()
				Sound.play("locked")
				Sound.buzz(20)
				return
			Sound.play("pick")
			Sound.buzz(8)
			_held = who
			_spot = Vector2(rules.at[who])
			_want = _spot
			_grab = _cell_at(screen, .4) - _spot
			_started = true
			_hint = []
			board.arrow.hide()
			_mats[who].fresh().tween_property(_mats[who], "scale", Vector3(1.0, 1.35, 1.0), .08)
			_mats[who].flash()
			for g in _gates:
				g.holding(rules.kinds[who])
			return


func move(screen: Vector2) -> void:
	if _held >= 0:
		_want = _cell_at(screen, .4) - _grab


func lift() -> void:
	if _held < 0:
		return
	var i := _held
	var cell := Vector2i(_spot.round())
	# Losgelaten vlak bij de poort van zijn kleur: die zuigt hem naar binnen.
	var to := _pull(_obstacles())
	if to.x >= 0:
		cell = to
	_drop(cell)
	Sound.play("drop")
	var tw := _mats[i].fresh().set_parallel()
	tw.tween_property(_mats[i], "position", _world(Vector2(cell)), .14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_mats[i], "scale", Vector3.ONE, .14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _drop(cell: Vector2i) -> void:
	rules.at[_held] = cell
	_held = -1
	_look = true
	for g in _gates:
		g.holding(-1)
		g.near(false)


## Alles wat bezet is voor de vastgepakte groep, ook waar nu iemand naar buiten loopt.
func _obstacles() -> Dictionary:
	var out := rules.grid(_held)
	for l: Array in _leaving:
		for p: Vector2i in l[0]:
			out[p] = 99
	return out


## Schuift in kleine stapjes, zodat een groep nooit door een andere heen kan.
func _follow(delta: float) -> void:
	var taken := _obstacles()
	var before := Vector2i(_spot.round())
	var far := (_want - _spot).limit_length(32.0 * delta)
	var steps := ceili(maxf(absf(far.x), absf(far.y)) / .08)
	var began := _spot
	for n in steps:
		var step := (_want - _spot).limit_length(.08)
		for axis: int in ([0, 1] if absf(step.x) > absf(step.y) else [1, 0]):
			if absf(step[axis]) < .0005:
				continue
			if rules.axes[_held] > 0 and axis != rules.axes[_held] - 1:
				# Alleen langs de pijl; trek je er dwars op, dan schudt hij nee.
				if absf(_want[axis] - _spot[axis]) > .7 and board.now > _no_until:
					_no_until = board.now + .9
					_mats[_held].refuse()
					Sound.play("locked")
				continue
			var next := _spot
			next[axis] += step[axis]
			if _clear(next, taken):
				_spot = next
				continue
			# Net naast een gang: help hem erin.
			var other := 1 - axis
			if rules.axes[_held] > 0:
				continue
			next[other] = roundf(next[other])
			if absf(next[other] - _spot[other]) < .42 and _clear(next, taken):
				_spot[other] = move_toward(_spot[other], next[other], .08)
	# Zit er iets tussen en kan het eromheen? Dan schuift de groep zelf de hoek om.
	if (_want - _spot).length() > .3 and _spot.distance_to(began) < .02:
		_around(32.0 * delta, taken)
	# Vingersignalen komen niet gelijk met de beelden; een klein beetje naveren maakt het vloeiend.
	_mats[_held].position = _mats[_held].position.lerp(_world(_spot), 1.0 - exp(-45.0 * delta))
	var cell := Vector2i(_spot.round())
	if cell != before:
		_look = true
		if board.now > _slide_after:
			_slide_after = board.now + .11
			Sound.play("slide", .9 + .06 * ((cell.x + cell.y) % 4))
	# Dicht genoeg bij zijn poort? Die licht op: laat maar los.
	var to := _pull(taken)
	var ready := rules.way_out(_held, to, taken) if to.x >= 0 else -1
	for g in _gates.size():
		if _gates[g].near(g == ready):
			Sound.play("tick", 1.3)
			Sound.buzz(8)


## Het vak tegen de poort waar de vastgepakte groep bij loslaten naartoe gaat, of (-1, -1).
func _pull(taken: Dictionary) -> Vector2i:
	for n in rules.gates.size():
		var g: Array = rules.gates[n]
		var room := rules.gate_wide[n]
		if g[2] != rules.kinds[_held]:
			continue
		var beside: int = g[0] % 2           # 0: poort boven of onder, dus x telt als opzij
		var ahead := 1 - beside
		var wide: int = rules.sizes[_held][beside]
		if wide > room:
			continue
		var to := Vector2i.ZERO
		to[beside] = clampi(roundi(_spot[beside]), g[1], g[1] + room - wide)
		to[ahead] = 0 if g[0] in [0, 3] else [rules.cols, rules.rows][ahead] - rules.sizes[_held][ahead]
		var off := (Vector2(to) - _spot).abs()
		if off[ahead] > PULL or off[beside] > .7 or (rules.axes[_held] > 0 and off[2 - rules.axes[_held]] > .01):
			continue
		# Niet door een ander heen: ook het vak ervoor moet vrij zijn.
		if off[ahead] > .06 and not rules.fits(_held, to - Rules.DIRS[g[0]], taken):
			continue
		if rules.way_out(_held, to, taken) >= 0:
			return to
	return Vector2i(-1, -1)


func _around(budget: float, taken: Dictionary) -> void:
	var here := Vector2i(_spot.round())
	var there := Vector2i(_want.round())
	if here == there or not rules.fits(_held, here, taken):
		return
	var way := rules.route(_held, here, there, taken)
	# Alleen een klein ommetje; ver om lopen voelt alsof hij er zelf vandoor gaat.
	if way.size() < 2 or way.size() - 1 > absi(here.x - there.x) + absi(here.y - there.y) + 4:
		return
	var to := Vector2(way[1])
	var along: int = 0 if way[1].y == here.y else 1
	for axis: int in [1 - along, along]:
		while budget > .0001 and absf(to[axis] - _spot[axis]) > .0005:
			var next := _spot
			next[axis] = move_toward(next[axis], to[axis], minf(.08, budget))
			if not _clear(next, taken):
				return
			budget -= absf(next[axis] - _spot[axis])
			_spot = next


func _clear(p: Vector2, taken: Dictionary) -> bool:
	for x: float in [floorf(p.x + .06), ceilf(p.x - .06)]:
		for y: float in [floorf(p.y + .06), ceilf(p.y - .06)]:
			if not rules.fits(_held, Vector2i(Vector2(x, y)), taken):
				return false
	return true


# --- naar buiten -------------------------------------------------------------------------

## Laat iedereen gaan die recht voor zijn poort staat met een vrije weg.
func _let_go() -> void:
	_look = false
	var taken := rules.grid(_held)
	if _held >= 0:
		for c: Vector2i in rules.shapes[_held]:
			for x: float in [floorf(_spot.x + .06), ceilf(_spot.x - .06)]:
				for y: float in [floorf(_spot.y + .06), ceilf(_spot.y - .06)]:
					taken[c + Vector2i(Vector2(x, y))] = _held
	for i in rules.at.size():
		if i == _held or board.now < _mats[i].ready_at or rules.at[i] == null or rules.locked(i):
			continue
		var g := rules.way_out(i, rules.at[i], taken)
		if g < 0:
			continue
		var cells := rules.lane(i, rules.at[i], rules.gates[g][0])
		# Loopt er al iemand? Door dezelfde poort sluit je achteraan, kruisen doe je niet.
		var wait := _leaving.any(func(l: Array) -> bool:
			return board.now < l[3] if l[1] == g else cells.keys().any(func(p: Vector2i) -> bool: return l[0].has(p)))
		if wait:
			_look = true
			continue
		_go(i, g, cells)


func _go(i: int, g: int, cells: Dictionary) -> void:
	var side: int = rules.gates[g][0]
	var dir := Vector2(Rules.DIRS[side])
	var m := _mats[i]
	# Voorste eerst: gerekend naar de poort toe.
	var order := range(m.people.size())
	var ahead := func(n: int) -> float: return Vector2(m.people[n].pos.x, m.people[n].pos.z).dot(dir)
	order.sort_custom(func(a: int, b: int) -> bool: return ahead.call(a) > ahead.call(b) + .01)
	var first: float = ahead.call(order[0])
	var far := 0.0
	var here := Vector2i(rules.at[i])
	var shift := _world(Vector2(here)) - m.position     # hij schuift nog het laatste stukje aan
	shift.y = 0.0
	first += Vector2(shift.x, shift.z).dot(dir)
	rules.take(i)
	for n: int in order:
		var p := m.people[n]
		var gap: float = first - ahead.call(n) - Vector2(shift.x, shift.z).dot(dir)
		far = maxf(far, gap)
		var path := _route(p.pos + shift, side)
		p.want_yaw = atan2(dir.x, dir.y)
		p.bump(4.0)
		board.after(.03 + gap * .03, func() -> void:
			board.to_show(p, path)
			p.speed = 9.0)
	var to_edge := (edge.y if side % 2 == 0 else edge.x) - first
	var passes := .25 + to_edge / 9.0
	# Een tikje voor iedereen die door de poort gaat, ook als er twee naast elkaar lopen.
	for n in order.size():
		var behind: float = first - ahead.call(order[n]) - Vector2(shift.x, shift.z).dot(dir)
		board.after(maxf(passes + behind * (.03 + 1.0 / 9.0), passes + n * .07), func() -> void:
			Sound.buzz(12)
			Sound.play("pop", 1.0 + .07 * n))
	_leaving.append([cells, g, board.now + passes + far / 9.0, board.now + .2 + far / 9.0])
	board.after(passes, func() -> void:
		_gates[g].nudge()
		board.confetti.burst(_gate_pos(g) + Vector3(0, 1.3, 0)))
	_gone(i, here, side)


## Voor elke groep die weg is, lopend of opgetild.
func _gone(i: int, here: Vector2i, side := -1) -> void:
	_hint = []
	if rules.at[i] == null and side >= 0:
		var out := Vector3(Rules.DIRS[side].x, 0, Rules.DIRS[side].y)
		_mats[i].suck(_world(Vector2(here)), out, unit * (.5 + (rules.sizes[i][1 - side % 2] - 1 if side in [1, 2] else 0)))
	elif rules.at[i] == null:
		_mats[i].leave()
	else:
		_mats[i].peel(_world(Vector2(here)), rules.kinds[i])
		_look = true
		board.after(.8, func() -> void: _look = true)
	# Elke volgende groep klinkt een toon hoger.
	Sound.play("go", pow(2.0, [0, 2, 4, 7, 9][done % 5] / 12.0) * (.75 if done % 10 < 5 else 1.0))
	Sound.play("steps", 1.0 + .08 * (done % 3))
	if side < 0:
		Sound.buzz(35)
	if _locks():
		_look = true
		board.after(.25, func() -> void:
			Sound.play("unlock")
			Sound.buzz(25))
	done += 1
	board.report()
	if done == total:
		board.win()


# --- hulpjes -----------------------------------------------------------------------------

func freeze() -> void:
	frozen = Wallet.PAUSE_TIME
	_started = true
	Sound.play("unlock", .8)
	Sound.buzz(20)


## Kies een groep: iedereen veert op. -1 = toch niet.
func aim(kind: int) -> void:
	lift()
	aiming = kind
	_hint = []
	board.arrow.hide()
	if kind >= 0:
		_started = true


func _help(who: int) -> void:
	var kind := aiming
	aiming = -1
	board.arrow.hide()
	board.helped.emit(kind)
	_send(kind, who)


func _send(kind: int, who: int) -> void:
	var all: Array = [who]
	if kind == Wallet.ARTIST:
		all = range(rules.at.size()).filter(func(i: int) -> bool: return rules.at[i] != null and rules.kinds[i] == rules.kinds[who])
	for n in all.size():
		_surf(all[n], .12 * n)
	_look = true


## Startvoordeel: meer tijd.
func more_time(seconds: float) -> void:
	_left += seconds
	Sound.play("unlock")


## Startvoordeel: de lastigste groep is meteen weg.
func head_start() -> void:
	if not board.accept_input or done == total:
		return
	var best := -1
	var most := -1
	for i in rules.at.size():
		if rules.at[i] == null or i == _held or board.now < _mats[i].ready_at:
			continue
		var worth: int = rules.shapes[i].size() + (10 if rules.locked(i) else 0)
		if worth > most:
			most = worth
			best = i
	if best >= 0:
		lift()
		_send(Wallet.SURF, best)


## Crowdsurfen: over iedereen heen naar de dichtstbijzijnde poort van hun kleur.
func _surf(i: int, wait: float) -> void:
	var m := _mats[i]
	var mid := m.people[0].pos
	var g := -1
	for k in rules.gates.size():
		if rules.gates[k][2] == rules.kinds[i] and (g < 0 or mid.distance_to(_gate_pos(k)) < mid.distance_to(_gate_pos(g))):
			g = k
	var side: int = rules.gates[g][0]
	var here := Vector2i(rules.at[i])
	rules.take(i)
	rules.waits[i] = 0
	m.lock(0)
	for n in m.people.size():
		var p := m.people[n]
		# Twee aan twee door de poort.
		var beside := (0.0 if rules.gate_wide[g] == 1 else .45 if n % 2 else -.45) * (Vector3.RIGHT if side % 2 == 0 else Vector3.BACK)
		var path := _route(_gate_pos(g) + beside, side)
		path[1].y = 2.3
		path.insert(1, p.pos + Vector3(0, 2.3, 0))
		p.want_cheer = 1.0
		p.bump(6.0)
		board.after(wait + .1 + n * .06, func() -> void: board.to_show(p, path))
	board.after(wait + .75, func() -> void:
		_gates[g].nudge()
		board.confetti.burst(_gate_pos(g) + Vector3(0, 2.0, 0)))
	_gone(i, here)


## Toegift nadat de tijd om was.
func extra_time() -> void:
	_left = Wallet.EXTRA_TIME
	_look = true


## Pad van iemands plek: recht door de poort, over de rondweg, en de weg naar het festival in.
func _route(from: Vector3, side: int) -> PackedVector3Array:
	var y := Art.GROUND_Y
	# Twee stroken: wie links en rechts loopt, blijft uit elkaar.
	var lane := -.3 if fposmod((from.x if side % 2 == 0 else from.z) / unit + .01, 2.0) < 1.0 else .3
	var way := PackedVector3Array([from])
	var half := signf(from.x) if absf(from.x) > .05 else 1.0
	match side:
		0:
			half = signf(from.x)
			way.append(Vector3(from.x, y, -edge.y))
			if absf(from.x) > 1.0:
				way.append(Vector3(from.x, y, -RING.y - lane))
		1, 3:
			half = 1.0 if side == 1 else -1.0
			way.append(Vector3(half * edge.x, y, from.z))
			way.append(Vector3(half * (RING.x + lane), y, from.z))
			way.append(Vector3(half * (RING.x + lane), y, -RING.y - lane))
		2:
			way.append(Vector3(from.x, y, edge.y))
			way.append(Vector3(from.x, y, RING.y + lane))
			way.append(Vector3(half * (RING.x + lane), y, RING.y + lane))
			way.append(Vector3(half * (RING.x + lane), y, -RING.y - lane))
	if way.size() > 2:
		way.append(Vector3(half * (.45 + lane * .6), y, -RING.y - lane))
	way.append(Vector3(half * (.45 + lane * .6), y, -9.5))
	return way


# --- verloop -----------------------------------------------------------------------------

func _tick_sound() -> void:
	var s := ceili(_left)
	if s < 10 and s > 0 and _second != s:
		Sound.play("tick", 1.0 if s % 2 else .84)
	_second = s


func clock_text() -> String:
	var s := ceili(_left)
	return "%d:%02d" % [s / 60, s % 60]


func clock_color() -> Color:
	if frozen > 0.0:
		return Color("2684c9")
	return CLOCK.lerp(Palette.DANGER, .5 + .5 * sin(board.now * 8.0)) if _left < 10.0 else CLOCK


func tick(delta: float) -> void:
	if _held >= 0 and board.accept_input:
		board.stay_busy(.6)             # vinger erop: altijd op volle snelheid
		_follow(delta)
	for l: Array in _leaving.duplicate():
		if board.now >= l[2]:
			_leaving.erase(l)
			_look = true
	if _look and board.accept_input:
		_let_go()
	for i in _mats.size():
		if rules.at[i] != null and i != _held:
			_mats[i].float_up(1.0 if aiming >= 0 else 0.0, delta, board.now + i * .4)
		_mats[i].carry()
	if aiming >= 0:
		board.stay_busy(.1)
		if board.teaching:
			for i in _mats.size():
				if rules.at[i] != null:
					board.point_at(_world(Vector2(rules.at[i]) + Vector2(rules.sizes[i] - Vector2i.ONE) / 2.0))
					break
	for g in _gates:
		g.tick(delta, board.now)
	# De klok loopt meteen; alleen een uitleg of een open venster houdt hem tegen.
	if board.accept_input and not board.paused and not board.teaching and done < total:
		_ran += delta
		if _ran > LOOK_FREE:
			_started = true
		if frozen > 0.0:
			frozen = maxf(0.0, frozen - delta)
			if frozen == 0.0:
				Sound.play("tick")
		else:
			_left = maxf(0.0, _left - delta)
			_tick_sound()
		if _left == 0.0:
			lift()
			board.lose()
	if not _hint.is_empty() and board.now > 1.0 and board.accept_input:
		var i: int = _hint[0]
		var mid := Vector2(rules.sizes[i] - Vector2i.ONE) / 2.0
		var from := _world(Vector2(rules.at[i]) + mid)
		board.point_at(from, _world(Vector2(_hint[1]) + mid) - from)
