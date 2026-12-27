class_name Bear
extends Node3D
## Gangmaker van een polonaise, met een bordje: vorm en hoeveel mensen er nog mee mogen.

static var _mats := {}
static var _pill: Mesh

var kind := 0
var left := 0
var busy := false            # in de lucht

var _body := MeshInstance3D.new()
var _sign := Node3D.new()
var _disc := MeshInstance3D.new()
var _label := Label3D.new()
var _tween: Tween


static func paint(k: int, dim: bool) -> ShaderMaterial:
	var key := k * 2 + int(dim)
	if not _mats.has(key):
		_mats[key] = Art.toy(Palette.KINDS[k])
		_mats[key].set_shader_parameter("fade", .32 if dim else 0.0)
	return _mats[key]


func setup(what: Vector2i) -> void:
	kind = what.x
	left = what.y
	_body.mesh = Art.mesh("bear")
	add_child(_body)
	_sign.position = Vector3(0, 2.2, .1)
	_sign.rotation.x = deg_to_rad(-52)
	add_child(_sign)
	if _pill == null:
		_pill = MeshKit.new().use(MeshKit.Mat.FIXED, Palette.CREAM).prism(Palette.round_rect(1.52, .86, .42), .08, .03) \
			.use(MeshKit.Mat.TINT).prism(Palette.round_rect(1.36, .7, .34), .13, .04).build()
	_disc.mesh = _pill
	_sign.add_child(_disc)
	var shape := MeshInstance3D.new()
	shape.mesh = Art.mesh("symbol_%d" % kind)
	shape.material_override = paint(kind, false)
	shape.scale = Vector3(.25, .25, .2)
	shape.position = Vector3(-.36, 0, .14)
	_sign.add_child(shape)
	_label.font = preload("res://game/baloo2.ttf")
	_label.font_size = 96
	_label.pixel_size = .0066
	_label.outline_size = 22
	_label.outline_modulate = Palette.INK
	_label.position = Vector3(.25, .01, .2)
	_label.text = str(left)
	_sign.add_child(_label)
	dim(false)


func dim(on: bool) -> void:
	_body.material_override = paint(kind, on)
	_disc.material_override = paint(kind, on)


## Eén persoon mee: het getal telt af en het bordje veert.
func count_down() -> void:
	left -= 1
	_label.text = str(left)
	var tw := create_tween()
	if left == 0:
		tw.tween_property(_sign, "scale", Vector3.ONE * 1.35, .08)
		tw.tween_property(_sign, "scale", Vector3.ONE * .001, .14).set_ease(Tween.EASE_IN)
		tw.tween_callback(_sign.hide)
	else:
		tw.tween_property(_sign, "scale", Vector3.ONE * 1.18, .035)
		tw.tween_property(_sign, "scale", Vector3.ONE, .12)


## Met een boog naar een andere plek springen.
func hop(to: Vector3, size: float, height: float, time: float, done := Callable()) -> void:
	busy = true
	var from := position
	var size_from := scale.x
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(t: float) -> void:
		position = from.lerp(to, t) + Vector3(0, height * 4.0 * t * (1.0 - t), 0)
		var s := lerpf(size_from, size, t)
		var stretch := sin(t * PI) * .12
		scale = Vector3(s * (1.0 - stretch), s * (1.0 + stretch), s * (1.0 - stretch)), 0.0, 1.0, time)
	_tween.tween_callback(func() -> void:
		busy = false
		if done.is_valid():
			done.call())
	_tween.tween_property(self, "scale", Vector3(1.14, .8, 1.14) * size, .05)
	_tween.tween_property(self, "scale", Vector3.ONE * size, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func slide(to: Vector3, size: float, delay: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(self, "position", to, .28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	_tween.tween_property(self, "scale", Vector3.ONE * size, .28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)


func refuse() -> void:
	var tw := create_tween()
	for angle: float in [.2, -.2, .12, 0.0]:
		tw.tween_property(self, "rotation:z", angle, .05).set_trans(Tween.TRANS_SINE)
