class_name ShTwoBoneIK
extends RefCounted

## Analytical 2-bone IK solver in a common space (law of cosines + pole projection + bounded protraction).


static func quaternion_from_to(from_dir: Vector3, to_dir: Vector3) -> Quaternion:
	var f_len := from_dir.length()
	var t_len := to_dir.length()
	if f_len < 1e-6 or t_len < 1e-6:
		return Quaternion.IDENTITY
	var f := from_dir / f_len
	var t := to_dir / t_len
	var d := clampf(f.dot(t), -1.0, 1.0)
	if d > 0.999999:
		return Quaternion.IDENTITY
	if d < -0.999999:
		var ortho := Vector3.UP if absf(f.y) < 0.9 else Vector3.RIGHT
		var axis := f.cross(ortho).normalized()
		return Quaternion(axis, PI)
	var axis := f.cross(t)
	var s := sqrt((1.0 + d) * 2.0)
	return Quaternion(axis.x / s, axis.y / s, axis.z / s, s * 0.5).normalized()


static func basis_from_forward_up(forward: Vector3, up: Vector3) -> Basis:
	var f := forward.normalized()
	var u := up.normalized()
	var r := f.cross(u)
	if r.length_squared() < 1e-8:
		var fallback := Vector3.RIGHT if absf(f.x) < 0.9 else Vector3.FORWARD
		r = f.cross(fallback)
	r = r.normalized()
	u = r.cross(f).normalized()
	return Basis(r, u, -f).orthonormalized()


static func solve_chain(
	upper: Transform3D,
	lower: Transform3D,
	tip: Transform3D,
	target_pos: Vector3,
	pole_dir: Vector3,
	max_protraction: float = 0.0
) -> Dictionary:
	var a := upper.origin
	var b := lower.origin
	var c := tip.origin

	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	if l1 < 1e-5 or l2 < 1e-5:
		return {"upper": upper, "lower": lower, "tip": tip, "protraction": 0.0, "clamped": false}

	var to_target := target_pos - a
	var raw_dist := to_target.length()
	var dir := to_target / raw_dist if raw_dist > 1e-6 else Vector3.DOWN

	var protraction := 0.0
	if max_protraction > 0.0:
		var excess := maxf(0.0, raw_dist - (l1 + l2) + 0.0002)
		protraction = minf(excess, max_protraction)
		if protraction > 0.0:
			var offset := dir * protraction
			upper.origin += offset
			lower.origin += offset
			tip.origin += offset
			a += offset
			b += offset
			c += offset

	var min_d := absf(l1 - l2) + 0.0005
	var max_d := (l1 + l2) - 0.0005
	var remaining := (target_pos - a).length()
	var clamped := remaining > max_d or remaining < min_d
	var d := clampf(remaining, min_d, max_d)
	var along := (d * d + l1 * l1 - l2 * l2) / (2.0 * d)
	var perp_len := sqrt(maxf(0.0, l1 * l1 - along * along))

	var pole_proj := pole_dir - dir * pole_dir.dot(dir)
	if pole_proj.length_squared() < 1e-8:
		var cur_bend := (b - a) - dir * (b - a).dot(dir)
		if cur_bend.length_squared() > 1e-8:
			pole_proj = cur_bend
		else:
			pole_proj = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
	pole_proj = pole_proj.normalized()

	var joint_pos := a + dir * along + pole_proj * perp_len

	var q_upper := quaternion_from_to(b - a, joint_pos - a)
	var rot_upper := Basis(q_upper)
	var new_upper := Transform3D((rot_upper * upper.basis).orthonormalized(), a)

	var new_lower_origin := joint_pos
	var new_lower_basis := (rot_upper * lower.basis).orthonormalized()
	var carried_tip_origin := a + rot_upper * (c - a)
	var carried_tip_basis := (rot_upper * tip.basis).orthonormalized()

	var q_lower := quaternion_from_to(carried_tip_origin - new_lower_origin, target_pos - new_lower_origin)
	var rot_lower := Basis(q_lower)
	var new_lower := Transform3D((rot_lower * new_lower_basis).orthonormalized(), new_lower_origin)
	var final_tip_origin := new_lower_origin + rot_lower * (carried_tip_origin - new_lower_origin)
	var final_tip_basis := (rot_lower * carried_tip_basis).orthonormalized()
	var new_tip := Transform3D(final_tip_basis, final_tip_origin)

	return {
		"upper": new_upper,
		"lower": new_lower,
		"tip": new_tip,
		"protraction": protraction,
		"clamped": clamped,
	}


static func apply_chain_to_skeleton(
	skeleton: Skeleton3D,
	upper_idx: int,
	lower_idx: int,
	tip_idx: int,
	solved: Dictionary,
	override_tip_basis: Basis = Basis.IDENTITY,
	use_override_tip_basis: bool = false
) -> void:
	var new_upper: Transform3D = solved["upper"]
	var new_lower: Transform3D = solved["lower"]
	var new_tip: Transform3D = solved["tip"]
	var protraction: float = solved.get("protraction", 0.0)

	var upper_parent := skeleton.get_bone_parent(upper_idx)
	var upper_parent_global := skeleton.get_bone_global_pose(upper_parent) if upper_parent >= 0 else Transform3D.IDENTITY
	var upper_local := upper_parent_global.affine_inverse() * new_upper
	skeleton.set_bone_pose_rotation(upper_idx, upper_local.basis.orthonormalized().get_rotation_quaternion())
	if protraction > 0.0:
		skeleton.set_bone_pose_position(upper_idx, upper_local.origin)

	var lower_local := new_upper.affine_inverse() * new_lower
	skeleton.set_bone_pose_rotation(lower_idx, lower_local.basis.orthonormalized().get_rotation_quaternion())

	if use_override_tip_basis:
		new_tip.basis = override_tip_basis.orthonormalized()
	var tip_local := new_lower.affine_inverse() * new_tip
	skeleton.set_bone_pose_rotation(tip_idx, tip_local.basis.orthonormalized().get_rotation_quaternion())
