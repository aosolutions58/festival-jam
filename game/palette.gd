class_name Palette
extends RefCounted
## Kleuren en symbolen. Kleur wordt nooit alleen gebruikt: elke kleur heeft een eigen vorm,
## en de kleuren verschillen ook in helderheid.

const KINDS: Array[Color] = [
	Color("ee3b3b"),  # R  hart
	Color("2478f0"),  # B  vierkant
	Color("ffc21c"),  # Y  ster
	Color("12a06e"),  # G  driehoek
	Color("8d4be6"),  # P  cirkel
	Color("ff86c3"),  # K  ruit
]
const SKIN: Array[Color] = [
	Color("ffd9b8"), Color("f2bd92"), Color("d79a6b"), Color("a86d45"), Color("7a4a2e"),
]
const HAIR: Array[Color] = [
	Color("3b2a3a"), Color("6b4030"), Color("a8623a"), Color("e3b04f"), Color("54365e"),
]
const INK := Color("3a2b57")
const CREAM := Color("fff8ea")
const SPOT := Color("cdb6ee")
const DANGER := Color("ff4a3d")
const GOOD := Color("22b573")


## Vormomtrek met straal ~1, gebruikt in 3D en in de interface.
static func shape(kind: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	match kind:
		0:  # hart
			for i in 28:
				var t := TAU * i / 28.0
				p.append(Vector2(16.0 * pow(sin(t), 3), 13.0 * cos(t) - 5.0 * cos(2 * t)
					- 2.0 * cos(3 * t) - cos(4 * t) + 2.0) / 16.5)
			return p
		1:
			p = PackedVector2Array([Vector2(-.7, -.7), Vector2(.7, -.7), Vector2(.7, .7), Vector2(-.7, .7)])
		2:
			for i in 10:
				p.append(Vector2.from_angle(PI / 2 + TAU * i / 10.0) * (0.98 if i % 2 == 0 else 0.5))
		3:
			p = PackedVector2Array([Vector2(-.88, -.66), Vector2(.88, -.66), Vector2(0, .84)])
		4:
			for i in 24:
				p.append(Vector2.from_angle(TAU * i / 24.0) * 0.9)
			return p
		_:
			p = PackedVector2Array([Vector2(0, -1), Vector2(.66, 0), Vector2(0, 1), Vector2(-.66, 0)])
	return grow(p, 0.12)


static func grow(p: PackedVector2Array, by: float) -> PackedVector2Array:
	return Geometry2D.offset_polygon(p, by, Geometry2D.JOIN_ROUND)[0]


static func round_rect(w: float, h: float, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for c in 4:
		var centre := Vector2((w / 2 - r) * (1 if c in [0, 3] else -1), (h / 2 - r) * (1 if c < 2 else -1))
		for i in 6:
			p.append(centre + Vector2.from_angle(PI / 2 * (c + i / 5.0)) * r)
	return p
