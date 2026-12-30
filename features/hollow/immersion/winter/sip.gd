extends RefCounted
## An unhurried bow at the cup. The ordinary visitor pose is already present
## when this is applied. The caller owns timing, interruption and release.
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const LENGTH := 3.68


static func apply(bird: WREN, v: VISITOR, t: float) -> Vector3:
	if not is_instance_valid(bird) or not is_instance_valid(v) or not is_finite(t):
		return Vector3.INF
	if not bird._body or not bird._head or not v.gaze.is_finite() or not is_finite(v.elapsed):
		return Vector3.INF
	for value: float in [v.peck, v.flight, v.flap, v.song, v.blink, v.crouch]:
		if not is_finite(value):
			return Vector3.INF
	t = clampf(t, 0.0, LENGTH)
	var down := smoothstep(0.12, 1.60, t)
	var rise := smoothstep(1.90, 2.42, t)
	var settle := smoothstep(2.72, 3.58, t)
	var bow := down * (1.0 - 0.26*rise) * (1.0 - settle)
	var swallow := smoothstep(2.06, 2.38, t) * (1.0 - smoothstep(2.66, 2.94, t))

	# Refresh the real pose. Reset the added yaw first so repeated calls on
	# the same frame cannot accumulate it. Flight and peck belong to the host.
	var free := 1.0 - bow
	var peck := lerpf(v.peck, 1.0, bow)
	var flight := v.flight * free
	var body := bird._body
	body.rotation.y = 0.0
	bird.pose(v.elapsed, v.gaze.x*free, v.gaze.y*free, peck, flight,
		v.flap, v.song*free, v.blink, v.crouch*free)
	body.rotation.y = 0.73*bow
	# Let the tip align over the middle of the cup before it descends the
	# last few millimetres. Suppress breath at contact to keep the depth fixed.
	var lip_clearance := 0.012*smoothstep(0.88, 0.96, bow) * (1.0 - smoothstep(0.986, 1.0, bow))
	body.position.y += lip_clearance - 0.004*sin(v.elapsed*2.7)*(1.0-flight)*bow
	bird._head.rotation.x += 0.16*swallow
	var skin: MeshInstance3D = bird._skin
	skin.set_instance_shader_parameter(&"head_turn", bird._head.rotation)

	# The feet remain on the twig. The hidden hip attachment travels a little
	# forward within the belly as it leans, avoiding a long or crossed leg.
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hip: Vector3 = body.transform * Vector3(side*0.135, -0.32, 0.03 - 0.08*bow)
		var span: Vector3 = bird._feet[i].position - hip
		bird._legs[i].position = hip
		bird._legs[i].basis = Basis(Quaternion(Vector3.DOWN, span.normalized())) * Basis.from_scale(Vector3(1, span.length(), 1))
	return bird.transform * bird.beak()
