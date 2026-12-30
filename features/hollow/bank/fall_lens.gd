extends RefCounted
## The slope is measured at human scale. The actor's scale varies by 20x.
## Keep the camera by the face during the change, then let the world in.

static func view(b: Node, camera: Camera3D) -> float:
	var t: float = b.elapsed
	var who: Node3D = b._runner
	var trail = b._trail
	var scale: float = who.scale.x
	var pos := who.global_position
	var up := Vector3.UP
	var focus := pos + .55*scale*up
	var offset := Vector3(.64,.77,1.96)*scale
	var fov := 48.
	var roll := .0
	var near := .034
	if t < 2.98:
		# First the heels skid away. Keep the hands and the approaching
		# ribbon in view before the short hold at the root.
		var skid := smoothstep(.05,.69,t)
		var hand := smoothstep(1.21,1.86,t)*(1.-smoothstep(2.37,2.96,t))
		var lift := smoothstep(2.025,2.45,t)*(1.-smoothstep(2.766,2.984,t))
		var catch: Vector3 = trail.mini_point(-120,0,58)
		var chest := _joint(b,"pelvis",focus).lerp(_joint(b,"head",focus),.54)
		focus = focus.lerp(chest+Vector3(.098,.032,0)*scale,skid)
		focus = focus.lerp(chest.lerp(catch,.434)+up*scale*.024,hand)
		focus+=up*scale*.126*lift
		offset = Vector3(.76,.34,1.73).lerp(Vector3(.43,.52,1.305),hand)*scale
		fov = lerpf(47.,41.,hand)+5.96*lift
		roll = -.023*sin(PI*skid)
	elif t < 3.638:
		# Only the left shoe still has a purchase as she faces the root.
		# Hold the frayed end of the ribbon near the opposite third.
		var step := smoothstep(2.96,3.55,t)
		focus = trail.mini_point(-90.6+1.84*step,0.,39.15-1.16*step)
		var eye: Vector3 = trail.mini_point(-69.+4.9*step,-107.+4.*step,53.1+2.34*step)
		offset = eye-focus
		fov = 30.84
	elif t < 7.02:
		# Tight reaction, a single uninterrupted roll, then the first breath.
		# Using the bones keeps the horizon out of the first reaction even
		# as the actor crosses between the two world scales.
		var head := _joint(b,"head",pos+up*.69*scale)
		var body := _joint(b,"pelvis",pos+up*.33*scale)
		var roll_in := smoothstep(3.718,4.36,t)
		var rest := smoothstep(4.86,5.48,t)
		var sitting := smoothstep(5.92,6.95,t)
		focus = head.lerp(body,.412*roll_in)+up*scale*(.162-.124*roll_in+.041*sitting)
		focus += Vector3(.018,0.,.074)*scale*(1.-roll_in)
		var inverted := smoothstep(4.03, 4.216, t) * (1. - smoothstep(4.395, 4.68, t))
		focus -= up * scale * .115 * inverted
		var unit := Vector3(-.82,.139,.947).lerp(Vector3(.16,.516,1.58),roll_in)
		unit = unit.lerp(Vector3(.585,.695,1.35),rest)
		unit = unit.lerp(Vector3(.36,.287,1.578),sitting)
		offset = unit*scale
		fov = 42.8+3.6*roll_in-5.1*rest + 3.26*inverted
		focus += up*scale*.096*sin(PI*smoothstep(4.43,5.10,t))
		roll = -sin(PI*roll_in)*.173+sin(PI*rest)*.06
	elif t < 8.16:
		# Chibi sees the same ribbon at a completely different scale.
		var tilt := smoothstep(7.02,7.67,t)
		var stop := smoothstep(7.64,8.16,t)
		var eye := pos+Vector3(1.84+.228*tilt,.563-.137*tilt,.90+.17*tilt)
		offset = Vector3(2.4,-.13-.39*tilt+.127*stop,.334-.133*tilt)
		focus = eye-offset
		fov = 45.4+2.3*tilt
	elif t < 9.488:
		# Mum's little house, and her finger on four o'clock.
		var paper: Node3D = b._paper
		var beat := smoothstep(8.13,9.43,t)
		var dip := smoothstep(9.07,9.45,t)
		focus = paper.to_global(Vector3(.15-.002*beat-.013*dip,.002,.017+.041*beat-.009*dip))
		offset = paper.global_basis * Vector3(.048-.054*beat,.348-.026*beat,.102-.011*beat)
		up = -paper.global_basis.z
		# Keep the near plane above the paper and beyond her fringe.
		near = offset.length()-.083+.014*beat+.018*dip
		fov = 36.5-14.2*beat
	else:
		# Hold her reaction without text over her face or any spoken line.
		# Pull back gently as she tucks the map away and stands.
		var rise := smoothstep(9.91,11.09,t)
		var resume := smoothstep(11.25,12.,t)
		var head := _joint(b,"head",pos+.67*up)
		focus = head+Vector3(-.077,.077-.167*rise,.0)
		focus = focus.lerp(pos+up*.85,resume)
		offset = Vector3(-1.075,.189,.831).lerp(Vector3(-1.31,.167,1.38),rise)
		offset = offset.lerp(Vector3(.0,.95,2.13),resume)
		fov = lerpf(37.5,45.,rise)+14.*resume
	var aspect := camera.get_viewport().get_visible_rect().size.aspect()
	offset *= clampf((16./9.)/maxf(aspect,.33),1.,1.76)
	camera.global_transform = Transform3D(Basis.looking_at(-offset,up)*Basis(Vector3.FORWARD,roll),focus+offset)
	camera.near = near
	camera.fov = fov
	camera.make_current()
	return offset.length()

## Looking down the actual sheet. Keep the drawing and both folds within
## the quiet space between the compass and the prompt, even at 4:3.
static func paper_view(page: Transform3D, camera: Camera3D) -> void:
	var aspect := camera.get_viewport().get_visible_rect().size.aspect()
	var distance := .465 * maxf(1., 1.39 / maxf(.3, aspect))
	var offset := page.basis * Vector3(0, distance, .058)
	camera.global_transform = Transform3D(Basis.looking_at(-offset, -page.basis.z), page.origin + offset + page.basis.z * .012)
	camera.near = offset.length() - .097
	camera.fov = 32.6
	camera.make_current()


static func _joint(bank: Node, key: StringName, fallback: Vector3) -> Vector3:
	var rig: Skeleton3D = bank._rig
	if not rig:
		return fallback
	var bone := rig.find_bone(key)
	return rig.to_global(rig.get_bone_global_pose(bone).origin) if bone>=0 else fallback
