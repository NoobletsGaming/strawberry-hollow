extends RefCounted
## A small answering hop on the twig. Call after the ordinary seated pose and
## actor placement each frame. The next ordinary pose restores every joint.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
# A small outward hop, a look, then a shorter hop back to the same foothold.
# The horizontal velocity changes only while the toes are on the branch.
const OUT := 0.86
const BACK := 0.70
const TURN := OUT + 0.12
const SPAN := TURN + BACK
const TAKEOFF := 0.29
const LAND := 0.68
const TRAVEL := 0.113
const TOE := Vector3(0.0, -0.037, -0.142)
const DOWN := Vector3(0.0, -1.0, 0.0)


## t is the normalized gesture time, direction is +1 or -1 along route X.
## Returns twig contact for the shadow. The visitor's stored seat is untouched.
static func pose(bird: WREN, visitor: VISITOR, t: float, direction: float) -> float:
	if not is_instance_valid(bird) or not is_instance_valid(visitor):
		return 1.0
	if not is_finite(t) or not is_finite(direction) or absf(direction) < 0.5:
		return 1.0
	if visitor.phase != VISITOR.Phase.REST or visitor.carry or visitor.peck > 0.001 or visitor.flight > 0.001:
		return 1.0
	if not bird._rig or bird._feet.size() != 2 or bird._legs.size() != 2 or t <= 0.0 or t >= 1.0:
		return 1.0

	var seconds := t*SPAN
	var home := seconds >= TURN
	var side_sign := 1.0 if direction > 0.0 else -1.0
	var sign_x := -side_sign if home else side_sign
	var duration := BACK if home else OUT
	t = clampf((seconds - (TURN if home else 0.0))/duration, 0.0, 1.0)
	var u := clampf((t - TAKEOFF) / (LAND - TAKEOFF), 0.0, 1.0)
	var offset := TRAVEL * side_sign * (1.0-u if home else u)
	var arc := 4.0 * u * (1.0 - u)
	var tuck := sin(PI * u) if u > 0.0 and u < 1.0 else 0.0
	var airborne := duration*(LAND-TAKEOFF)
	var height := (9.8*airborne*airborne/8.0) * arc
	var ready := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.18, TAKEOFF, t))
	var land := smoothstep(LAND, 0.765, t) * (1.0 - smoothstep(0.80, 1.0, t))
	var settle := smoothstep(0.81, 0.87, t) * (1.0 - smoothstep(0.88, 1.0, t))
	var route_side := bird.basis.inverse() * (Vector3.RIGHT * sign_x)
	route_side.y = 0.0
	route_side = route_side.normalized()
	var local_sign := 1.0 if route_side.x >= 0.0 else -1.0

	# Only the live transform moves. The caller places it back at visitor.feet
	# with the next ordinary pose, including when this gesture is interrupted.
	bird.position = visitor.feet + Vector3.RIGHT * offset + Vector3.UP * height
	bird._body.position.y += -0.043 * ready - 0.052 * land + 0.008 * settle
	bird._body.rotation.x += -0.075 * ready + 0.035 * tuck - 0.085 * land
	bird._head.rotation.z += local_sign * (0.035 * ready - 0.060 * tuck + 0.060 * land)
	bird._skin.set_instance_shader_parameter(&"head_turn", bird._head.rotation)
	bird._tail.rotation.x += 0.070 * ready - 0.090 * tuck + 0.075 * land - 0.025 * settle

	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var wing: Node3D = bird._wings[i]
		# Keep both folded vanes close while the feet briefly clear the bark.
		wing.basis = wing.basis * Basis(Vector3.BACK, side * (-0.115 * tuck + 0.025 * (ready + land))) * \
			Basis(Vector3.RIGHT, 0.035 * tuck)
		var foot: Node3D = bird._feet[i]
		var plant_angle := -0.075 * ready - 0.055 * land
		var plant_turn := Basis(Vector3.RIGHT, plant_angle)
		# Pivot around the front toe while crouching, leaving the grip planted.
		foot.position += TOE - plant_turn * TOE
		foot.position += route_side * (0.027 * tuck) + Vector3(side * 0.012, 0.046, 0.018) * tuck
		foot.rotation.x = plant_angle + 0.26 * tuck
		var hip: Vector3 = bird._body.transform * Vector3(side * 0.135, -0.32, 0.03)
		var span: Vector3 = foot.position - hip
		var leg: Node3D = bird._legs[i]
		leg.position = hip
		leg.basis = Basis(Quaternion(DOWN, span.normalized())) * Basis.from_scale(Vector3(1, span.length(), 1))

	# Fade the tiny shadow only as the soles clear the twig.
	return 1.0 - smoothstep(0.0, 0.025, height)
