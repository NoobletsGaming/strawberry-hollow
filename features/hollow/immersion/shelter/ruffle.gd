extends RefCounted
## A quiet, one-sided shelter gesture. Call after the wren's ordinary pose.
## Use one helper per bird, and release it when the gesture ends or is interrupted.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")

var _wing: Node3D
var _base := Basis.IDENTITY
var _applied := Basis.IDENTITY


## Undo only our own change. A newer ordinary pose must never be overwritten.
func release() -> void:
	if is_instance_valid(_wing) and _wing.basis.is_equal_approx(_applied):
		_wing.basis = _base
	_wing = null


## Side is -1 or +1 in bird space. Cover is 0..1 and shake is -1..1.
## Returns the outer primary's tip in bird-local space, or INF for invalid input.
## Gaze and posture gates soften the gesture near the head and during pecks.
func pose(bird: WREN, side: int, cover: float, shake: float) -> Vector3:
	release()
	if not is_instance_valid(bird) or side not in [-1, 1] or not is_finite(cover) or not is_finite(shake):
		return Vector3.INF
	if bird._wings.size() != 2 or bird._wing_surfaces.size() != 2 or not bird._body or not bird._head:
		return Vector3.INF
	var index := 0 if side < 0 else 1
	var wing: Node3D = bird._wings[index]
	var parameters: Vector4 = bird._wing_surfaces[index].get_instance_shader_parameter(&"wing_pose")
	var head: Vector3 = bird._head.rotation
	var body: Vector3 = bird._body.rotation
	var gaze_room := (1.0 - smoothstep(0.58, 0.78, absf(head.y))) * \
		(1.0 - smoothstep(0.30, 0.48, absf(head.x)))
	var body_room := (1.0 - smoothstep(0.12, 0.24, absf(body.x))) * \
		(1.0 - smoothstep(0.0, 0.04, parameters.x))
	var amount := clampf(cover, 0.0, 1.0) * gaze_room * body_room
	var flick := clampf(shake, -1.0, 1.0) * amount
	if amount > 0.0001:
		_base = wing.basis
		# Open the vane out to the side, then let its tip fall just below
		# the bill. The outer feather remains attached at the same shoulder.
		var roll := Basis(Vector3.BACK, float(side) * (1.40 * amount + 0.08 * flick))
		var lift := Basis(Vector3.RIGHT, 0.10 * amount - 0.052 * flick)
		var flare := Basis(Vector3.UP, float(side) * (1.50 * amount + 0.065 * flick))
		# Turn the vane slightly around its own shoulder-to-tip axis. This
		# presents the feather edges without shifting the primary's drip point.
		var axis := Vector3(float(side) * 0.004, -0.105, 0.790).normalized()
		var vane := Basis(axis, float(side) * (-0.38 * amount - 0.045 * flick))
		wing.basis = _base * flare * lift * roll * vane
		_wing = wing
		_applied = wing.basis
	# This point is the tip of the first long primary in the wren's mesh.
	# Match the wing shader's displacement if a normal flight pose is active.
	var tip := Vector3(float(side) * 0.004, -0.105, 0.790)
	var tip_weight := smoothstep(0.34, 0.80, tip.z)
	var outer := smoothstep(0.02, 0.70, tip.z)
	var down := parameters.y
	var expansion := parameters.x * outer * (0.23 + 1.15 * down)
	var lag := parameters.w * parameters.x * (2.0 * down - 1.0) * 0.070
	var sweep := parameters.x * (0.016 + 0.025 * (1.0 - down))
	var drag := parameters.x * (0.018 + 0.028 * (1.0 - down))
	var chord := tip.y + 0.20 * tip.z - 0.015
	tip.x += tip_weight * tip_weight * lag
	tip.y += chord * expansion + tip_weight * tip_weight * sweep
	tip.z -= tip_weight * tip_weight * drag
	var point := wing.transform * tip
	var ancestor: Node = wing.get_parent()
	while ancestor != bird and ancestor is Node3D:
		point = (ancestor as Node3D).transform * point
		ancestor = ancestor.get_parent()
	return point if ancestor == bird else Vector3.INF
