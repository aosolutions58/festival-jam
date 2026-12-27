class_name ShowStage
extends Node3D
## Het grote podium. Hoe meer mensen binnen zijn, hoe groter de show.

const AT := Vector3(0, 0, -10.7)      # gelijk aan STAGE_Z in art/build_art.py

var _mat := Art.toy()
var _dj := MeshInstance3D.new()
var _beams: Array[MeshInstance3D] = []
var _energy := 0.0
var _want := 0.0
var _clock := 0.0


func _ready() -> void:
	position = AT
	var body := MeshInstance3D.new()
	body.mesh = Art.mesh("mainstage")
	body.material_override = _mat
	add_child(body)
	_dj.mesh = Art.mesh("dj")
	_dj.material_override = _mat
	_dj.scale = Vector3.ONE * 1.25
	add_child(_dj)
	for i in 4:
		var b := MeshInstance3D.new()
		b.mesh = ZoneView.cached("beam", _beam)
		var m := ShaderMaterial.new()
		m.shader = preload("res://game/beam.gdshader")
		m.set_shader_parameter("tint", [Color("ffe27a"), Color("ff9ed6"), Color("9fd0ff"), Color("ffe27a")][i])
		b.material_override = m
		b.position = Vector3([-3.3, -1.5, 1.5, 3.3][i], [2.9, 3.9, 3.9, 2.9][i], -.3)
		add_child(b)
		_beams.append(b)


## 0 = rustig, 1 = volle bak.
func set_energy(e: float) -> void:
	_want = e


func reset() -> void:
	_want = 0.0


func _process(delta: float) -> void:
	delta = minf(delta, .05)
	_energy = lerpf(_energy, _want, 1.0 - exp(-4.0 * delta))
	_clock += delta
	_mat.set_shader_parameter("glow", .35 + .65 * _energy)
	var beat := absf(sin(_clock * 4.7))
	var bounce := .35 + .65 * _energy
	_dj.position = Vector3(sin(_clock * 2.35) * .1 * bounce, .78 + beat * .16 * bounce, -.2)
	_dj.rotation.z = sin(_clock * 2.35) * .1 * bounce
	var stretch := (beat - .5) * .08 * bounce
	_dj.scale = Vector3(1.0 - stretch, 1.0 + stretch, 1.0 - stretch) * 1.25
	for i in _beams.size():
		# De buitenste gaan pas aan als het veld half vol is.
		var on := clampf((_energy - (.12 if i in [1, 2] else .5)) * 4.0, 0.0, 1.0)
		_beams[i].visible = on > .01
		_beams[i].rotation = Vector3(-.95, 0, sin(_clock * 1.7 + i * 1.9) * .45)
		(_beams[i].material_override as ShaderMaterial).set_shader_parameter("power", on * (.75 + .25 * beat))


## Lichtbundel van smal naar breed, wijst langs -y.
static func _beam() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Array in [[-.12, 0.0, 0, 0], [.12, 0.0, 1, 0], [1.1, -7.5, 1, 1], [-.12, 0.0, 0, 0], [1.1, -7.5, 1, 1], [-1.1, -7.5, 0, 1]]:
		st.set_uv(Vector2(v[2], v[3]))
		st.add_vertex(Vector3(v[0], v[1], 0))
	return st.commit()
