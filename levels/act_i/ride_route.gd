extends RefCounted
## Surveyed northwest approach, in Godot east / up / south coordinates.

const MARKS := [
	Vector3(-145, 0, -123), Vector3(-110, 0, -80),
	Vector3(-85, 0, -50), Vector3(-67, 0, -37),
	Vector3(-60, 0, -20), Vector3(-60, 0, 0),
	Vector3(-55, 0, 11), Vector3(-45, 0, 14),
	Vector3(-15, 0, 14), Vector3(-8, 0, 12),
	Vector3(-8, 0, 5)
]

static func make_curve() -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.5
	for i in MARKS.size():
		var before: Vector3 = MARKS[maxi(0, i - 1)]
		var after: Vector3 = MARKS[mini(MARKS.size() - 1, i + 1)]
		var tangent := (after - before) / 6.0
		curve.add_point(MARKS[i], -tangent, tangent)
	return curve
