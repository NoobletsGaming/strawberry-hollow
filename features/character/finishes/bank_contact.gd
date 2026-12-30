extends RefCounted
## Read the posed rig and the bank surface. The caller owns movement and may
## apply the returned vertical correction after the authored pose is sampled.

var _rig: Skeleton3D
var _proxies: Array[Dictionary] = []
var _unit := 1.

func _init(rig: Skeleton3D) -> void:
	_rig = rig
	if not is_instance_valid(rig): return
	# Keep the proxy proportions relative to the imported rest skeleton.
	var head := rig.find_bone("head")
	var pelvis := rig.find_bone("pelvis")
	if head >= 0 and pelvis >= 0:
		var span := rig.get_bone_global_rest(head).origin.distance_to(rig.get_bone_global_rest(pelvis).origin)
		if span > .00001: _unit = span / .387
	# The face shell's rest bounds are centred near (0, .891, -.029).
	# The head bone is below its centre, close to the neck.
	_add("head", Vector3(0, .194, -.029), Vector3(.202, .201, .206))
	_add("spine_02", Vector3(0, .025, -.012), Vector3(.145, .15, .105))
	_add("pelvis", Vector3(0, .005, -.015), Vector3(.14, .095, .105))
	for side in ["_l", "_r"]:
		_segment("upperarm" + side, "lowerarm" + side, .052)
		_segment("lowerarm" + side, "hand" + side, .045)
		_add("hand" + side, Vector3(0, -.025, 0), Vector3.ONE * .035)
		_segment("thigh" + side, "calf" + side, .068)
		_segment("calf" + side, "foot" + side, .048)
		var foot := rig.find_bone("foot" + side)
		if foot >= 0:
			var rest := rig.get_bone_global_rest(foot).origin
			_add_at(foot, Vector3(rest.x, .035 * _unit, rest.z + .035 * _unit), Vector3(.05, .035, .11) * _unit)

func _add(bone_name: String, offset: Vector3, radius: Vector3) -> void:
	var bone := _rig.find_bone(bone_name)
	if bone >= 0:
		_add_at(bone, _rig.get_bone_global_rest(bone).origin + offset * _unit, radius * _unit)

func _add_at(bone: int, center: Vector3, radius: Vector3) -> void:
	_proxies.append({"bone":bone, "center":center, "radius":radius,
		"inverse_rest":_rig.get_bone_global_rest(bone).affine_inverse()})

func _segment(from: String, to: String, radius: float) -> void:
	var bone := _rig.find_bone(from)
	var end := _rig.find_bone(to)
	if bone < 0 or end < 0: return
	var a := _rig.get_bone_global_rest(bone).origin
	var b := _rig.get_bone_global_rest(end).origin
	for t in [.34, .72]:
		_add_at(bone, a.lerp(b, t), Vector3.ONE * radius * _unit)

## The bank transform is upright and uniformly scaled. The height callback
## takes bank-local X and Z and returns bank-local Y. The returned point and
## gap are in world space. No bones or nodes are changed.
func support(bank: Transform3D, height: Callable) -> Dictionary:
	var best := {"gap":INF, "point":Vector3.INF, "bone":StringName()}
	if not is_instance_valid(_rig) or not height.is_valid(): return best
	var inv := bank.affine_inverse()
	var normal_to_world := bank.basis.inverse().transposed()
	for proxy: Dictionary in _proxies:
		var bone: int = proxy.bone
		var xform: Transform3D = _rig.global_transform * _rig.get_bone_global_pose(bone) * proxy.inverse_rest
		var center: Vector3 = proxy.center
		var radius: Vector3 = proxy.radius
		var local := inv * (xform * center)
		var h := float(height.call(local.x, local.z))
		var dx := (float(height.call(local.x + .04, local.z)) - h) / .04
		var dz := (float(height.call(local.x, local.z + .04)) - h) / .04
		var normal := (normal_to_world * Vector3(-dx, 1., -dz)).normalized()
		# Support point of an oriented ellipsoid along the bank normal.
		var dir := xform.basis.transposed() * -normal
		var extent := radius * radius * dir / maxf(.000001, (radius * dir).length())
		var point := xform * (center + extent)
		var q := inv * point
		var floor_point := bank * Vector3(q.x, float(height.call(q.x, q.z)), q.z)
		var gap := point.y - floor_point.y
		if gap < float(best.gap):
			best = {"gap":gap, "point":point, "bone":_rig.get_bone_name(bone)}
	return best

## Slide and landing may settle onto the soil. The root grab and step keep
## their own hand/sole anchors. During the tumble, only prevent penetration.
static func contact_weight(t: float) -> float:
	if t < 1.8:
		return smoothstep(0., .12, t) * (1. - smoothstep(1.33, 1.8, t))
	if t < 3.62: return 0.
	if t < 5.2: return smoothstep(3.62, 3.85, t)
	return 1. - smoothstep(6.1, 6.85, t)

func correction(bank: Transform3D, height: Callable, t: float) -> float:
	var weight := contact_weight(t)
	if weight <= 0. or not is_instance_valid(_rig): return 0.
	var contact := support(bank, height)
	var gap := float(contact.gap)
	if not is_finite(gap): return 0.
	# In flight a positive gap is intentional. Settle only near the landing.
	var settle := 1.
	if t < 5.2 and t >= 3.62:
		settle = smoothstep(4.97, 5.2, t)
	var delta := -gap if gap < 0. else -gap * settle
	var limit := .10 * _unit * _rig.global_basis.get_scale().y
	return clampf(delta, -limit, limit) * weight
