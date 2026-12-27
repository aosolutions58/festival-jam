class_name PileMode
extends Node3D
## Proef 1 en 3. De rij wacht voor de poorten; pak kaarten waar niets op ligt.
## Level 1: open stapel. Level 3: piramide, bedekte kaarten draaien pas om als ze vrij zijn.
## De vierde poort zit op slot; daar komt later een filmpje.

const GATE_Z := -8.7
const TURN := -84.0                      # kaarten liggen bijna plat
const EXTRA := 3

var board: TrialBoard
var rules: PileRules
var done := 0
var total := 0

var _cards: Array[ZoneView] = []
var _backs := {}                         # achterkant per omgekeerde kaart
var _gates: Array[Gate] = []
var _at_gate: Array = [null, null, null, null]   # nummer van de kaart per poort
var _places: Array = [0, 0, 0, 0]        # plekken die nog niet beloofd zijn
var _open := 3                           # poorten die mee doen
var _lock := MeshInstance3D.new()
var _gone := {}
var _next := 0.0
var _touched := false
var _stuck := false


func start(d: Dictionary) -> void:
	rules = PileRules.new(d)
	total = rules.queue.size()
	board.bed(self, Vector3(0, 0, -4.6), Vector2(10.4, 11.4), Color("b9b5ea"))
	board.bed(self, Vector3(0, 0, 6.0), Vector2(10.4, 9.0), Color("7e68cf"), Color("4b3a86"))
	for i in 4:
		var g := Gate.new()
		g.base = .82
		g.position = Vector3((i - 1.5) * 2.5, .05, GATE_Z)
		add_child(g)
		_gates.append(g)
	var tri := PackedVector2Array([Vector2(-.17, -.27), Vector2(.3, 0), Vector2(-.17, .27)])
	_lock.mesh = MeshKit.new().use(MeshKit.Mat.FIXED, Palette.GOOD).prism(Palette.round_rect(1.3, 1.3, .64), .2, .06) \
		.use(MeshKit.Mat.FIXED, Color.WHITE).prism(tri, .28, .03).build()
	_lock.material_override = Art.toy()
	_lock.position = _gates[EXTRA].position + Vector3(0, 1.5, .5)
	_lock.rotation.x = -deg_to_rad(TrialBoard.PITCH)
	add_child(_lock)
	for i in rules.cards.size():
		var c: Dictionary = rules.cards[i]
		var v := ZoneView.new()
		add_child(v)
		v.setup(Vector2i(c.kind, c.size))
		_cards.append(v)
		var free := rules.is_free(i, _gone)
		if not free and rules.hidden:
			_backs[i] = _back(v)
		elif not free:
			v.shade(true)
		v.queue_at(_home(i), _size(i), 0, .03 * i, true)
	board.crowd.build_path(Vector3(0, 0, -6.2), 4.5, 2.1, 3)
	board.crowd.fill(rules.queue, 3)


func _back(card: ZoneView) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = ZoneView.cached("card_back", func() -> Mesh: return MeshKit.new().use(MeshKit.Mat.FIXED, Palette.CREAM).prism(
		Palette.round_rect(2.36, 1.6, .22), .2, .05).use(MeshKit.Mat.FIXED, Color("5a46a8")).prism(Palette.round_rect(2.1, 1.34, .16), .22, .02) \
		.use(MeshKit.Mat.FIXED, Color("ffc21c")).prism(Transform2D().scaled(Vector2.ONE * .42) * Palette.shape(2), .27, .04).build())
	m.material_override = Art.toy()
	card.add_child(m)
	return m


## Vrije kaarten liggen iets hoger en zijn groter.
func _size(i: int) -> float:
	return rules.size * (1.05 if rules.is_free(i, _gone) else 1.0)


func _home(i: int) -> Transform3D:
	var c: Dictionary = rules.cards[i]
	var up: float = .25 + c.layer * .42 + i * .012 + (.12 if rules.is_free(i, _gone) else 0.0)
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(TURN)) * Basis(Vector3.BACK, deg_to_rad(c.turn)), Vector3(c.x, up, c.z))


func press(screen: Vector2) -> void:
	if _open == EXTRA and board.ground_at(screen, 1.5).distance_to(Vector2(_lock.position.x, _lock.position.z)) < 1.5:
		open_extra()
		return
	var hit := -1
	for i in rules.cards.size():
		if not _gone.has(i) and (hit < 0 or rules.cards[i].layer >= rules.cards[hit].layer) \
				and Geometry2D.is_point_in_polygon(board.ground_at(screen, _home(i).origin.y), PileRules.outline(rules.cards[i])):
			hit = i
	if hit >= 0:
		choose(hit)


