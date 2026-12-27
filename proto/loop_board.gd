class_name LoopBoard
extends Node3D
## Proef: polonaise-rondje. Tik op een beer: wie meegaat steekt meteen de armen op, de rest
## staat stil. De beer loopt een rondje om het plaatje en haalt ze op. Niet vol? Dan wacht hij op een plek. Geen plek meer = verloren.

signal finished(won: bool)
signal progress(done: int, total: int)

# Maten gelijk aan LOOP en SHOW_Z in art/build_art.py.
const CENTER_Z := -5.6
const TRACK := Vector2(8.1, 10.2)
const CORNER := 1.4
const SHOW_Z := -35.0
const SPOT_Z := 2.15
const SPEED := 9.5
const GAP := .74                 # afstand tussen mensen in de polonaise
const STEP := .05
const TRAY := 5.6
const VISIBLE_DEPTH := 2
const MAX_ON_TRACK := 3
const EXTRA := LoopRules.SPOTS   # nummer van de plek achter het filmpje

var rules: LoopRules
var cells := PackedInt32Array()     # wie nog niet aan een beer beloofd is
var crowd := Crowd.new()
var camera := Camera3D.new()
var now := 0.0
var accept_input := false
var waiting: Array = []          # per plek een beer of null
var congas: Array = []           # {bear, s, members, plan, cap}, voorste eerst

var _path := PackedVector3Array()
var _lap := 0.0                  # lengte van een rondje
var _exit := 0.0                 # hier verlaat de polonaise het beeld
var _order: Array = []
var _line_at := PackedFloat32Array()
var _people: Array = []          # per vakje de persoon
var _stacks: Array = []
var _more: Array[Label3D] = []
var _bears := Node3D.new()
var _spot_mats: Array[ShaderMaterial] = []
var _extra_sign := Node3D.new()
var _extra_open := false
var _tray := MeshInstance3D.new()
var _stage := ShowStage.new()
var _confetti := Confetti.new()
var _arrow := MeshInstance3D.new()
var _timeline: Array = []
var _picked := 0
var _total := 0
var _over := false
var _showing := false
var _shown := 0                  # beren die al bij het podium zijn
var _warn := 0.0
var _last_tap := 0.0
var _hint := -1
var _view := Vector2(11, 20)
var _tray_dist := 30.0
var _play_z := 0.0
var _show_cam_z := 0.0
var _warm := 8


func _ready() -> void:
	camera.fov = 14.0
	camera.near = 20.0
	camera.far = 160.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(camera)
	_build_path()
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	ground.mesh = plane
	ground.position.z = -15.0
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://game/ground.gdshader")
	gm.set_shader_parameter("picture", preload("res://game/art/loop_ground.png"))
	gm.set_shader_parameter("area", Vector2(14, 52))
	ground.material_override = gm
	add_child(ground)
	var decor := MeshInstance3D.new()
	decor.mesh = Art.mesh("loop_decor")
	decor.material_override = Art.toy()
	(decor.material_override as ShaderMaterial).set_shader_parameter("glow", .8)
	add_child(decor)
	add_child(_stage)
	add_child(_confetti)
	for i in LoopRules.SPOTS + 1:
		_add_spot(i)
	_tray.material_override = Art.toy()
	add_child(_tray)
	add_child(_bears)
	crowd.low_detail = true
	add_child(crowd)
	_arrow.mesh = MeshKit.arrow()
	_arrow.material_override = Art.toy()
	_arrow.hide()
	add_child(_arrow)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	# Onder het laadscherm alles één keer tekenen, zodat later niets hapert.
	_stage.position = Vector3(0, 0, CENTER_Z)
	_stage.set_energy(1.0)
	_stage._energy = 1.0
	_confetti.burst(Vector3(0, 1, CENTER_Z))


# --- vorm van de baan --------------------------------------------------------------------

