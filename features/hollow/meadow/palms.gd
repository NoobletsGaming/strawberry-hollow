extends "res://features/hollow/moss/labour/hands.gd"
## Run the same calibrated solves as the nest, manually, after stage_walk.
## The can and the binding tool take their transforms from the solved palm.
const GRIP := Vector3(-0.059,-0.055,-0.130)
const CROSSBAR := 0.118

func _span(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a,b,p) * (1.0 - smoothstep(c,d,p))

func pose_for(task: Node3D, clip: Animation, p: float, blend: float) -> void:
	var rig := get_skeleton()
	var opening: Node = task._trip.opening
	var action: StringName = task.mode
	meeting = task._trip.meeting
	var reach := _span(p,0.075,0.224,0.776,0.93)
	var brace := reach
	var forward := Vector3(-0.072,0.56,0.218)
	var support := Vector3(0.076,0.46,0.20)
	var digits := Vector3(0.13,-0.14,1.0)
	var normal := Vector3.DOWN
	var gaze_y := 0.35
	var amount := 0.12
	var bend := 0.075
	var sway := 0.0
	crouch = 0.0
	clasp = 0.75
	match action:
		&"gather":
			# Pin the stalk below its ripe end. Roll a single grain out
			# of the ear, then bring it up to look at it.
			var pluck := _span(p,0.23,0.46,0.55,0.76)
			forward = Vector3(-0.089,0.57,0.185).lerp(Vector3(-0.073,0.668,0.302),pluck)
			forward.y += 0.072 * smoothstep(0.54,0.735,p)
			support = Vector3(0.069,0.49,0.266)
			digits = Vector3(0.38,0.19,0.91)
			normal = Vector3(0.90,0.39,-0.08)
			brace = _span(p,0.12,0.31,0.56,0.75)
			clasp = 0.22 + 0.78 * smoothstep(0.43,0.548,p)
			gaze_y = 0.644
			bend = 0.054 + 0.066 * pluck
			sway = -0.052 * pluck
		&"plant":
			var down := _span(p,0.15,0.388,0.557,0.784)
			crouch = 0.88 * down
			bend = 0.11 + 0.24 * down
			amount = 0.18
			forward = Vector3(-0.111,0.51,0.19).lerp(Vector3(-0.072,0.252,0.281),down)
			support = Vector3(0.144,0.45 - 0.20 * down,0.158)
			digits = Vector3(0.23,-0.44,0.96)
			normal = Vector3(0.68,-0.72,0.14)
			clasp = 1.0 - smoothstep(0.362,0.439,p)
			gaze_y = 0.08
		&"water":
			# Keep the bail level and raise both wrists as the can tips.
			brace = _span(p,0.151,0.224,0.775,0.847)
			var pour := _span(p,0.205,0.38,0.67,0.811)
			forward = Vector3(-0.086,0.505,0.174).lerp(Vector3(-0.117,0.594,0.219),pour)
			forward.y += 0.009 * sin(17.0 * p) * pour
			digits = Vector3(0.16,-0.15 - 0.32 * pour,0.99)
			clasp = 0.96
			gaze_y = 0.24
			bend = 0.064 + 0.034 * pour
		&"build":
			# Stand back from the thatch. Lift the binding with a split
			# reed held at the crosspiece, keeping the head above the toes.
			brace = _span(p,0.176,0.251,0.732,0.798)
			var rise := smoothstep(0.43,0.43 + 0.57 * 0.41,p)
			var press := _span(p,0.243,0.422,0.688,0.776)
			forward = Vector3(-0.059,0.526 + 0.089 * rise,0.162 + 0.067 * press)
			forward.y += 0.013 * sin(34.0 * p) * press
			gaze_y = 0.408 + 0.29 * rise
			amount = 0.045
			bend = 0.033 * press
			clasp = 0.94
	# Preserve the gait and original foot contacts. The full imported
	# pelvis track dives below this scaled soil and pulls the arm behind.
	opening.bank._blend_clip(clip,amount * blend,clip.length * clampf((p-0.102)/0.78,0.0,1.0),false)
	if crouch > 0.001:
		_squat(rig)
	var bow := bend * reach
	meeting._turn(rig,"spine_01",Vector3.RIGHT,0.69 * bow)
	meeting._turn(rig,"spine_02",Vector3.RIGHT,0.31 * bow)
	meeting._turn(rig,"spine_02",Vector3.BACK,sway)
	var eyes := rig.get_bone_global_pose(rig.find_bone("head")).origin + Vector3.UP * 0.13
	var where: Vector3 = task.focus + Vector3.UP * gaze_y
	var aim := rig.to_local(task.to_global(where)) - eyes
	var pitch := clampf(atan2(-aim.y,Vector2(aim.x,aim.z).length()),-0.18,0.48)
	meeting._turn(rig,"head",Vector3.RIGHT,pitch * reach - 0.82 * bow)
	meeting._turn(rig,"head",Vector3.UP,clampf(atan2(aim.x,aim.z),-0.55,0.55) * 0.7 * reach)
	var anchor: Transform3D = task._pivot.global_transform
	var local := rig.global_transform.affine_inverse() * anchor
	_hand(rig,"_r",local * forward,digits,normal,-1.0,reach)
	var right: Vector3 = task._hand()
	var left := local * support
	var left_digits := Vector3(-0.31,-0.41,0.86)
	var left_normal := Vector3(-0.73,-0.62,0.0)
	if action == &"water" or action == &"build":
		var second := right + task.global_basis.inverse() * anchor.basis.x * CROSSBAR
		if action == &"water":
			task._pour(right)
			if task._can.visible:
				second = task._can.transform * (GRIP + Vector3.RIGHT * CROSSBAR)
		else:
			_bind(task,right,p)
			if task._batten.visible:
				second = task._batten.transform * (Vector3.RIGHT * 0.5 * CROSSBAR)
		left = rig.to_local(task.to_global(second))
		left_digits = Vector3(-digits.x,digits.y,digits.z)
		left_normal = normal
	else:
		clasp = 0.51 if action == &"gather" else 0.037
		_seed_in_hand(task,rig,right,action,p)
	_hand(rig,"_l",left,left_digits,left_normal,1.0,brace)

