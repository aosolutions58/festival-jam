class_name Person
extends RefCounted
## Eén bezoeker: plaats, richting, vering en wat hij aan het doen is.

enum Mode { QUEUE, TRAVEL, STAND }

const SIZE := 1.16

var index := 0
var kind := 0
var skin := 0                # huid + 8 * haar
var phase := 0.0
var mode := Mode.QUEUE

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var want_yaw := 0.0

# Plek in de rij, als afstand langs het pad; volgt met een lichte vering.
var s := 0.0
var s_vel := 0.0

# Vering voor indrukken/uitrekken: 0 = gewone vorm.
var squash := 0.0
var squash_vel := 0.0

var walk := 0.0
var cheer := 0.0
var want_cheer := 0.0
var angry := 0.0

# Lopen langs een vloeiende bocht, met een sprong aan het eind.
var a := Vector3.ZERO
var b := Vector3.ZERO
var c := Vector3.ZERO
var d := Vector3.ZERO
var t := 0.0
var duration := 1.0
var jump := 0.0
var jump_from := 0.7
var on_arrive := Callable()

# Na aankomst beweegt hij mee met het vak.
var zone: ZoneView = null
var seat := Vector3.ZERO


func travel(via1: Vector3, via2: Vector3, to: Vector3, jump_height: float, speed: float, done: Callable) -> void:
	mode = Mode.TRAVEL
	a = pos
	b = via1
	c = via2
	d = to
	t = 0.0
	jump = jump_height
	on_arrive = done
	var length := (a.distance_to(b) + b.distance_to(c) + c.distance_to(d) + a.distance_to(d)) * 0.5
	duration = 0.1 + length / speed


func bump(strength: float) -> void:
	squash_vel += strength


func update(delta: float, now: float) -> void:
	match mode:
		Mode.TRAVEL:
			_travel(delta)
		Mode.STAND:
			walk = move_toward(walk, 0.0, delta * 8.0)
	squash_vel += (-squash * 420.0 - squash_vel * 15.0) * delta
	squash = clampf(squash + squash_vel * delta, -0.4, 0.4)
	cheer = lerpf(cheer, want_cheer, 1.0 - exp(-20.0 * delta))
	yaw = lerp_angle(yaw, want_yaw, 1.0 - exp(-18.0 * delta))
	angry = move_toward(angry, 0.0, delta)
	if mode == Mode.STAND and zone != null:
		pos = seat


func _travel(delta: float) -> void:
	t = minf(t + delta / duration, 1.0)
	# Rustig vertrekken, vlot lopen, afremmen bij aankomst.
	var u := lerpf(t, t * t * (3.0 - 2.0 * t), 0.75)
	var next := a.bezier_interpolate(b, c, d, u)
	var step := next - pos
	step.y = 0.0
	if step.length_squared() > 0.000004:
		want_yaw = atan2(step.x, step.z)
	next.y = Art.GROUND_Y
	walk = move_toward(walk, 1.0, delta * 14.0)
	if u > jump_from:
		var j := (u - jump_from) / (1.0 - jump_from)
		next.y = lerpf(Art.GROUND_Y, d.y, smoothstep(0.0, 0.6, j)) + jump * 4.0 * j * (1.0 - j)
		walk = move_toward(walk, 0.0, delta * 14.0)
	pos = next
	if t >= 1.0:
		mode = Mode.STAND
		pos = d
		want_yaw = 0.0
		bump(-7.5)
		if on_arrive.is_valid():
			on_arrive.call()


func dance_offset(now: float) -> Vector3:
	var beat := absf(sin(now * 9.4 + phase * 0.35))
	return Vector3(sin(now * 4.7 + phase) * 0.05, beat * 0.24, 0) * cheer


func transform(now: float) -> Transform3D:
	var hop := dance_offset(now)
	var turn := yaw + sin(now * 4.7 + phase) * 0.45 * cheer
	if angry > 0.0:
		hop.y += absf(sin(now * 17.0 + phase)) * 0.16 * minf(angry * 3.0, 1.0)
		hop.x += sin(now * 41.0) * 0.03
	var run_bob := absf(sin(now * 17.0 + phase)) * 0.07 * walk
	var stretch := squash + (absf(sin(now * 9.4 + phase * 0.35)) - 0.5) * 0.14 * cheer
	var basis := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.16 * walk)
	basis = basis.scaled_local(Vector3(1.0 - stretch * 0.5, 1.0 + stretch, 1.0 - stretch * 0.5) * SIZE)
	var out := Transform3D(basis, pos + hop + Vector3.UP * run_bob)
	return zone.transform * out if zone != null and mode == Mode.STAND else out
