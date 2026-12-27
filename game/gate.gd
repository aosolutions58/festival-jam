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


## wide: breedte van de opening; tall: laag houden aan de voorkant, dan zie je wie erachter staat.
func setup(what: int, wide: float, tall: float) -> void:
	kind = what
	_paint = Art.toy(Palette.KINDS[kind])
	_paint.set_shader_parameter("glow", 1.0)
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
	_arrows.material_override = _paint
	add_child(_arrows)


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
	_want = 1.0 if what == kind else 0.0
	_want_shade = .4 if what >= 0 and what != kind else 0.0


func tick(delta: float, now: float) -> void:
	if _wanted == 0.0 and _want == 0.0 and _shade == _want_shade:
		return
	_wanted = move_toward(_wanted, _want, delta * 7.0)
	if _shade != _want_shade:
		_shade = move_toward(_shade, _want_shade, delta * 5.0)
		_paint.set_shader_parameter("shade", _shade)
	var beat := absf(sin(now * 7.0))
	position.y = beat * .16 * _wanted
	_arrows.position.z = beat * .2 * _wanted
	_paint.set_shader_parameter("flash", beat * .06 * _wanted)