func _build_path() -> void:
	var raw := PackedVector3Array()
	var hx := TRACK.x / 2.0
	var hz := TRACK.y / 2.0
	raw.append(Vector3(LoopRules.START_X, 0, CENTER_Z - hz))
	for c: Array in [[1, -1, -PI / 2], [1, 1, 0.0], [-1, 1, PI / 2], [-1, -1, PI]]:
		for i in 13:
			var a: float = c[2] + PI / 2 * i / 12.0
			raw.append(Vector3(c[0] * (hx - CORNER) + cos(a) * CORNER, 0, CENTER_Z + c[1] * (hz - CORNER) + sin(a) * CORNER))
	raw.append(raw[0])
	_lap = _resample(raw)
	# Afslag naar het podium.
	raw = PackedVector3Array()
	for i in range(1, 13):
		var a := PI / 2 * i / 12.0
		raw.append(Vector3(LoopRules.START_X + sin(a), 0, CENTER_Z - hz - 1.0 + cos(a)))
	raw.append(Vector3(0, 0, -17.5))
	raw.insert(0, _path[_path.size() - 1])
	_exit = _resample(raw)


func _resample(raw: PackedVector3Array) -> float:
	if _path.is_empty():
		_path.append(raw[0])
	for i in range(1, raw.size()):
		var from := _path[_path.size() - 1]
		var n := int(from.distance_to(raw[i]) / STEP)
		var dir := (raw[i] - from).normalized()
		for k in range(1, n + 1):
			_path.append(from + dir * STEP * k)
	return (_path.size() - 1) * STEP


func _at_path(s: float) -> Vector3:
	if s < 0.0:
		s += _lap
	var f := clampf(s / STEP, 0.0, _path.size() - 1.001)
	var i := int(f)
	return _path[i].lerp(_path[i + 1], f - i) + Vector3(0, Art.GROUND_Y, 0)


func _yaw_path(s: float) -> float:
	var d := _at_path(s + .3) - _at_path(s - .1) if s > .1 else _at_path(s + .3) - _at_path(s)
	return atan2(d.x, d.z)


func _cell_pos(x: int, y: int) -> Vector3:
	var dx := LoopRules.PICTURE_W / rules.width
	var dz := minf(7.7 / rules.height, dx * 1.25)
	return Vector3(rules.column_x(x), Art.GROUND_Y, CENTER_Z + .2 + (y - (rules.height - 1) / 2.0) * dz)


## Waar op de baan komt een beer langs elke rij en kolom?
func _find_lines() -> void:
	_order = rules.lines()
	_line_at.clear()
	var first := rules.first_column()
	var n := int(_lap / STEP)
	for line: Array in _order:
		var side: int = line[0]
		var at := _cell_pos(line[1], 0).x if side % 2 == 0 else _cell_pos(0, line[1]).z
		var best := 0
		var off := INF
		for i in n:
			var p := _path[i]
			var ok := false
			match side:
				0: ok = p.z < CENTER_Z - TRACK.y / 4 and (i < n / 2 if line[1] >= first else i > n / 2)
				1: ok = p.x > TRACK.x / 4
				2: ok = p.z > CENTER_Z + TRACK.y / 4
				3: ok = p.x < -TRACK.x / 4
			if not ok:
				continue
			var d := absf((p.x if side % 2 == 0 else p.z) - at)
			if d < off - .0001:
				off = d
				best = i
		_line_at.append(best * STEP)


# --- opbouw van een level ----------------------------------------------------------------

