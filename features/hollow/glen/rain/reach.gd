extends "res://features/hollow/moss/labour/hands.gd"
## A damp stalk yields a little between the palms. The same modifier can
## take a stone or cup. The two arm targets always come from visible props.
var _owner: Node3D
var _pivot: Node3D
var _prior := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _scale := Vector3.ONE
var _feet := Transform3D.IDENTITY
var _before := true
var _t := 0.0
var _approach := .45
var _grips: Array[Vector3] = []
var _fingers := [Vector3.BACK,Vector3.BACK]
var _normals := [Vector3.UP,Vector3.UP]
var _amounts := [0.0,0.0]
var _gaze := Vector3.INF
var _bow := 0.0
var _lean := 0.0
var _palm_error := [INF,INF]
var _contacts := [Vector3.INF,Vector3.INF]
var _shoulders := [Vector3.INF,Vector3.INF]
var _head := Vector3.INF
var _face: Node
var _controls := {}
var _mode := ""
var _press := .0
var _side := -1
const FEATURES := ["Happy","BrowUpL","LookLeft","LookRight","BlinkL","BlinkR"]

func begin(host: Node3D,verb: String,side: int) -> void:
	_owner = host
	_mode = verb
	_side = side
	meeting = host.glen.route.meeting
	_face = meeting._face
	_pivot = host.glen.day.garden.hands._pivot
	_prior = _pivot.transform
	_from = _pivot.global_transform
	_scale = _from.basis.get_scale()
	_before = _pivot.visible
	_t = .0
	_pivot.show()
	if is_instance_valid(_face):
		var old: Dictionary = _face.get("_controls")
		for name_here: String in FEATURES:
			if old.has(name_here):
				_controls[name_here] = old[name_here]
	change_stance(verb)

func change_stance(verb: String) -> void:
	var host := _owner
	_mode = verb
	_t = .0
	_from = _pivot.global_transform
	_grips.clear()
	_amounts = [.0,.0]
	var side := _side
	var spot := Vector3(.001,0,.849)
	var aim := Vector3.FORWARD
	match verb:
		"fill_leaf":
			spot = Vector3(.581,0,.593)
			aim = Vector3(-.406,.0,-1.0)
		"turn_pebble","lay_wick":
			spot = Vector3(float(side)*(.934 if verb=="turn_pebble" else .809),.0,-1.649 if verb=="turn_pebble" else -1.843)
			aim = Vector3(-float(side),0,-.2)
		"fold_skiff":
			var board := _owner.desk as Node3D
			spot = board.transform*Vector3(float(side)*.307,-board.position.y,.004)
			aim = -float(side)*board.basis.x
		"tend_sill":
			var bed: Vector3 = _owner.margins.anchor(0 if side<0 else 1)
			spot = Vector3(bed.x+.118*side,.0,bed.z-(.184 if side<0 else .113))
			aim = Vector3(0.0,0.0,1.0)
		"maple_peek":
			var hollow: Vector3 = _owner.nook.position
			var step := Vector2(96.,-38.514)
			var feet_here: float = _owner.nook.MAP.turf_height(step)-_owner.M.ORIGIN.y
			spot = Vector3(hollow.x,feet_here,hollow.z-.564)
			aim = Vector3.BACK
		"play_splash":
			spot = Vector3(-2.23,0,-5.87)
			aim = Vector3.RIGHT
	var direction := Basis.looking_at(-aim.normalized(),Vector3.UP)
	var goal := _owner.global_basis.orthonormalized()*direction*Basis.from_scale(_scale)
	var seat := _owner.to_global(spot)
	seat.y += _from.origin.y - host.glen.to_global(host.glen.route.traversal.local_feet).y
	_feet = Transform3D(goal,seat)
	_approach = clampf(_from.origin.distance_to(_feet.origin)/1.6,.43,.86)
	if verb in ["fold_skiff","tend_sill"]:
		# A close cut to the other side of the folding mat. The hands
		# approach across the edge in the first quarter second.
		_from = _feet
		_approach = .28
		_pivot.global_transform = _feet
	active = true

func arrive() -> float:
	return _approach

func move(delta: float) -> void:
	_t += delta
	var walk := smoothstep(.0,_approach,_t)
	var stance := _from.interpolate_with(_feet,walk)
	if _mode=="maple_peek":
		# Coming up from the far side, walk in an arc beside the leaf
		# instead of stepping over the animal on the way to the grip.
		var start := _owner.to_local(_from.origin)
		var centre: Vector3 = _owner.nook.position
		var around := smoothstep(-.38,.21,start.z-centre.z)
		var toward := 1. if start.x>=centre.x else -1.
		var bend := maxf(.0,.69-absf(start.x-centre.x)*.54)*sin(PI*walk)*around
		stance.origin += _owner.global_basis.x.normalized()*(bend*toward)
	_pivot.global_transform = stance
	_owner.glen.opening.adaptive_actor.stage_walk(1.18*sin(PI*walk),delta)

