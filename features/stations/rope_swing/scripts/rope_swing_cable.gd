extends RefCounted

## A tension-only cable, in station-local space. The gantry is always pinned.
const POINT_COUNT := 11
const LAST_POINT := POINT_COUNT - 1
const CONSTRAINT_PASSES := 20
const MAX_STEP := 1.0 / 120.0
const HANDLE_INVERSE_MASS := 0.35
const RIDER_SLACK := 1.004
const FREE_DAMPING := 1.15
const RIDDEN_DAMPING := 3.0

var points := PackedVector3Array()
var _previous := PackedVector3Array()
var _segment_length: float


func _init(hanging_end: Vector3) -> void:
	_segment_length = hanging_end.length() / float(LAST_POINT)
	points.resize(POINT_COUNT)
	for i in POINT_COUNT:
		points[i] = hanging_end * (float(i) / LAST_POINT)
	_previous = points.duplicate()


func advance(delta: float, gravity: Vector3, ridden: bool, ridden_end: Vector3) -> void:
	var substeps := maxi(1, ceili(delta / MAX_STEP - 0.00001))
	var step := delta / substeps
	var drag := exp(-(RIDDEN_DAMPING if ridden else FREE_DAMPING) * step)
	var acceleration := gravity * step * step
	var start_end := points[LAST_POINT]
	var last_free := LAST_POINT - 1 if ridden else LAST_POINT
	# A little slack lets the loaded cable bend while the rider follows the existing arc.
	var length_limit := _segment_length * (RIDER_SLACK if ridden else 1.0)

	for substep in substeps:
		for i in range(1, last_free + 1):
			var current := points[i]
			points[i] += (current - _previous[i]) * drag + acceleration
			_previous[i] = current
		if ridden:
			# Preserve the driven endpoint's velocity for the first step after release.
			_previous[LAST_POINT] = points[LAST_POINT]
			points[LAST_POINT] = start_end.lerp(ridden_end, float(substep + 1) / substeps)
		for pass_index in CONSTRAINT_PASSES:
			for segment in LAST_POINT:
				var end := segment + 1 if pass_index % 2 == 0 else LAST_POINT - segment
				_limit_length(end, length_limit, ridden)


func _limit_length(end: int, length_limit: float, ridden: bool) -> void:
	var start := end - 1
	var separation := points[end] - points[start]
	var length_squared := separation.length_squared()
	if length_squared <= length_limit * length_limit:
		return
	var length := sqrt(length_squared)
	var start_weight := 0.0 if start == 0 else 1.0
	var end_weight := 1.0
	if end == LAST_POINT:
		end_weight = 0.0 if ridden else HANDLE_INVERSE_MASS
	var correction := separation * ((length - length_limit) / (length * (start_weight + end_weight)))
	points[start] += correction * start_weight
	points[end] -= correction * end_weight