func _add_spot(i: int) -> void:
	var node := MeshInstance3D.new()
	node.mesh = ZoneView.cached("loop_spot", func() -> Mesh: return MeshKit.new().use(MeshKit.Mat.TINT).prism(
		Palette.round_rect(1.84, 1.84, .4), .05, .02, MeshKit.flat()).use(MeshKit.Mat.FIXED, Color("a9a4d6")).prism(
		Palette.round_rect(1.62, 1.62, .32), .07, .02, MeshKit.flat()).build())
	var m := Art.toy(Palette.CREAM)
	node.material_override = m
	node.position = _spot_pos(i)
	add_child(node)
	_spot_mats.append(m)
	if i != EXTRA:
		return
	# Afspeelknop: deze plek komt later achter een filmpje.
	var sign_mesh := MeshInstance3D.new()
	var tri := PackedVector2Array([Vector2(-.17, -.27), Vector2(.3, 0), Vector2(-.17, .27)])
	sign_mesh.mesh = MeshKit.new().use(MeshKit.Mat.FIXED, Palette.GOOD).prism(Palette.round_rect(1.16, 1.16, .56), .2, .06, MeshKit.flat()) \
		.use(MeshKit.Mat.FIXED, Color.WHITE).prism(tri, .28, .03, MeshKit.flat()).build()
	sign_mesh.material_override = Art.toy()
	_extra_sign.add_child(sign_mesh)
	_extra_sign.position = node.position
	add_child(_extra_sign)


func _spot_pos(i: int) -> Vector3:
	return Vector3((i - LoopRules.SPOTS / 2.0) * 2.0, .02, SPOT_Z)


func load_level(data: LoopRules) -> void:
	rules = data
	cells = data.cells.duplicate()
	for n in _bears.get_children():
		n.queue_free()
	_timeline.clear()
	congas.clear()
	_stacks.clear()
	_more.clear()
	waiting = []
	waiting.resize(LoopRules.SPOTS + 1)
	_extra_open = false
	_extra_sign.scale = Vector3.ONE
	_extra_sign.show()
	_picked = 0
	_shown = 0
	_over = false
	_showing = false
	_warn = 0.0
	_last_tap = now
	_arrow.hide()
	_hint = -1
	_find_lines()
	_fill_picture()
	_total = crowd.people.size()
	if _warm <= 0:
		_stage.hide()
	camera.position = _cam(_play_z)
	crowd.min_z = _top_z(_play_z) - 1.0
	for c in data.columns.size():
		var list: Array = []
		for what: Vector2i in data.columns[c]:
			var b := Bear.new()
			_bears.add_child(b)
			b.setup(what)
			b.hide()
			list.append(b)
		_stacks.append(list)
		_more.append(_make_more())
		_place_stack(c, .08 * c)
	progress.emit(0, _total)
	accept_input = true
	_refresh()


func _fill_picture() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rules.id
	crowd.people.clear()
	_people = []
	_people.resize(cells.size())
	var dx := LoopRules.PICTURE_W / rules.width
	for i in cells.size():
		if cells[i] < 0:
			continue
		var p := Person.new()
		p.index = crowd.people.size()
		p.kind = cells[i]
		p.skin = rng.randi_range(0, Palette.SKIN.size() - 1) + 8 * rng.randi_range(0, Palette.HAIR.size() - 1)
		p.phase = rng.randf() * TAU
		p.mode = Person.Mode.STAND
		p.pos = _cell_pos(i % rules.width, i / rules.width)
		p.want_size = dx * 1.08
		p.size = .02
		p.want_cheer = 0.0
		var f := .95
		p.spot = Vector3((i % rules.width - (rules.width - 1) / 2.0) * f, Art.GROUND_Y, SHOW_Z + 3.4 + (i / rules.width) * 1.08)
		_people[i] = p
		crowd.people.append(p)
	crowd.head = crowd.people.size()      # niemand staat in een rij


# --- camera en bak -----------------------------------------------------------------------