func solve(gaze: Vector3,targets: Array[Vector3],amount: Vector2,squat: float,bow: float,lean := 0.0) -> void:
	_gaze = _owner.to_global(gaze)
	_grips.clear()
	for pt: Vector3 in targets:
		_grips.append(_owner.to_global(pt))
	_amounts = [amount.x,amount.y]
	_bow = bow
	_lean = lean
	crouch = squat
	weight = smoothstep(.02,_approach,_t)

func stem(strength: float,effort: float) -> void:
	var grip: Transform3D = _owner.handle.stem_hold()
	var x := grip.basis.x*.068
	var p := grip.origin+grip.basis.z*.013
	var left := p-x
	var right := p+x
	_fingers = [Vector3(.2,.29,1),Vector3(-.2,.29,1)]
	_normals = [Vector3.RIGHT,Vector3.LEFT]
	var gaze: Vector3 = grip.origin.lerp(_owner.leaf.tip(),effort*.56)
	solve(gaze,[right,left],Vector2.ONE*strength,.06*effort,.145*strength+.207*effort,.015*effort)

## Kneel by the little verge. One hand steadies a stalk from behind
## while the other settles a seed, or brushes across an open crown.
func tend(at: Vector3,stem: Vector3,effort: float,stroke: float) -> void:
	var reach := clampf(effort,.0,1.0)
	var hand := stem.lerp(at+Vector3(0,.19,-.12),1.0-reach)
	hand += Vector3(float(_side)*stroke*.010,.005,.0)
	var rest := at+Vector3(-.132*_side,.127,-.119)
	var amount := Vector2(.72,lerpf(.58,1.0,reach)) if _side<0 else Vector2(lerpf(.58,1.0,reach),.72)
	var points: Array[Vector3] = [rest,hand]
	if _side>0:
		points.reverse()
	_fingers = [Vector3(.06,-.75,1),Vector3(-.06,-.75,1)]
	_normals = [Vector3.DOWN,Vector3.DOWN]
	solve(stem,points,amount,.96+.39*reach,.26+.325*reach,-.076*_side*reach)

func maple(gaze: Vector3,targets: Array[Vector3],amount: Vector2,low: float,
		pages: bool,offering: float,side: int) -> void:
	# The leaf follows an arc. Turn the wrist with the rising stalk
	# instead of pointing down as it passes shoulder height.
	var bow := .28+.275*low+.055*offering
	var reach := .995+(.39 if pages else .69)*low
	var lean := (-.07 if side==0 else .07)*low
	var shoulder: float = targets[1-side].y-_owner.nook.position.y
	var pitch := smoothstep(.14,.5,shoulder)
	var fingertip := lerpf(-1.55,.32,pitch)
	_fingers = [Vector3(-.48,fingertip,1.),Vector3(.48,fingertip,1.)]
	_normals = [Vector3.DOWN,Vector3.DOWN]
	if pages:
		_fingers = [Vector3(.19,-.51,1.),Vector3(-.19,-.51,1.)]
		_normals = [Vector3.UP,Vector3.UP]
	solve(gaze,targets,amount,reach,bow,lean)

func stone(grip: Vector3,amount: float,pressing: bool) -> void:
	var use_left := _side < 0
	_fingers = [Vector3(.11,-.62,1),Vector3(-.11,-.62,1)]
	_normals = [Vector3.DOWN,Vector3.DOWN]
	var arm := Vector2(0.0,amount) if use_left else Vector2(amount,0.0)
	solve(grip,[grip,grip],arm,.31*amount if pressing else .32*amount,(.34 if pressing else .49)*amount)

func gazing() -> Vector3:
	return _owner.to_local(_head) if _head.is_finite() else _owner.to_local(_feet.origin)+Vector3.UP*.74

func contact(i: int) -> float:
	return _palm_error[i]

