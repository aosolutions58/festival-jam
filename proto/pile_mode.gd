class_name PileMode
extends Node3D
## Proef 1. De rij wacht voor drie poorten; kaarten liggen door elkaar op een stapel.

const GATE_Z := -8.7
const TURN := -84.0                      # kaarten liggen bijna plat

var board: TrialBoard
var rules: PileRules
var done := 0
var total := 0

var _cards: Array[ZoneView] = []
var _gates: Array[Gate] = []
var _at_gate: Array = [null, null, null] # nummer van de kaart per poort
var _places: Array = [0, 0, 0]           # plekken die nog niet beloofd zijn
var _gone := {}
var _next := 0.0
var _touched := false


func start(d: Dictionary) -> void:
	rules = PileRules.new(d)
	total = rules.queue.size()
	board.bed(self, Vector3(0, 0, -4.6), Vector2(10.4, 11.4), Color("b9b5ea"))
	board.bed(self, Vector3(0, 0, 6.0), Vector2(10.4, 9.0), Color("7e68cf"), Color("4b3a86"))
	for i in 3:
		var g := Gate.new()
		g.position = Vector3((i - 1) * 3.2, .05, GATE_Z)
		add_child(g)
		_gates.append(g)
	for i in rules.cards.size():
		var c: Dictionary = rules.cards[i]
		var v := ZoneView.new()
		add_child(v)
		v.setup(Vector2i(c.kind, c.size))
		_cards.append(v)
		v.queue_at(_home(i), PileRules.SIZE, 0 if rules.is_free(i, _gone) else 9, .03 * i, true)
	board.crowd.build_path(Vector3(0, 0, -6.2), 4.5, 2.1, 3)
	board.crowd.fill(rules.queue, 3)


func _home(i: int) -> Transform3D:
	var c: Dictionary = rules.cards[i]
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(TURN)) * Basis(Vector3.BACK, deg_to_rad(c.turn)), Vector3(c.x, .25 + c.layer * .42 + i * .012, c.z))


func press(screen: Vector2) -> void:
	var hit := -1
	for i in rules.cards.size():
		if not _gone.has(i) and (hit < 0 or rules.cards[i].layer >= rules.cards[hit].layer) \
				and Geometry2D.is_point_in_polygon(board.ground_at(screen, _home(i).origin.y), PileRules.outline(rules.cards[i])):
			hit = i
	if hit >= 0:
		choose(hit)


func choose(i: int) -> bool:
	_touched = true
	board.arrow.hide()
	var spot := _at_gate.find(null)
	if not rules.is_free(i, _gone) or spot < 0:
		var v := _cards[i]
		var tw := create_tween()
		for angle: float in [.08, -.08, .05, 0.0]:
			tw.tween_property(v, "rotation:z", deg_to_rad(rules.cards[i].turn) + angle, .05).set_trans(Tween.TRANS_SINE)
		return false
	_gone[i] = true
	_at_gate[spot] = i
	_places[spot] = rules.cards[i].size
	_cards[i].fly_to(_gates[spot])
	_cards[i].left.connect(func() -> void: _at_gate[spot] = null)
	for n in _cards.size():
		if not _gone.has(n) and rules.above[n].has(i) and rules.is_free(n, _gone):
			_cards[n].queue_at(_home(n), PileRules.SIZE, 0, .05)
	return true


func move(_screen: Vector2) -> void:
	pass


func lift() -> void:
	pass


func tick(_delta: float) -> void:
	var crowd := board.crowd
	if crowd.head < total and board.now > _next and crowd.people[crowd.head].s < 1.4:
		for g in 3:
			if _at_gate[g] != null and _places[g] > 0 and _cards[_at_gate[g]].ready_for_people and _cards[_at_gate[g]].kind == rules.queue[crowd.head]:
				_places[g] -= 1
				_send(crowd.take_head(), g, _cards[_at_gate[g]])
				_next = board.now + .1
				break
	var closed := _at_gate.find(null) < 0
	for g in 3:
		_gates[g].set_warn((.55 + .35 * sin(board.now * 7.0)) if _at_gate.count(null) == 1 and _at_gate[g] == null and board.accept_input else 0.0)
	if closed and board.accept_input and crowd.head < total and range(3).all(func(g: int) -> bool:
			return _places[g] > 0 and _cards[_at_gate[g]].ready_for_people and _cards[_at_gate[g]].kind != rules.queue[crowd.head]):
		for g in 3:
			_cards[_at_gate[g]].refuse()
		board.lose()
	if not _touched and board.now > 1.0 and board.accept_input:
		board.point_at(_home(12).origin)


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