func _fit_camera() -> void:
	var screen := get_viewport().get_visible_rect().size
	var aspect := screen.x / screen.y
	var width := maxf(10.7, 19.7 * aspect)
	var height := width / aspect
	_view = Vector2(width, height)
	var pitch := deg_to_rad(52.0)
	var dist := width / 2.0 / tan(deg_to_rad(camera.fov / 2.0))
	var hud := 165.0 / screen.x * width
	var top := 12.0 * sin(pitch)
	var bottom := -3.2 * sin(pitch)
	var slack := maxf(0.0, height - hud - TRAY - (top - bottom))
	_play_z = -(top + hud + slack * .55 - height / 2.0) / sin(pitch)
	_show_cam_z = -((-SHOW_Z + 1.0) * sin(pitch) + 4.4 * cos(pitch) + hud - height / 2.0) / sin(pitch)
	camera.basis = Basis(Vector3.RIGHT, -pitch)
	_tray_dist = dist * .72
	camera.position = _cam(_show_cam_z if _showing else _play_z)
	crowd.min_z = -999.0 if _showing else _top_z(_play_z) - 1.0
	var w := minf(width - .5, 11.4)
	_tray.mesh = MeshKit.new().use(MeshKit.Mat.FIXED, Color("4b3a86")).prism(Palette.round_rect(w + .24, TRAY + .84, .74), .1, .05) \
		.use(MeshKit.Mat.FIXED, Color("6a55b4")).prism(Palette.round_rect(w, TRAY + .6, .62), .16, .05).build()
	_tray.transform = _on_screen(Vector2(0, (TRAY - .6) / 2.0), -3.0)
	for c in _stacks.size():
		_place_stack(c, 0.0)


func _cam(z: float) -> Vector3:
	var dist := _view.x / 2.0 / tan(deg_to_rad(camera.fov / 2.0))
	return camera.basis.z * dist + Vector3(0, 0, z)


func _top_z(z: float) -> float:
	return z - _view.y / 2.0 / sin(deg_to_rad(52.0))


## Plek vlak voor de camera. at.x vanaf het midden, at.y vanaf de onderrand van het scherm.
func _on_screen(at: Vector2, toward := 0.0) -> Transform3D:
	var dist := _view.x / 2.0 / tan(deg_to_rad(camera.fov / 2.0))
	var k := _tray_dist / dist
	var b := camera.basis
	var p := _cam(_play_z) + b * (Vector3(at.x, at.y - _view.y / 2.0, 0) * (1.0 - toward / dist) * k + Vector3(0, 0, toward) * k + Vector3(0, 0, -_tray_dist))
	return Transform3D(b.scaled_local(Vector3.ONE * k), p)


func _gap_x() -> float:
	return minf(2.9, (minf(_view.x, 11.9) - .9) / rules.columns.size())


func _slot(col: int, depth: int) -> Vector2:
	return Vector2((col - (rules.columns.size() - 1) / 2.0) * _gap_x(), [3.05, 1.42][depth])


func _place_stack(col: int, delay: float) -> void:
	var list: Array = _stacks[col]
	for i in list.size():
		var b: Bear = list[i]
		if i >= VISIBLE_DEPTH:
			b.hide()
			continue
		var t := _on_screen(_slot(col, i), i * .8)
		var size := t.basis.get_scale().x * (1.42 if i == 0 else .95)
		if not b.visible:
			b.show()
			b.position = t.origin
			b.scale = Vector3.ONE * .001
		b.dim(i > 0 or not _useful(b))
		b.slide(t.origin, size, delay + .04 * i)
	var hidden := maxi(0, list.size() - VISIBLE_DEPTH)
	var label := _more[col]
	label.visible = hidden > 0
	label.text = "+%d" % hidden
	label.transform = _on_screen(Vector2(_slot(col, 0).x, .52), 3.0)


func _make_more() -> Label3D:
	var l := Label3D.new()
	l.font = preload("res://game/baloo2.ttf")
	l.font_size = 96
	l.pixel_size = .0056
	l.outline_size = 0
	l.modulate = Palette.INK
	l.render_priority = 2
	var pill := MeshInstance3D.new()
	pill.mesh = ZoneView.cached("loop_pill", func() -> Mesh: return MeshKit.new().use(MeshKit.Mat.FIXED, Palette.CREAM).prism(
		Palette.round_rect(1.05, .54, .26), .1, .04).build())
	pill.material_override = Art.toy()
	pill.position.z = -.12
	l.add_child(pill)
	_bears.add_child(l)
	return l


# --- spelen ------------------------------------------------------------------------------