func _process_modification_with_delta(delta: float) -> void:
	if not is_instance_valid(_owner) or not is_instance_valid(meeting) or weight < .001 or not _gaze.is_finite():
		return
	var rig := get_skeleton()
	if not rig or not active:
		return
	if crouch > .0001:
		_squat(rig)
	var head := rig.find_bone("head")
	var dir := rig.to_local(_gaze)-rig.get_bone_global_pose(head).origin-Vector3.UP*.125
	var yaw := clampf(atan2(dir.x,dir.z),-1.02,1.02)*weight
	var pitch := clampf(atan2(-dir.y,Vector2(dir.x,dir.z).length()),-.50,.57)*weight
	if _mode in ["fold_skiff","tend_sill","maple_peek"]:
		pitch = minf(pitch,.227)
	if _mode in ["tend_sill","maple_peek"]:
		# A flower or leaf is almost under her chin. Let her eyes follow the
		# petals without twisting her head round as a shoot bends.
		yaw = clampf(yaw,-.40,.47)
	var bow := _bow+.018*sin(_t*3.4)*weight
	meeting._turn(rig,"spine_01",Vector3.RIGHT,bow*.65)
	meeting._turn(rig,"spine_02",Vector3.RIGHT,bow*.35)
	meeting._turn(rig,"spine_02",Vector3.BACK,_lean)
	meeting._turn(rig,"spine_01",Vector3.UP,yaw*.22)
	meeting._turn(rig,"head",Vector3.RIGHT,pitch-.78*bow)
	meeting._turn(rig,"head",Vector3.UP,.68*yaw)
	meeting._turn(rig,"head",Vector3.BACK,-_lean+.042*weight*sin(_t*3.8))
	_head = rig.to_global(rig.get_bone_global_pose(head).origin+Vector3.UP*.126)
	clasp = .24 if _mode=="fold_skiff" else .86
	for index in _grips.size():
		if _amounts[index] < .0001:
			continue
		var side := "_r" if index==0 else "_l"
		var local := rig.to_local(_grips[index])
		_hand(rig,side,local,_fingers[index],_normals[index],-1.0 if index==0 else 1.0,_amounts[index])
		if _palms.has(side):
			var palm: Transform3D = _palms[side]
			var actual := rig.get_bone_global_pose(rig.find_bone("hand"+side))*palm.origin
			_palm_error[index] = actual.distance_to(local)
			_contacts[index] = _owner.to_local(rig.to_global(actual))
			var shoulder := rig.get_bone_global_pose(rig.find_bone("upperarm"+side)).origin
			_shoulders[index] = _owner.to_local(rig.to_global(shoulder))
	if _mode=="tend_sill":
		_owner.play.margin.show_hand(_contacts[1 if _side<0 else 0])
	if is_instance_valid(_face) and _face.has_method("set_control"):
		_face.set_control("BrowUpL",.3*weight)
		_face.set_control("Happy",(.24+clampf(_bow,.0,.36))*weight)
		_face.set_control("LookLeft",maxf(.0,yaw)*.37)
		_face.set_control("LookRight",maxf(.0,-yaw)*.37)
		_face.advance_face(delta)

func finish() -> void:
	active = false
	if is_instance_valid(_pivot):
		_pivot.transform = _prior
		_pivot.visible = _before
	if is_instance_valid(_face) and _face.has_method("clear_control"):
		for field: String in FEATURES:
			if _controls.has(field):
				_face.set_control(field,_controls[field])
			else:
				_face.clear_control(field)
		_face.advance_face(0.0)
	_owner = null
	queue_free()

func scoop(frame: Transform3D,amount: float,lifted: float) -> void:
	var cup := _owner.bowl as Node3D
	var handle: Vector3 = cup.grip_pose().origin
	var palm := frame*Vector3(.026,handle.y-.038,handle.z-.008)
	var brace := frame*Vector3(-.027,handle.y+.008,handle.z-.001)
	_fingers = [Vector3(.21,lerpf(-.5,.61,lifted),1),Vector3(-.23,lerpf(-.46,.65,lifted),1)]
	_normals = [Vector3.RIGHT,Vector3.LEFT]
	var look := frame*Vector3(.0,.142,-.081)
	solve(look,[palm,brace],Vector2.ONE*amount,.87*amount*(1.0-lifted),(.61-.51*lifted)*amount,.04*lifted)

## One palm holds the paper while the other slides up to the bow.
## The resting side of the boat stays clear of the moving flap.
func creasing(frame: Transform3D,amount: float,release := -1.0) -> void:
	var strength := smoothstep(.04,.30,_t)*(1.0-smoothstep(.23,.39,release))
	var long_fold := sin(PI*clampf(amount*4.0,.0,1.0))
	var pinch_here := smoothstep(.21,.42,amount)*(1.0-smoothstep(.43,.62,amount))
	var up := smoothstep(.53,.75,amount)
	var stitch := smoothstep(.73,.92,amount)*(1.0-smoothstep(.92,1.0,amount))
	var advance := smoothstep(-.01,.24,release)
	var side := float(_side)
	var bow := Vector3(side*(.092-.022*long_fold+.080*up-.060*stitch),
		.015+.067*up+.012*pinch_here+.008*stitch,
		.091+.069*long_fold+.102*pinch_here+.065*stitch)
	var aft := Vector3(side*(.091-.028*long_fold+.081*up),.016+.067*up,-.102-.047*long_fold)
	var first := frame*(bow if side<0 else aft)
	var second := frame*(aft if side<0 else bow)
	_fingers = [Vector3(.17,-.17,1),Vector3(-.17,-.17,1)]
	_normals = [Vector3.DOWN,Vector3.DOWN]
	solve(frame*Vector3(.0,.025,.075*pinch_here),[first,second],Vector2.ONE*strength,
		(.035-.03*up)*strength, (.122-.087*up+.042*advance)*strength, .023*side*pinch_here)

func step_up(at: float,walking: float,delta: float) -> void:
	if at<=.0:
		return
	var frame := _feet
	var stage: Vector3 = _owner.leaf.seat_stance().origin
	var start := _owner.to_local(_feet.origin)
	stage += Vector3(-.016,start.y,-.048)
	var goal := _owner.to_global(stage)
	frame.origin = _feet.origin.lerp(goal,at)+Vector3.UP*(.023*sin(PI*at))
	_pivot.global_transform = frame
	_owner.glen.opening.adaptive_actor.stage_walk(walking,delta)