func _seed_in_hand(task: Node3D, rig: Skeleton3D, right: Vector3, action: StringName, p: float) -> void:
	var seed: Node3D = task._seed
	var plant := action == &"plant"
	var size := _span(p,0.143,0.207,0.535,0.565) if plant else _span(p,0.46,0.556,0.742,0.843)
	seed.visible = size > 0.001
	if not seed.visible:
		return
	var contact: Transform3D = _palms["_r"]
	var bone := rig.get_bone_global_pose(rig.find_bone("hand_r"))
	var frame := task.global_basis.inverse() * rig.global_basis * bone.basis * contact.basis
	var pinch_at := right + frame * Vector3(0.0,0.018,-0.038)
	var release_at := clampf((p-0.406)/0.134,0.0,1.0) if plant else 0.0
	var soil: Vector3 = task.focus + Vector3.UP * 0.049
	seed.position = pinch_at.lerp(soil,release_at)
	seed.position.y = lerpf(pinch_at.y,soil.y,release_at * release_at)
	seed.basis = Basis(Vector3.RIGHT,0.42 + release_at * 2.9).scaled(Vector3.ONE * size)

func _bind(task: Node3D, hand: Vector3, p: float) -> void:
	var press_stick: Node3D = task._batten
	var size := _span(p,0.158,0.25,0.742,0.816)
	press_stick.visible = size > 0.001
	if not press_stick.visible:
		return
	var facing: Basis = task._mark.basis
	var post := Basis(Vector3.UP,-0.56)
	var outward := post.inverse() * (-facing.z)
	var rise := smoothstep(0.43,0.43 + 0.57 * 0.41,p)
	var band := Vector3(0.196 if outward.x >= 0.0 else -0.196,
		0.393 + 0.299 * rise,0.157 if outward.z >= 0.0 else -0.138)
	var touch_at: Vector3 = task.focus + post * band
	var handle := hand + facing.x * (0.5 * CROSSBAR)
	var high := handle + facing * Vector3(-0.055,0.135,0.437)
	var end := high.lerp(touch_at,_span(p,0.254,0.43,0.687,0.746))
	# Offset the shaft by half a handle, solving the horizontal angle
	# from the actual right hand so both end contacts agree.
	var ray := end - hand
	var offset := 0.5 * CROSSBAR
	var yaw := atan2(ray.x,ray.z) - asin(offset / maxf(0.06,Vector2(ray.x,ray.z).length()))
	var shaft := ray - Basis(Vector3.UP,yaw).x * offset
	var direction := Basis.looking_at(-shaft.normalized(),Vector3.UP)
	# Grow the tool into view about the palm, keeping its grip on the
	# transverse handle while the far tip follows the tightening band.
	var axes := direction.scaled_local(Vector3(size,size,size * shaft.length() / 0.50))
	press_stick.transform = Transform3D(axes,hand + axes.x * (0.5 * CROSSBAR))