func tap(screen: Vector2) -> bool:
	if _showing and _over:
		_finish_now()
		return true
	if not accept_input:
		return false
	var full := get_viewport().get_visible_rect().size
	var at := Vector2(screen.x - full.x / 2.0, full.y - screen.y) * _view.x / full.x
	if at.y < TRAY - .1:
		var col := roundi(at.x / _gap_x() + (_stacks.size() - 1) / 2.0)
		if col < 0 or col >= _stacks.size() or _stacks[col].is_empty():
			return false
		var depth := 0 if at.y > 2.3 else 1
		if depth > 0 and _stacks[col].size() > depth:
			_stacks[col][depth].refuse()
			_stacks[col][0].refuse()
			return true
		return choose(col)
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var hit := from + dir * ((.6 - from.y) / dir.y)
	if absf(hit.z - SPOT_Z) > 1.5:
		return false
	var i := roundi(hit.x / 2.0 + LoopRules.SPOTS / 2.0)
	if i < 0 or i > EXTRA:
		return false
	if i == EXTRA and not _extra_open:
		open_extra()
		return true
	return choose_waiting(i)


## Hoeveel beren er nog aan hun rondje bezig zijn.
func on_track() -> int:
	return congas.reduce(func(n: int, c: Dictionary) -> int: return n + int(c.s < _lap), 0)


func choose(col: int) -> bool:
	if not accept_input or _stacks[col].is_empty():
		return false
	if on_track() >= MAX_ON_TRACK:
		_stacks[col][0].refuse()
		return false
	if not _launch(_stacks[col][0]):
		return false
	_stacks[col].pop_front()
	_place_stack(col, .04)
	_refresh()
	return true


func choose_waiting(i: int) -> bool:
	if not accept_input or waiting[i] == null or waiting[i].busy:
		return false
	if on_track() >= MAX_ON_TRACK:
		waiting[i].refuse()
		return false
	var b: Bear = waiting[i]
	if not _useful(b):
		b.refuse()
		return false
	waiting[i] = null
	_launch(b)
	_refresh()
	return true


func open_extra() -> void:
	if _extra_open or not accept_input:
		return
	_extra_open = true
	var tw := _extra_sign.create_tween()
	tw.tween_property(_extra_sign, "scale", Vector3.ONE * 1.25, .08)
	tw.tween_property(_extra_sign, "scale", Vector3.ONE * .001, .16)
	tw.tween_callback(_extra_sign.hide)
	_confetti.burst(_spot_pos(EXTRA) + Vector3(0, .5, 0))


func _plan(b: Bear) -> Array:
	return rules.plan(cells, Vector2i(b.kind, b.left), _order)


func _useful(b: Bear) -> bool:
	return not _plan(b).is_empty()


func _free_spot() -> int:
	for i in waiting.size():
		if waiting[i] == null and (i != EXTRA or _extra_open):
			return i
	return -1


## Felle beer = kan nu iemand meenemen, bleke beer = nu niet.
func _refresh() -> void:
	for list: Array in _stacks:
		if not list.is_empty():
			list[0].dim(not _useful(list[0]))
	for b: Variant in waiting:
		if b != null:
			(b as Bear).dim(not _useful(b))


func _launch(b: Bear) -> bool:
	var list := _plan(b)
	if list.is_empty():
		# Niemand te halen: geen zinloos rondje, meteen naar een wachtplek.
		var spare := _free_spot()
		if spare < 0 or on_track() > 0:
			b.refuse()
			return false
		waiting[spare] = b
		b.hop(_spot_pos(spare) + Vector3(0, .08, .1), .84, 3.0, .36)
		_last_tap = now
		return true
	for take: Array in list:
		cells[take[1]] = -1
		var p: Person = _people[take[1]]
		p.want_cheer = 1.0
		p.bump(5.0)
	_last_tap = now
	_arrow.hide()
	b.dim(false)
	var queued := 0
	for c: Dictionary in congas:
		if c.s <= .001:
			queued += 1
	var s := -1.0 * queued
	congas.append({"bear": b, "s": s, "members": [], "plan": list, "cap": list.size()})
	b.hop(_at_path(s), 1.1, 3.0, .36)
	return true


