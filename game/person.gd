class_name Person
extends RefCounted
## Eén bezoeker: plaats, richting, vering en wat hij aan het doen is.

enum Mode { STAND, WALK }

const SIZE := 1.16
const BEAT := PI * 128.0 / 60.0         # dansen op de maat van de muziek (art/make_sound.py)

var index := 0
var kind := 0
var skin := 0                # huid + 8 * haar
var phase := 0.0
var mode := Mode.STAND

var pos := Vector3.ZERO
var yaw := 0.0
var want_yaw := 0.0

# Vering voor indrukken/uitrekken: 0 = gewone vorm.
var squash := 0.0
var squash_vel := 0.0

var size := SIZE
var want_size := SIZE
var walk := 0.0
var dim := 0.0               # op slot: donkerder
var cheer := 0.0
var want_cheer := 0.0

# Lopen langs een vloeiend pad, steeds even hard, zodat een groep netjes bij elkaar blijft.
var way := PackedVector3Array()
var step := 0
var along := 0.0             # afgelegd binnen het huidige stukje
var speed := 0.0
var hurry := 1.0             # laatste groep: doorlopen, het feest begint
var on_arrive := Callable()


func follow(path: PackedVector3Array, done: Callable) -> void:
	mode = Mode.WALK
	way = path
	step = 0
	along = 0.0
	speed = 2.0
	on_arrive = done


func bump(strength: float) -> void:
	squash_vel += strength


func update(delta: float, now: float) -> void:
	match mode:
		Mode.WALK:
			_walk(delta)
		Mode.STAND:
			walk = move_toward(walk, 0.0, delta * 8.0)
	squash_vel += (-squash * 420.0 - squash_vel * 15.0) * delta
	squash = clampf(squash + squash_vel * delta, -0.4, 0.4)
	cheer = lerpf(cheer, want_cheer, 1.0 - exp(-20.0 * delta))
	yaw = lerp_angle(yaw, want_yaw, 1.0 - exp(-18.0 * delta))
	size = lerpf(size, want_size, 1.0 - exp(-7.0 * delta))


func _walk(delta: float) -> void:
	walk = move_toward(walk, 1.0, delta * 10.0)
	# Voorbij het veld, buiten beeld, mag het sneller.
	speed = move_toward(speed, (11.0 if pos.z > -9.0 else 24.0) * hurry, delta * 40.0)
	along += speed * delta
	while step < way.size() - 1:
		var length := way[step].distance_to(way[step + 1])
		if along < length:
			break
		along -= length
		step += 1
	if step >= way.size() - 1:
		mode = Mode.STAND
		pos = way[-1]
		want_yaw = 0.0
		bump(-5.0)
		on_arrive.call()
		return
	var dir := way[step + 1] - way[step]
	pos = way[step] + dir.normalized() * along
	if Vector2(dir.x, dir.z).length_squared() > .000001:
		want_yaw = atan2(dir.x, dir.z)


func dance_offset(now: float) -> Vector3:
	var beat := absf(sin(now * BEAT + phase * 0.35))
	return Vector3(sin(now * BEAT * .5 + phase) * 0.05, beat * 0.24, 0) * cheer


func transform(now: float) -> Transform3D:
	var hop := dance_offset(now)
	var turn := yaw + sin(now * BEAT * .5 + phase) * 0.45 * cheer
	var run_bob := absf(sin(now * 17.0 + phase)) * 0.07 * walk
	var stretch := squash + (absf(sin(now * BEAT + phase * 0.35)) - 0.5) * 0.14 * cheer
	var basis := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.16 * walk)
	basis = basis.scaled_local(Vector3(1.0 - stretch * 0.5, 1.0 + stretch, 1.0 - stretch * 0.5) * size)
	var out := Transform3D(basis, pos + hop + Vector3.UP * run_bob)
	return out
