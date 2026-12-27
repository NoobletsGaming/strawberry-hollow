extends Node3D
## A single flax end. The last stretch is finer where the fibres are teased apart.
const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const BED := Vector3(15.88, 2.20, -32.10)
var _kit := KIT.new()
var _links: Array[Node3D] = []


func _ready() -> void:
	for i in 28:
		_links.append(_kit.rod(self, Vector3.ZERO, Vector3.UP, 0.0065,
			"f6c470" if i % 3 else "d39447"))
	hide()


func draw_end(held: Vector3, knot: Vector3, bow: Vector3, strength: float, tie := false) -> void:
	visible = strength > 0.01 and held.distance_squared_to(knot) > 0.0003
	if not visible:
		return
	var a := to_local(held)
	var b := to_local(knot)
	var around := tie and (a.x - BED.x) * (b.x - BED.x) < 0.0
	var previous := a
	for i in _links.size():
		var t := float(i + 1) / float(_links.size())
		var point := a.lerp(b, t) + bow * (4.0 * t * (1.0 - t))
		if around:
			point = _rim(a, b, bow, t)
		_kit.stretch(_links[i], previous, point, strength * lerpf(0.008, 0.0047, t))
		previous = point


func _rim(a: Vector3, b: Vector3, bow: Vector3, t: float) -> Vector3:
	# The loose end travels along the front lip, low under the paws.
	# Turn beside the tail before coming back up the far post.
	var side := signf(a.x - BED.x)
	var lip := Vector3(0.49 * side, 0.303, 0.421)
	var sway := bow * 0.28
	var start := BED + lip + sway
	var end := BED + Vector3(-lip.x, lip.y, lip.z)
	if t < 5.0 / 14.0:
		var outside := BED + Vector3(0.70 * side, 0.345, 0.24)
		if a.z > BED.z + 0.32:
			outside = a.lerp(start, 0.72) + Vector3.BACK * 0.07
		return a.bezier_interpolate(a.lerp(outside, 0.5) + sway, outside, start, t * 2.8)
	if t < 10.0 / 14.0:
		var bend := Vector3(0.24 * side, -0.049, 0.204)
		return start.bezier_interpolate(start + Vector3(-bend.x, bend.y, bend.z),
			end + bend, end, t * 2.8 - 1.0)
	return end.bezier_interpolate(end + Vector3(-0.092 * side, 0.026, -0.084),
		b + Vector3(-0.025 * side, -0.054, 0.19), b, (t * 14.0 - 10.0) * 0.25)