func _move_congas(delta: float) -> void:
	var ahead := INF
	for c: Dictionary in congas:
		var b: Bear = c.bear
		if not (b != null and b.busy and c.s <= .001):
			# Afstand houden tot het eind van de polonaise ervoor.
			c.s = maxf(c.s, minf(c.s + SPEED * delta, ahead))
		ahead = c.s - (c.cap + 1) * GAP - .9
		while b != null and not c.plan.is_empty() and _line_at[c.plan[0][0]] <= c.s:
			_pick(c, c.plan.pop_front()[1])
		if b != null and not b.busy:
			_dance(b, c.s)
			if c.s >= _lap and b.left > 0:
				c.bear = null
				_return(b)
			elif c.s >= _exit:
				c.bear = null
				b._body.rotation.y = 0.0
				b.rotation = Vector3.ZERO
				# Beren staan in rijen van zeven achter het publiek, vanuit het midden.
				var n := _shown % 7
				b.hop(Vector3((-1 if n % 2 else 1) * ((n + 1) / 2) * 1.3 + (.6 if _shown / 7 % 2 else 0.0), Art.GROUND_Y,
					SHOW_Z + 3.4 + rules.height * 1.08 + .5 + (_shown / 7) * 1.2), 1.0, 1.0, .5)
				_shown += 1
		_move_members(c, delta)
	while not congas.is_empty() and congas[0].bear == null and congas[0].members.is_empty() and congas[0].s > _lap:
		congas.pop_front()


func _dance(b: Bear, s: float) -> void:
	b.position = _at_path(s) + Vector3(0, absf(sin(now * 13.0)) * .07, 0)
	# Driekwart gedraaid, zodat je het bordje en het gezicht blijft zien.
	b.rotation = Vector3.ZERO
	b._body.rotation.y = lerp_angle(b._body.rotation.y, _yaw_path(s) * .62, .25)


func _pick(c: Dictionary, cell: int) -> void:
	var b: Bear = c.bear
	var p: Person = _people[cell]
	c.members.append({"p": p, "from": p.pos, "t": 0.0, "n": c.members.size() + 1})
	p.want_size = .92
	b.count_down()
	_picked += 1
	progress.emit(_picked, _total)
	if _picked == _total:
		accept_input = false


func _move_members(c: Dictionary, delta: float) -> void:
	for i in range(c.members.size() - 1, -1, -1):
		var m: Dictionary = c.members[i]
		var p: Person = m.p
		var s: float = c.s - m.n * GAP
		if s >= _exit:
			c.members.remove_at(i)
			p.want_size = 1.0
			p.walk = 1.0
			p.travel(p.pos + Vector3(0, 0, -2), p.spot + Vector3(0, 0, 2), p.spot, .5, 14.0, 0.0, .75, func() -> void: p.want_cheer = .7)
			continue
		m.t = minf(m.t + delta / .3, 1.0)
		var to := _at_path(maxf(s, 0.0))
		var u: float = m.t * m.t * (3.0 - 2.0 * m.t)
		p.pos = (m.from as Vector3).lerp(to, u) + Vector3(0, 1.6 * m.t * (1.0 - m.t), 0)
		p.want_yaw = _yaw_path(maxf(s, 0.0)) * .72
		p.walk = 1.0
		p.want_cheer = 0.0


## Rondje klaar, maar niet vol: naar een vrije plek, of verloren.
func _return(b: Bear) -> void:
	b._body.rotation.y = 0.0
	var i := _free_spot()
	if i >= 0:
		waiting[i] = b
		b.hop(_spot_pos(i) + Vector3(0, .08, .1), .84, 2.6, .42)
		_refresh()
		return
	b.hop(Vector3(0, Art.GROUND_Y, SPOT_Z - 1.9), .95, 3.4, .42, func() -> void:
		b.refuse()
		for other: Variant in waiting:
			if other != null:
				(other as Bear).refuse())
	_lose()


