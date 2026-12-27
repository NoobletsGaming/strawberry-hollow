extends "res://features/hollow/moss/labour/hands.gd"
## Same boot and calibrated palm solves as the nest. This modifier runs
## after locomotion while walking, and manually on scripted reaching steps.
const WRAP := preload("res://features/hollow/nursery/soil_sling.gd")
var task: Node
var down := 0.0
var hold := 0.0
var load_share := 0.0
var press := 0.0
var draw_cord := false
var beat := 0.0
var tall := 0.0
var rock := 0.0
var peek := 0.0
var palm_gap := Vector2.ZERO


func _process_modification_with_delta(_delta: float) -> void:
	if is_instance_valid(task) and task.phase == &"carry" and is_instance_valid(task.bloom):
		solve()


func _fingers(sign_x: float) -> Vector3:
	return Vector3(-0.31*sign_x,0.11-0.76*down,1.0)


func _palm(rig: Skeleton3D, side: String) -> Transform3D:
	if not _palms.has(side):
		_palms[side] = ChibiPosePreset.station_palm_offset(rig,StringName("hand"+side))
	return _palms[side]


func _frame(rig: Skeleton3D) -> Transform3D:
	# Fit the hanging weight to today's two shoulders. Preserve some bend
	# in both elbows even as a walking shoulder rises and swings forward.
	var basis_up := rig.global_basis.orthonormalized()
	var scale_up := rig.global_basis.get_scale().x
	var pose_l := rig.get_bone_global_pose(rig.find_bone("upperarm_l"))
	var pose_r := rig.get_bone_global_pose(rig.find_bone("upperarm_r"))
	var cradle := (pose_l.origin+pose_r.origin)*0.5
	cradle += Vector3(-0.019*tall + rock*0.006,-0.081 + 0.004*rock + breath*0.53,0.211)
	cradle.z += 0.052 / scale_up
	var roll := Basis(Vector3.BACK,0.028*rock - 0.029*tall)
	var axes := Basis.IDENTITY.slerp(roll,load_share)
	var center := rig.to_local(work).lerp(cradle,load_share)
	if load_share > 0.0001:
		# The soil line is fixed at contact. Only the suspended weight
		# follows an elbow at the end of its comfortable reach.
		var free := smoothstep(0.0,0.20,load_share)
		for repeat in 2:
			for side in ["_l","_r"]:
				var left: bool = side == "_l"
				var palm := _palm(rig,side)
				var aim := ShTwoBoneIK.basis_from_forward_up(_fingers(1.0 if left else -1.0),Vector3.UP)
				var offset := axes * (WRAP.GRIP_L if left else WRAP.GRIP_R) / scale_up
				var arm := pose_l.origin if left else pose_r.origin
				var wrist := center + offset - aim * palm.basis.inverse() * palm.origin
				var elbow := rig.get_bone_rest(rig.find_bone("lowerarm"+side)).origin.length()
				var reach := elbow + rig.get_bone_rest(rig.find_bone("hand"+side)).origin.length() - 0.003
				var gap := wrist - arm
				center += (gap.limit_length(reach)-gap) * free
	return Transform3D(basis_up*axes,rig.to_global(center))


func _palms_on(rig: Skeleton3D, frame: Transform3D) -> void:
	palm_gap = Vector2.ZERO
	for side in ["_l","_r"]:
		var left: bool = side == "_l"
		var s := 1.0 if left else -1.0
		var handle := rig.to_local(frame * (WRAP.GRIP_L if left else WRAP.GRIP_R))
		var pat := rig.to_local(work)
		var pad := 0.5 + 0.5*cos(beat + (PI if left else 0.0))
		pat.x += s * (0.148 + 0.028*pad)
		pat.y += 0.005 + 0.044*pad
		pat.z -= 0.105 + 0.036*pad
		var mix := press / maxf(0.001,press + hold)
		# A loaded cord rises in Chibi's right fist. Her other hand steadies
		# the bank as she draws it toward her. Soil work keeps an open palm.
		var pull := draw_cord and not left and press > 0.0
		if pull:
			var snug := smoothstep(-4.2,1.9,beat)
			pat += Vector3(0.015*snug,0.086+0.088*snug,-0.10*snug)
		clasp = 0.90 if pull else (1.0-mix) * 0.87
		var fingers := _fingers(s).lerp(Vector3(-0.23*s,0.03,1.0),mix)
		var normal := Vector3.UP.lerp(Vector3(-s*0.46,-1,0),mix)
		if pull:
			fingers = Vector3(0.10,-0.29,1.0)
			normal = Vector3(0.75,-0.55,0.12)
		var strength := minf(1.0,press + hold)
		_hand(rig,side,handle.lerp(pat,mix),fingers,normal,s,strength)
		if hold >= 0.99:
			var wrist := rig.get_bone_global_pose(rig.find_bone("hand"+side))
			var point := wrist * _palm(rig,side).origin
			palm_gap[0 if left else 1] = rig.to_global(point).distance_to(rig.to_global(handle))


func solve() -> void:
	var rig := get_skeleton()
	if not rig or not is_instance_valid(meeting) or not is_instance_valid(task):
		return
	if absf(step_arc) > 0.035:
		_step(rig,"_l",step_arc > 0.0)
		_step(rig,"_r",step_arc < 0.0)
	crouch = down
	if crouch > 0.001:
		_squat(rig)
	var effort := maxf(down,hold)
	var nod_down := 0.036*press*cos(beat*2.0)
	var bow := 1.175*down + 0.085*load_share + breath*effort + nod_down
	var peer := 0.19*tall*down + 0.16*peek*load_share
	meeting._turn(rig,"spine_01",Vector3.RIGHT,0.61*bow)
	meeting._turn(rig,"spine_02",Vector3.RIGHT,0.39*bow)
	meeting._turn(rig,"spine_01",Vector3.BACK,-peer*0.78)
	meeting._turn(rig,"spine_02",Vector3.BACK,-peer*0.22)
	for s: float in [1.0,-1.0]:
		var arm := "clavicle_l" if s > 0.0 else "clavicle_r"
		meeting._turn(rig,arm,Vector3.UP,-0.19*s*load_share)
		meeting._turn(rig,arm,Vector3.BACK,-0.22*s*down)
	# Tip her head past the marked petal before checking the path. For
	# a first shoot, look down into the fold of leaves instead.
	var glance := (0.19*(1.0-tall) - 0.065*tall + 0.062*rock)*load_share
	meeting._turn(rig,"head",Vector3.RIGHT,0.54*down - 0.74*bow + glance)
	meeting._turn(rig,"head",Vector3.UP,0.20*peek*load_share - 0.14*tall*down)
	meeting._turn(rig,"head",Vector3.BACK,-peer*0.88)
	var frame := _frame(rig)
	if task.phase != &"mend":
		task._show(frame,maxf(load_share,hold*0.12))
	_palms_on(rig,frame)
