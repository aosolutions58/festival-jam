class_name Gate
extends Node3D
## Uitgang in de kleur van een groep: een poort in de muur met een gekleurde loper over de weg.
## De voorkant (+z) wijst naar buiten.

const DEEP := 1.62                       # loper: van de muur tot de overkant van de weg

var kind := 0
var _paint: ShaderMaterial
var _arrows := MeshInstance3D.new()
var _wanted := 0.0
var _want := 0.0
var _shade := 0.0
var _want_shade := 0.0
var _near := false
var _lit := 0.0
var _badge: Badge
var _bar: MeshInstance3D


## wide: breedte van de opening; tall: laag houden aan de voorkant, dan zie je wie erachter staat.
func setup(what: int, wide: float, tall: float) -> void:
	kind = what
	_paint = Art.toy(Palette.KINDS[kind])
	_paint.set_shader_parameter("glow", .45)
	var arch := MeshInstance3D.new()
	arch.mesh = Art.mesh("gate")
	arch.material_override = _paint
	arch.scale = Vector3((wide + .3) / 2.4, tall, .8)
	add_child(arch)
	var carpet := MeshInstance3D.new()
	carpet.mesh = MeshKit.new().use(MeshKit.Mat.TINT).prism(Palette.round_rect(wide - .12, DEEP + .3, .16), .05, .02, MeshKit.flat(Vector3(0, .06, DEEP / 2 - .2))).build()
	carpet.material_override = _paint
	add_child(carpet)
	var k := MeshKit.new().use(MeshKit.Mat.FIXED, Palette.CREAM)
	for i in 2:
		var p := PackedVector2Array([Vector2(-.52, .2), Vector2(0, -.24), Vector2(.52, .2), Vector2(.52, -.08), Vector2(0, -.52), Vector2(-.52, -.08)])
		k.prism(p, .02, .008, MeshKit.flat(Vector3(0, .108, .28 + i * .52)))
	_arrows.mesh = k.build()
	_arrows.scale.x = minf(1.0, wide / 1.75)
	_arrows.material_override = _paint
	add_child(_arrows)


## Dicht tot er nog `left` groepen weg zijn: gestreepte slagboom met een slot. 0 = open.
func shut(left: int, wide := 0.0) -> void:
	if left > 0:
		if _bar == null:
			var k := MeshKit.new()
			for i in 7:
				k.use(MeshKit.Mat.FIXED, Palette.CREAM if i % 2 else Palette.INK).prism(
					Palette.round_rect(wide / 7.0 + .02, .3, .02), .2, .03, Transform3D(Basis(), Vector3((i - 3) * wide / 7.0, .5, .62)))
			_bar = MeshInstance3D.new()
			_bar.mesh = k.build()
			_bar.material_override = Art.toy()
			add_child(_bar)
			_badge = Badge.new(Vector3.ZERO).as_lock()
			_badge.basis = Basis(Vector3.UP, -rotation.y) * _badge.basis
			_badge.position = Basis(Vector3.UP, -rotation.y) * (Basis(Vector3.RIGHT, -deg_to_rad(Board.PITCH)).z * 2.4) + Vector3(0, .5, .75)
			add_child(_badge)
			_want_shade = .7
		_badge.count(left)
	elif _bar:
		_badge.vanish()
		var bar := _bar
		_bar = null
		_badge = null
		_want_shade = 0.0
		var tw := create_tween()
		tw.tween_property(bar, "position:y", 1.1, .25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(bar, "scale", Vector3.ONE * .001, .15)
		tw.tween_callback(bar.queue_free)
		nudge()


## Komt aan het begin van een level tevoorschijn.
func appear(delay: float) -> void:
	scale = Vector3.ONE * .01
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "scale", Vector3.ONE, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Veert mee als er iemand door loopt.
func nudge() -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.04, .88, 1.04), .06)
	tw.tween_property(self, "scale", Vector3.ONE, .25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Welke groep heeft de speler vast? -1 = geen. De juiste poort wenkt, de rest dimt.
func holding(what: int) -> void:
	if _bar:
		if what == kind:
			_badge.refuse()
		return
	_want = 1.0 if what == kind else 0.0
	_want_shade = .4 if what >= 0 and what != kind else 0.0


## De groep staat dichtbij genoeg: loslaten is genoeg. Geeft true als dat net zo werd.
func near(on: bool) -> bool:
	var news := on and not _near
	_near = on
	return news


func tick(delta: float, now: float) -> void:
	if _wanted == 0.0 and _want == 0.0 and _lit == 0.0 and not _near and _shade == _want_shade:
		return
	_lit = move_toward(_lit, 1.0 if _near else 0.0, delta * 9.0)
	_wanted = move_toward(_wanted, _want, delta * 7.0)
	if _shade != _want_shade:
		_shade = move_toward(_shade, _want_shade, delta * 5.0)
		_paint.set_shader_parameter("shade", _shade)
	var beat := absf(sin(now * 7.0))
	position.y = beat * .16 * _wanted + .12 * _lit
	_arrows.position.z = beat * .2 * _wanted
	_paint.set_shader_parameter("flash", beat * .06 * _wanted + .3 * _lit)
