@tool
class_name BalanceRopePath
extends RefCounted

const ROPE_RADIUS := 0.048
const POST_CLEARANCE := 0.43
const MIN_SPAN := 1.25
const MAX_GRADE := 0.26
const MAX_TURN := deg_to_rad(135.0)
const SAMPLE_SPACING := 0.10
const GRIP_REACH_DISTANCE := 0.23
const BEND_EXIT_DISTANCE := 0.34

class Bend:
	var start: float
	var end: float
	var center: Vector3
	var turn: float
	var grip_height: float

var points := PackedVector3Array()
var distances := PackedFloat32Array()
var bends: Array[Bend] = []
var length := 0.0


static func validation_error(anchors: PackedVector3Array) -> String:
	for i in range(1, anchors.size()):
		var offset := anchors[i] - anchors[i - 1]
		var horizontal := Vector2(offset.x, offset.z).length()
		if horizontal < MIN_SPAN:
			return "Move the posts at least %.2f m apart." % MIN_SPAN
		if absf(offset.y) > horizontal * MAX_GRADE:
			return "Bring the rope attachments closer in height."
		if i >= 2 and absf(_axis(anchors[i - 2], anchors[i - 1]).signed_angle_to(
			_axis(anchors[i - 1], anchors[i]), Vector3.UP
		)) > MAX_TURN:
			return "Open the turn to give the actor room around the post."
	return ""


func build(anchors: PackedVector3Array, grip_heights: PackedFloat32Array) -> void:
	points.clear()
	distances.clear()
	bends.clear()
	length = 0.0
	if anchors.size() < 2 or not validation_error(anchors).is_empty():
		return
	var axes: Array[Vector3] = []
	for i in range(1, anchors.size()):
		axes.append(_axis(anchors[i - 1], anchors[i]))
	var turns := PackedFloat32Array()
	turns.resize(anchors.size())
	var sides := PackedFloat32Array()
	sides.resize(anchors.size())
	for i in range(1, anchors.size() - 1):
		turns[i] = axes[i - 1].signed_angle_to(axes[i], Vector3.UP)
		sides[i] = signf(turns[i]) if absf(turns[i]) > 0.005 else 0.0
	# Keep straight sections on the same side as the nearest preceding turn.
	var side := 1.0
	for i in range(1, anchors.size() - 1):
		if sides[i] != 0.0:
			side = sides[i]
			break
	for i in sides.size():
		if sides[i] != 0.0:
			side = sides[i]
		sides[i] = side

	for i in axes.size():
		var right := axes[i].cross(Vector3.UP)
		var start := anchors[i] + right * sides[i] * POST_CLEARANCE
		var end := anchors[i + 1] + right * sides[i + 1] * POST_CLEARANCE
		_append_span(start, end)
		if i + 1 < axes.size() and absf(turns[i + 1]) > 0.005:
			_append_bend(anchors[i + 1], end, turns[i + 1], grip_heights[i + 1])


func at(distance: float) -> Vector3:
	var offset := clampf(distance, 0.0, length)
	var index := clampi(distances.bsearch(offset), 1, points.size() - 1)
	var fraction := inverse_lerp(distances[index - 1], distances[index], offset)
	return points[index - 1].lerp(points[index], fraction)


func tangent_at(distance: float) -> Vector3:
	return (at(distance + 0.065) - at(distance - 0.065)).normalized()


func nearest_distance(point: Vector3) -> float:
	var best_distance_squared := INF
	var best_offset := 0.0
	for i in range(1, points.size()):
		var near := Geometry3D.get_closest_point_to_segment(point, points[i - 1], points[i])
		var distance_squared := point.distance_squared_to(near)
		if distance_squared < best_distance_squared:
			best_distance_squared = distance_squared
			best_offset = distances[i - 1] + points[i - 1].distance_to(near)
	return best_offset


func bend_at(distance: float, margin: float) -> Bend:
	for bend in bends:
		if distance >= bend.start - margin and distance <= bend.end + margin:
			return bend
	return null


func _append_span(start: Vector3, end: Vector3) -> void:
	var distance := start.distance_to(end)
	var steps := maxi(1, ceili(distance / SAMPLE_SPACING))
	var sag := minf(distance * 0.014, 0.10)
	for i in range(steps + 1):
		var fraction := float(i) / steps
		var point := start.lerp(end, fraction)
		point.y -= sag * pow(sin(PI * fraction), 2.0)
		_append_point(point)


func _append_bend(center: Vector3, start: Vector3, turn: float, grip_height: float) -> void:
	var bend := Bend.new()
	bend.start = length
	bend.center = center
	bend.turn = turn
	bend.grip_height = grip_height
	var steps := maxi(2, ceili(absf(turn) * POST_CLEARANCE / 0.045))
	var radius := start - center
	for i in range(1, steps + 1):
		_append_point(center + radius.rotated(Vector3.UP, turn * float(i) / steps))
	bend.end = length
	bends.append(bend)


func _append_point(point: Vector3) -> void:
	if not points.is_empty():
		var distance := points[-1].distance_to(point)
		if distance < 0.0001:
			return
		length += distance
	points.append(point)
	distances.append(length)


static func _axis(from: Vector3, to: Vector3) -> Vector3:
	var offset := to - from
	offset.y = 0.0
	return offset.normalized()