func _lose() -> void:
	_over = true
	accept_input = false
	_at(now + 1.3, func() -> void: finished.emit(false))


## Alles vol en niemand kan nog iemand halen: ook verloren.
func _check_stuck() -> void:
	if not accept_input or on_track() > 0 or _free_spot() >= 0:
		return
	for list: Array in _stacks:
		if not list.is_empty() and _useful(list[0]):
			return
	for b: Variant in waiting:
		if b != null and _useful(b):
			return
	_lose()


func _at(time: float, what: Callable) -> void:
	_timeline.append([time, what])


# --- winst: de camera schuift naar het podium --------------------------------------------

func _check_win() -> void:
	if _over or _picked < _total or _total == 0:
		return
	for c: Dictionary in congas:
		if c.s - c.members.size() * GAP < _lap + 1.0:
			return
	_over = true
	_showing = true
	crowd.min_z = -999.0
	_stage.position = Vector3(0, 0, SHOW_Z)
	_stage.show()
	_stage.set_energy(1.0)
	var tw := create_tween()
	tw.tween_property(camera, "position", _cam(_show_cam_z), 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	for i in 6:
		_at(now + 1.0 + .16 * i, _confetti.burst.bind(Vector3([-3.6, 3.6, -1.4, 1.4, -2.6, 2.6][i], 1.4, SHOW_Z + [1.6, 1.6, 5, 5, 9, 9][i])))
	_at(now + 1.2, func() -> void:
		for p in crowd.people:
			p.want_cheer = 1.0)
	_at(now + 3.2, _finish_now)


func _finish_now() -> void:
	if _showing:
		_timeline.clear()
		_showing = false
		finished.emit(true)


func _process(delta: float) -> void:
	delta = minf(delta, .05)
	now += delta
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			_stage.hide()
			_stage.set_energy(0.0)
	var due := _timeline.filter(func(e: Array) -> bool: return e[0] <= now)
	for e: Array in due:
		_timeline.erase(e)
		e[1].call()
	if rules == null:
		return
	_move_congas(delta)
	crowd.update(delta, now)
	_check_win()
	_check_stuck()
	_update_spots(delta)
	_update_hint()


## Nog één vrije plek: die klopt rood.
func _update_spots(delta: float) -> void:
	var free := 0
	for i in waiting.size():
		free += int(waiting[i] == null and (i != EXTRA or _extra_open))
	var want := 1.0 if (free <= 1 and accept_input) or (_over and _picked < _total) else 0.0
	_warn = lerpf(_warn, want, 1.0 - exp(-8.0 * delta))
	for i in _spot_mats.size():
		var hot := _warn * (.55 + .35 * sin(now * 7.0)) if i != EXTRA or _extra_open else 0.0
		_spot_mats[i].set_shader_parameter("tint", Palette.CREAM.lerp(Palette.DANGER, hot))


## Level 1: een pijl boven een beer die iets kan meenemen.
func _update_hint() -> void:
	if not accept_input or rules.id != 1 or now - _last_tap < .9 or on_track() > 0 or _picked > _total / 2:
		_arrow.hide()
		return
	if not _arrow.visible:
		var most := 0
		_hint = -1
		for col in _stacks.size():
			if _stacks[col].is_empty():
				continue
			var b: Bear = _stacks[col][0]
			var got := b.left - rules.lap(cells.duplicate(), Vector2i(b.kind, b.left), _order)
			if got > most:
				most = got
				_hint = col
		if _hint < 0:
			return
		_arrow.show()
	var at := _on_screen(_slot(_hint, 0) + Vector2(0, 3.0 + absf(sin(now * 4.2)) * .4), 3.0)
	_arrow.transform = Transform3D(at.basis.scaled_local(Vector3.ONE * minf(1.0, (now - _last_tap - .9) * 5.0 + .01)), at.origin)
