extends RefCounted
## Read the posed rig and the bank surface. The caller owns movement and may
## apply the returned vertical correction after the authored pose is sampled.

var _rig: Skeleton3D
var _proxies: Array[Dictionary] = []
var _shoes: Array[Dictionary] = []
var _unit := 1.

## The turned toe is wider than the heel. Offsets measured on the everyday
## sole mesh, relative to the ankle in the native skeleton's rest frame.
static func shoe_contour(left: bool) -> PackedVector3Array:
	var side := 1. if left else -1.
	return PackedVector3Array([
		Vector3(-.006 * side, -.094, -.078), Vector3(.049 * side, -.094, -.058),
		Vector3(-.060 * side, -.094, -.040), Vector3(.084 * side, -.094, .008),
		Vector3(-.059 * side, -.094, .083), Vector3(.105 * side, -.094, .091),
		Vector3(-.020 * side, -.094, .144), Vector3(.083 * side, -.094, .144),
		Vector3(.046 * side, -.094, .160), Vector3(.054 * side, -.086, .167)
	])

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
	# The crown and the gathered hair behind the goggle strap meet the
	# ground first. Allow a little compression in the soft outside layer.
	_add("head", Vector3(0, .160, -.094), Vector3(.29, .196, .260))
	_add("head", Vector3(0, .326, -.168), Vector3(.244, .174, .166))
	_add("spine_02", Vector3(0, .025, -.012), Vector3(.145, .15, .105))
	# The rolled hood bears the load on the moss. On the incline the
	# lower end of the scarf touches first, to one side of the seam.
	_add("spine_02", Vector3(0, .091, -.121), Vector3(.15, .077, .12))
	_add("spine_02", Vector3(-.066, -.123, -.151), Vector3(.043, .041, .027))
	_add("spine_02", Vector3(-.133, -.136, -.162), Vector3(.027, .028, .025))
	_add("pelvis", Vector3(0, .005, -.015), Vector3(.14, .095, .105))
	for side in ["_l", "_r"]:
		_segment("upperarm" + side, "lowerarm" + side, .052)
		_segment("lowerarm" + side, "hand" + side, .045)
		_add("hand" + side, Vector3(0, -.025, 0), Vector3.ONE * .035)
		_segment("thigh" + side, "calf" + side, .068)
		_segment("calf" + side, "foot" + side, .048)
		var foot := rig.find_bone("foot" + side)
		if foot >= 0:
			var rest := rig.get_bone_global_rest(foot)
			var contour := shoe_contour(side == "_l")
			for i in contour.size():
				contour[i] = rest.basis.inverse() * (contour[i] * _unit)
			_shoes.append({"bone":foot, "contour":contour})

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
	for shoe in _shoes:
		var hit := _sole(shoe, bank, inv, height)
		if float(hit.gap) < float(best.gap):
			best = hit
	return best

func _sole(shoe: Dictionary, bank: Transform3D, inv: Transform3D, height: Callable) -> Dictionary:
	var bone: int = shoe.bone
	var pose := inv * _rig.global_transform * _rig.get_bone_global_pose(bone)
	var least := INF
	var hit := Vector3.ZERO
	for offset: Vector3 in shoe.contour:
		var p := pose * offset
		var gap := p.y - float(height.call(p.x, p.z))
		if gap < least:
			least = gap
			hit = p
	return {"gap":least * bank.basis.y.y, "point":bank * hit, "bone":_rig.get_bone_name(bone)}

