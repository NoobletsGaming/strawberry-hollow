class_name ChibiStrideState
extends RefCounted

## Per-presenter stride and body weight derived from resolved motion.
## At phase 0 the left foot makes contact and at 0.5 the right foot does.

const MIN_TRAVEL_SPEED := 0.03
const WEIGHT := 0.2
const ACCELERATION_AT_FULL_WEIGHT := 24.0
const LEAN_RESPONSE := 14.0

var phase := 0.0
## Monotonic normalized gait time; only actor reset clears it.
var phase_total := 0.0
## Right and forward lean, as normalized weights. A value of 1 is full lean.
var lean := Vector2.ZERO
## Signed right-leg load. Negative values load the left side.
var support := 0.0
## Intensity of slowing along the previously resolved direction of travel.
var braking := 0.0

var _previous_velocity := Vector2.ZERO
var _had_stride := false


func update(state: ShCharacterSnapshot, delta: float, cycle_distance: float) -> void:
	if state.was_reset:
		reset()
		return
	if delta <= 0.0:
		return
	var stride_allowed := state.grounded and not state.sliding and not state.rolling
	var lean_target := Vector2.ZERO
	var support_target := 0.0
	var brake_target := 0.0
	if stride_allowed and state.speed > MIN_TRAVEL_SPEED and cycle_distance > 0.0:
		phase_total += state.local_travel.length() / cycle_distance
		phase = fposmod(phase_total, 1.0)
		support_target = -cos(phase * TAU) * minf(state.speed / 1.8, 1.0) * WEIGHT
	if stride_allowed and _had_stride:
		# Re-express the previous velocity in the new facing frame so an
		# in-place change of heading does not read as a sideways impulse.
		var previous := _previous_velocity.rotated(-state.yaw_delta)
		var acceleration := (state.local_velocity - previous) / delta
		lean_target = (acceleration / ACCELERATION_AT_FULL_WEIGHT).limit_length() * WEIGHT
		brake_target = clampf(
			-acceleration.dot(previous.normalized()) / ACCELERATION_AT_FULL_WEIGHT, 0.0, 1.0
		)
	var blend := 1.0 - exp(-LEAN_RESPONSE * delta)
	lean = lean.lerp(lean_target, blend)
	support = lerpf(support, support_target, blend)
	braking = lerpf(braking, brake_target, blend)
	_previous_velocity = state.local_velocity
	_had_stride = stride_allowed


func reset() -> void:
	phase = 0.0
	phase_total = 0.0
	lean = Vector2.ZERO
	support = 0.0
	braking = 0.0
	_previous_velocity = Vector2.ZERO
	_had_stride = false
