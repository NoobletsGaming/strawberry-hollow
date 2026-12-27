extends Node3D
## Chibi's side of the exchange. The session supplies one continuous phase
## for the child, the two neighbours and the water. No private timer.
const CAST := preload("res://features/hollow/rounds/neighbours.gd")
const HANDS := preload("res://features/hollow/moss/labour/hands.gd")
const WATERING := preload("res://assets/characters/animations/clips/Farm_Watering.res")
const WELL := CAST.WELL
const MARK := CAST.OFFER
const SCOOP := Vector3(26.43,2.58,-34.83)
const PALM := Vector3(26.55,2.90,-34.65)
const CUP := Vector3(26.20,2.76,-34.60)
const EYES := CAST.PIP_HERE + Vector3.UP*0.63

var active := false
var _route: Node
var _pivot: Node3D
var _face: Node
var _rig: Skeleton3D
var _hands: HANDS
var _eye: Camera3D
var _lens: Camera3D
var _prior: Transform3D
var _from: Transform3D
var _mark: Transform3D
var _old_lens: Transform3D
var _old_near := 0.04
var _old_fov := 40.0
var _old_retry := true
var _entry: Transform3D
var _side := 1.0
var _angle := 0.0
var _turn := 0.0
var _radius := 0.0
var _mood := ""

func setup(route: Node) -> void:
	_route = route
	_pivot = route.opening.runner.get_node("AnimationPresenter").visual_pivot
	_face = route.meeting._face
	_rig = route.opening.player_skeleton()
	_eye = route.opening.gameplay_camera
	_lens = route.opening.sequence_camera

func begin(initial_progress: float) -> void:
	if active:
		return
	_prior = _pivot.transform
	_from = global_transform.affine_inverse()*_pivot.global_transform
	var aim := Vector3(-0.95,0,-0.21).normalized()
	_mark = Transform3D(Basis.looking_at(-aim,Vector3.UP),MARK)
	_mark.origin.y = _from.origin.y
	var radial := _from.origin-WELL
	var destination := MARK-WELL
	_radius = Vector2(radial.x,radial.z).length()
	_angle = atan2(radial.x,radial.z) if _radius>0.06 else atan2(destination.x,destination.z)
	_turn = angle_difference(_angle,atan2(destination.x,destination.z))
	_entry = global_transform.affine_inverse()*_eye.global_transform
	_side = 1.0 if _entry.origin.z >= WELL.z+0.34 else -1.0
	_old_lens = _lens.global_transform
	_old_near = _lens.near
	_old_fov = _lens.fov
	_old_retry = _route.traversal.retry_enabled
	_route.traversal.retry_enabled = false
	_route.opening._disable_runner()
	# Reuse the calibrated foot and palm solves manually after stage_walk.
	# They must already be in the rig when the flask samples the hand.
	_hands = HANDS.new()
	_hands.name = "AtTheSpring"
	_hands.active = false
	_rig.add_child(_hands)
	active = true
	act(0.0,initial_progress)

func _beat(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a,b,p)*(1.0-smoothstep(c,d,p))

func _step(u: float) -> Vector3:
	# Come around the outside of the mossy stones. Take the wide way
	# round Pip's shoulder from the opposite bank. The runner stays put.
	var pt := _from.origin.lerp(_mark.origin,u)
	var wide := smoothstep(0.25,1.18,absf(_turn))
	var radius := lerpf(_radius,Vector2(MARK.x-WELL.x,MARK.z-WELL.z).length(),u)
	var clearance := _beat(u,0.0,0.24,0.72,1.0)
	radius = lerpf(radius,maxf(1.11,radius),wide*clearance)
	var a := _angle+_turn*u
	var around := WELL+Vector3(sin(a)*radius,pt.y-WELL.y,cos(a)*radius)
	return pt.lerp(around,wide)

func _footwork(dt: float, p: float, scoop: float) -> void:
	var stride := _beat(p,0.0,0.191,0.826,1.0)
	var root := _from.interpolate_with(_mark,stride)
	var before := _step(maxf(0.0,stride-0.035))
	var after := _step(minf(1.0,stride+0.035))
	var step := after-before
	var pace := sin(stride*PI)*smoothstep(0.003,0.045,step.length())
	if pace>0.005:
		var direction := step.normalized() * (-1.0 if p>0.8 else 1.0)
		var walk := Basis.looking_at(-direction,Vector3.UP)
		root.basis = root.basis.slerp(walk,pace)
	root.origin = _step(stride)+Vector3(-0.090,0.017*pace,-0.064)*scoop
	_pivot.global_transform = global_transform*root
	_route.opening.adaptive_actor.stage_walk(pace*clampf(step.length()*6.0,1.04,2.93),dt)

func _reach(p: float, scoop: float, lift: float, hold: float) -> void:
	var rig_from_here := _rig.global_transform.affine_inverse()*global_transform
	var carry := _beat(p,0.30,0.44,0.80,0.92)
	var pouring := _beat(p,0.26,0.49,0.78,0.95)
	var rest := _pivot.global_transform * Vector3(-0.134,0.44,0.16)
	var right := to_local(rest).lerp(SCOOP,scoop).lerp(PALM,lift)
	right += Vector3(-0.024,0.027,-0.018)*sin(PI*lift)
	right.y += 0.008*sin(p*21.0)*carry
	_hands.clasp = 0.92
	_hands._hand(_rig,"_r",rig_from_here*right,
		Vector3(0.28,-0.20-0.42*pouring,0.85),Vector3(0.09,-0.98,0.02),-1.0,hold)
	# The free hand braces the lower curve, then opens as Pip nods.
	var support := right+Vector3(-0.064,-0.092,0.091)
	var thanks := smoothstep(0.73,0.92,p)
	support += Vector3(0.069,0.021,0.10)*thanks
	_hands.clasp = 0.16
	_hands._hand(_rig,"_l",rig_from_here*support,Vector3(-0.30,0.10,0.94),
		Vector3.UP,1.0,_beat(p,0.28,0.44,0.78,0.94)*0.94)

