extends RefCounted
## Surveyed northwest approach, in Godot east / up / south coordinates.

const MARKS := [
	Vector3(-145, 0, -123), Vector3(-110, 0, -80),
	Vector3(-85, 0, -50), Vector3(-67, 0, -37),
	Vector3(-60, 0, -20), Vector3(-60, 0, 0),
	Vector3(-55, 0, 11), Vector3(-45, 0, 14),
	Vector3(-15, 0, 14), Vector3(-14.3, 0, 11.4),
	Vector3(-11, 0, 10), Vector3(-8.7, 0, 10.7),
	Vector3(-8, 0, 12.4), Vector3(-8, 0, 5)
]
const TURN_INDEX := 12
# View 017B from the near verge. This height clears the paving, the
# framing leaves the bonnet in shot and the porch beyond the family.
# A camera behind the opposite trees ran through their trunks on exit.
const PARK_EYE := Vector3(-2.81, 1.45, 17.62)
const PARK_FOCUS := Vector3(-1.43, 2.24, 0.0)
const PARK_FOV := 46.7

static func reverse_distance(curve: Curve3D) -> float:
	return curve.get_closest_offset(MARKS[TURN_INDEX])

static func make_curve() -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.5
	for i in MARKS.size():
		var before: Vector3 = MARKS[maxi(0, i - 1)]
		var after: Vector3 = MARKS[mini(MARKS.size() - 1, i + 1)]
		var tangent := (after - before) / 6.0
		if i >= 8:
			tangent = tangent.limit_length(2.0)
		if i == TURN_INDEX:
			# Stop facing the street before reversing up the drive.
			curve.add_point(MARKS[i], Vector3(0, 0, -0.65), Vector3(0, 0, -2.45))
		else:
			curve.add_point(MARKS[i], -tangent, tangent)
	return curve