## Meet the slope with the heel. A vertical ankle shift alone asks the
## nearly straight leg to grow longer. Project the knee's reachable arc
## onto the tangent plane, letting the heel draw in below the hips.
func _drag_target(hip: Vector3, knee: Vector3, ankle: Vector3, hit: Dictionary,
		inv: Transform3D, height: Callable) -> Vector3:
	var p: Vector3 = inv * hit.point
	var ground := float(height.call(p.x,p.z))
	var n := Vector3(ground - float(height.call(p.x + .03,p.z)), .03,
		ground - float(height.call(p.x,p.z + .03)))
	var up := (_rig.global_basis.transposed() * inv.basis.transposed() * n).normalized()
	var world_unit := _unit * _rig.global_basis.get_scale().y
	var shift := _rig.global_basis.inverse() * (Vector3.UP * (.012 * world_unit - float(hit.gap)))
	var distance := (ankle + shift - hip).dot(up)
	var reach := maxf(.001, hip.distance_to(knee) + knee.distance_to(ankle) - .003 * _unit)
	var along := sqrt(maxf(0., reach * reach - distance * distance))
	return hip + up * clampf(distance,-reach,reach) + (ankle - hip).slide(up).limit_length(along)

## Leave the palm planted. The knees take the load as the shoes sweep
## through the uphill part of the turn. No change to either leg length.
func brace(bank: Transform3D, height: Callable, weight: float, skim := 0., landing := Vector2.ZERO) -> void:
	if not is_instance_valid(_rig) or not height.is_valid():
		return
	if weight <= 0. and skim <= 0. and landing == Vector2.ZERO:
		return
	var inv := bank.affine_inverse()
	var body := _rig.find_bone("pelvis")
	if body < 0:
		return
	var forward := _rig.get_bone_global_pose(body).basis * _rig.get_bone_global_rest(body).basis.inverse() * Vector3.BACK
	var world_unit := _unit * _rig.global_basis.get_scale().y
	for shoe in _shoes:
		var foot: int = shoe.bone
		var calf := _rig.get_bone_parent(foot)
		if calf < 0: continue
		var thigh := _rig.get_bone_parent(calf)
		if thigh < 0: continue
		var left := _rig.get_bone_name(foot) == &"foot_l"
		var plant := maxf(landing.x, skim) if left else landing.y
		if plant <= 0. and weight <= 0.: continue
		var hit := _sole(shoe, bank, inv, height)
		var gap := float(hit.gap) / world_unit
		var blend := maxf(plant, weight * (1. - smoothstep(-.008, .055, gap)))
		if blend <= 0.: continue
		var ankle := _rig.get_bone_global_pose(foot)
		# Let the forward heel drag without pulling the hip off its
		# support. The other foot is still folding up behind it.
		var lift := maxf(0., .018 - gap)
		var target := ankle.origin + _rig.global_basis.inverse() * (Vector3.UP * world_unit * lift)
		if plant > 0.:
			var grounded := _drag_target(_rig.get_bone_global_pose(thigh).origin,
				_rig.get_bone_global_pose(calf).origin, ankle.origin, hit, inv, height)
			target = target.lerp(grounded, plant / blend)
		preload("res://features/character/finishes/bank_tumble_pose.gd").solve_limb(
			_rig, thigh, calf, foot, target, forward, blend, ankle.basis.orthonormalized(), true)

## Slide and landing may settle onto the soil. The root grab and step keep
## their own hand/sole anchors. During the tumble, only prevent penetration.
static func contact_weight(t: float) -> float:
	if t < 1.8:
		return smoothstep(0., .12, t) * (1. - smoothstep(1.33, 1.8, t))
	if t < 3.62: return 0.
	# The other heel crosses the slope at 3.75. Finish blending before
	# it takes the load, once the carved step has released completely.
	if t < 5.2: return smoothstep(3.62, 3.74, t)
	return 1. - smoothstep(6.1, 6.85, t)

func correction(bank: Transform3D, height: Callable, t: float, sampled := {}) -> float:
	var weight := contact_weight(t)
	if weight <= 0. or not is_instance_valid(_rig): return 0.
	var contact := support(bank, height) if sampled.is_empty() else sampled
	var gap := float(contact.gap)
	if not is_finite(gap): return 0.
	# In flight a positive gap is intentional. Settle only near the landing.
	var settle := 1.
	if t < 5.2 and t >= 3.62:
		settle = smoothstep(4.97, 5.2, t)
	var delta := -gap if gap < 0. else -gap * settle
	var limit := .10 * _unit * _rig.global_basis.get_scale().y
	return clampf(delta, -limit, limit) * weight