func _gesture(dt: float, p: float, scoop: float) -> void:
	var grip := _beat(p,0.075,0.18,0.83,0.96)
	var lift := _beat(p,0.26,0.442,0.797,0.91)
	var lean := _beat(p,0.12,0.216,0.78,0.89)
	var nod := _beat(p,0.773,0.816,0.831,0.881)
	_route.opening.bank._blend_clip(WATERING,0.28*lean,
		WATERING.length*lerpf(0.19,0.73,smoothstep(0.18,0.91,p)),false)
	if scoop>0.001:
		_hands.crouch = scoop*0.69
		_hands._squat(_rig)
	var meeting: Node = _route.meeting
	var bow := 0.058*lean+0.41*scoop+0.017*lift*sin(15.0*p)
	meeting._turn(_rig,"spine_01",Vector3.RIGHT,bow*0.71)
	meeting._turn(_rig,"spine_02",Vector3.RIGHT,bow*0.29)
	var eyes := _rig.get_bone_global_pose(_rig.find_bone("head")).origin+Vector3.UP*0.13
	var look := SCOOP.lerp(CUP,smoothstep(0.26,0.43,p)).lerp(EYES,smoothstep(0.65,0.76,p))
	var direction := _rig.to_local(to_global(look))-eyes
	var pitch := atan2(-direction.y,Vector2(direction.x,direction.z).length())
	var yaw := atan2(direction.x,direction.z)
	meeting._turn(_rig,"head",Vector3.RIGHT,clampf(pitch,-0.35,0.52)*grip-0.71*bow+0.138*nod)
	meeting._turn(_rig,"head",Vector3.UP,clampf(yaw,-0.72,0.72)*0.73*grip)
	meeting._turn(_rig,"head",Vector3.BACK,-0.088*lift+0.092*nod)
	_reach(p,scoop,lift,grip)
	var mood := "curious" if p<0.67 else "happy"
	if mood != _mood:
		_mood = mood
		_face.set_expression(mood)
	_face.advance_face(dt)

func _frame(p: float, scoop: float) -> void:
	# A short arc from the nearer side of the path keeps the camera out
	# of the players' heads. On the reverse angle, look past Sorrel's wing.
	var u := _beat(p,0.0,0.259,0.79,1.0)
	var close := _beat(p,0.22,0.53,0.74,0.93)
	var centre := WELL+Vector3(0.012,0.62-0.112*scoop+0.059*close,0.355)
	var old := _entry.origin-centre
	var theta := atan2(old.x,old.z)
	var goal := -0.101 if _side>0.0 else -2.88
	var a := lerp_angle(theta,goal,u)
	var radius := lerpf(Vector2(old.x,old.z).length(),1.99-0.242*close,u)
	var roof := 0.49 if _side>0 else 0.85
	var high := lerpf(old.y,roof+0.14*scoop-0.078*close,u)+0.51*sin(PI*u)
	var point := centre+Vector3(sin(a)*radius,high,cos(a)*radius)
	# Bring the original sightline round with the eye, so a side approach
	# never leaves the flask at the edge of the moving frame.
	var initial_aim := _entry.origin-_entry.basis.z*maxf(0.4,old.length())
	var gaze := initial_aim.lerp(centre,u)-point
	var frame := _entry.basis
	if Vector2(gaze.x,gaze.z).length_squared()>0.0001 and u>0.0:
		frame = Basis.looking_at(gaze,Vector3.UP)
	_lens.global_transform = global_transform*Transform3D(frame,point)
	var view := _lens.get_viewport().get_visible_rect().size
	var aspect := view.x/maxf(view.y,1.0)
	var fov := maxf(42.0-4.9*close,rad_to_deg(2.0*atan(0.84/maxf(0.1,aspect*1.75))))
	_lens.fov = lerpf(_eye.fov,minf(fov,78.0),u)
	_lens.near = 0.032
	if not _lens.current:
		_lens.make_current()

func act(delta: float, progress: float) -> void:
	if not active:
		return
	var p := clampf(progress,0.0,1.0)
	var scoop := _beat(p,0.123,0.224,0.266,0.414)
	_footwork(delta,p,scoop)
	_gesture(delta,p,scoop)
	_frame(p,scoop)
	if p>=1.0:
		finish()

func finish() -> void:
	if not active:
		return
	active = false
	_hands.queue_free()
	_hands = null
	_face.clear_expression_override()
	_mood = ""
	_pivot.transform = _prior
	_lens.near = _old_near
	_lens.fov = _old_fov
	_lens.global_transform = _old_lens
	_route.opening._enable_runner()
	_route.traversal.retry_enabled = _old_retry

func reset() -> void:
	finish()
	_route = null
	_rig = null
	_face = null
	_pivot = null
	_eye = null
	_lens = null