func open_extra() -> void:
	_open = 4
	_stuck = false
	board.arrow.hide()
	board.confetti.burst(_lock.position)
	var tw := create_tween()
	tw.tween_property(_lock, "scale", Vector3.ONE * 1.3, .08)
	tw.tween_property(_lock, "scale", Vector3.ONE * .001, .16)
	tw.tween_callback(_lock.hide)
	_gates[EXTRA].nudge()


func free_gate() -> int:
	var g := _at_gate.find(null)
	return g if g < _open else -1


func choose(i: int) -> bool:
	var spot := free_gate()
	if not rules.is_free(i, _gone) or spot < 0:
		# Laat zien wat ervoor ligt.
		for n: int in ([i] + rules.above[i] if spot >= 0 else [i]):
			if not _gone.has(n):
				_shake(n)
		return false
	_touched = true
	board.arrow.hide()
	_gone[i] = true
	_at_gate[spot] = i
	_places[spot] = rules.cards[i].size
	if _backs.has(i):
		_backs[i].hide()
	_cards[i].fly_to(_gates[spot])
	_cards[i].left.connect(func() -> void: _at_gate[spot] = null)
	for n in _cards.size():
		if not _gone.has(n) and rules.above[n].has(i) and rules.is_free(n, _gone):
			_reveal(n)
	return true


func _shake(i: int) -> void:
	var tw := create_tween()
	for angle: float in [.08, -.08, .05, 0.0]:
		tw.tween_property(_cards[i], "rotation:z", deg_to_rad(rules.cards[i].turn) + angle, .05).set_trans(Tween.TRANS_SINE)


func _reveal(i: int) -> void:
	var v := _cards[i]
	if not _backs.has(i):
		v.shade(false)
		v.queue_at(_home(i), _size(i), 0, .05)
		return
	# Omdraaien: smal worden, achterkant weg, weer breed.
	var tw := v._fresh_tween()
	tw.tween_interval(.06)
	tw.tween_property(v, "scale:x", .02, .1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_backs[i].hide()
		v.queue_at(_home(i), _size(i), 0))


func move(_screen: Vector2) -> void:
	pass


func lift() -> void:
	pass


func _busy(g: int) -> bool:
	return _at_gate[g] != null and _places[g] > 0 and _cards[_at_gate[g]].ready_for_people


func tick(_delta: float) -> void:
	var crowd := board.crowd
	if crowd.head < total and board.now > _next and crowd.people[crowd.head].s < 1.4:
		for g in 4:
			if _busy(g) and _cards[_at_gate[g]].kind == rules.queue[crowd.head]:
				_places[g] -= 1
				_send(crowd.take_head(), g, _cards[_at_gate[g]])
				_next = board.now + .1
				break
	var empty := _at_gate.slice(0, _open).count(null)
	for g in _open:
		_gates[g].set_warn((.55 + .35 * sin(board.now * 7.0)) if empty == 1 and _at_gate[g] == null and board.accept_input else 0.0)
	if board.accept_input and not _stuck and crowd.head < total and range(_open).all(func(g: int) -> bool:
			return _busy(g) and _cards[_at_gate[g]].kind != rules.queue[crowd.head]):
		_stuck = true
		for g in _open:
			_cards[_at_gate[g]].refuse()
		if _open == 4:
			board.lose()
	if _open == EXTRA:
		# Vast? Dan roept de extra poort om aandacht.
		_lock.scale = Vector3.ONE * (1.15 + .15 * sin(board.now * 9.0) if _stuck else 1.0)
		if _stuck and board.accept_input:
			board.point_at(_lock.position + Vector3(0, .2, 0))
	if not _touched and board.now > 1.0 and board.accept_input:
		for i in _cards.size():
			if rules.is_free(i, _gone) and rules.cards[i].kind == rules.queue[0]:
				board.point_at(_home(i).origin)
				break


func _send(p: Person, g: int, card: ZoneView) -> void:
	var x := _gates[g].position.x
	p.travel(Vector3(x, 0, -6.6), Vector3(x, 0, -7.4), Vector3(x, Art.GROUND_Y, GATE_Z), 0.0, 13.0, 0.0, 0.0, func() -> void:
		card.pass_one()
		done += 1
		board.report()
		board.to_show(p, Vector3(x, 0, -11.5))
		if card.is_full():
			card.finish()
		if done == total:
			board.win())
