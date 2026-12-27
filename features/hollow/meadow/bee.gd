extends Node3D
## A visitor to the reed bank. The route supplies flowering crowns in its
## own coordinates. No pollen, nectar, occupancy or calendar writes here.
const SITES := preload("res://features/hollow/meadow/sites.gd")
const BODY := preload("res://features/hollow/meadow/bee_body.gd")
const REED_YAW := -0.56
const CROWN_UP := Vector3(-0.118,0.670,0.733)
const DAWN := 6.0
const DUSK := 19.0

var guest: Node3D
var mode: StringName = &"roost"
var sleeping := false
var _sites: SITES
var _at_reeds := Basis(Vector3.UP, REED_YAW)
var _out := _at_reeds * Vector3.BACK
var _bound := false
var _destination: StringName = &"roost"
var _start := Transform3D.IDENTITY
var _target := Vector3.INF
var _call := Vector3.INF
var _leaving_reeds := false
var _duration := 0.0
var _time := 0.0
var _clock := 0.0
var _turn := 0
var _doze := 0.0
var _attention := 0.0
var _glance := 0.0

func setup(sites: Node3D) -> void:
	if guest:
		reset()
	_sites = sites as SITES
	var animal := BODY.new()
	animal.name = "VelvetVisitor"
	add_child(animal)
	animal.build()
	guest = animal
	guest.visible = false

func visit(at_local: Vector3) -> void:
	# Optional daylight appointment. The caller supplies a foot contact.
	_call = at_local

func end_visit() -> void:
	_call = Vector3.INF

func _perch() -> Vector3:
	# The central cut reed faces out from the post. Let the rump disappear
	# into the dark centre at dusk, with the cheek resting against the rim.
	if is_instance_valid(_sites) and is_instance_valid(_sites.bundles):
		var entry := Vector3(0.0,0.18,0.285)
		var hole := to_local(_sites.bundles.to_global(entry))
		return hole + _out * (0.073 - 0.067*_doze) - Vector3.UP * 0.069
	return SITES.SHELTER + _at_reeds * SITES.ENTRY - Vector3.UP*0.069

func _contact() -> Vector3:
	match _destination:
		&"sip":
			# Crouch just above the stamens, with her mouth over the button.
			return _target + CROWN_UP * 0.026 - (_at_rest() * Vector3.BACK) * 0.056
		&"visit":
			return _target
		_:
			return _perch()

func _at_rest() -> Basis:
	if _destination == &"sip":
		# Follow the gentle tilt of the open cup, keeping the front feet on
		# its lower lip. Turn alternate visits a little towards the path.
		return Basis(Vector3.RIGHT,0.68) * Basis(Vector3.BACK,0.11) * Basis(Vector3.UP,-0.61-0.32*sin(2.41*_turn))
	if _destination == &"visit":
		return Basis(Vector3.UP,-0.39)
	return _at_reeds

func _go(where: StringName, target := Vector3.INF) -> void:
	_leaving_reeds = mode == &"roost" or mode == &"sleep"
	_destination = where
	_target = target
	# The leaf and door have different parent transforms. Leave either
	# on a pure rotation so scale error never accumulates across flights.
	_start = guest.transform.orthonormalized()
	_duration = clampf(1.02 + _start.origin.distance_to(_contact()) * 0.57,1.30,4.6)
	mode = &"fly"
	_time = 0.0

func _follow_crown(crowns: Array[Vector3]) -> bool:
	# Track the same moving head when a new one is inserted into the list.
	# A folded or removed head must release its visitor without a snap.
	var nearest := Vector3.INF
	var best := 0.55 * 0.55
	for point in crowns:
		var error := _target.distance_squared_to(point)
		if error < best:
			best = error
			nearest = point
	if not nearest.is_finite():
		return false
	_target = nearest
	return true

func _choose(daylight: bool, crowns: Array[Vector3]) -> void:
	if not daylight:
		if _destination != &"roost":
			_go(&"roost")
		elif mode == &"roost":
			mode = &"sleep"
			_time = 0.0
		return
	if mode == &"sleep":
		mode = &"roost"
		_time = 0.0
	if _call.is_finite():
		if _destination != &"visit" or _target.distance_squared_to(_call) > 0.04:
			_go(&"visit",_call)
		else:
			_target = _call
		return
	if _destination == &"visit" or (_destination == &"sip" and not _follow_crown(crowns)):
		_go(&"roost")
		return
	if mode == &"fly" or crowns.is_empty():
		return
	if mode == &"roost" and _time >= 1.25:
		_go(&"sip",crowns[_turn % crowns.size()])
	elif mode == &"sip" and _time >= 3.25 + 0.32*sin(float(_turn)):
		_turn += 1
		var next := crowns[_turn % crowns.size()]
		if _turn % 3 == 0 or _target.distance_to(next) < 0.32:
			_go(&"roost")
		else:
			_go(&"sip",next)

func _arc(feet: Vector3) -> float:
	var t := clampf(_time / _duration,0.0,1.0)
	var s := smoothstep(0.0,1.0,t)
	var end := _contact()
	var direction := end - _start.origin
	direction.y = 0.0
	var forward := direction.normalized() if direction.length_squared() > 0.0001 else _out
	var across := forward.cross(Vector3.UP) * (-1.0 if _turn%2 else 1.0)
	var height := clampf(0.37 + direction.length()*0.103,0.46,0.91)
	var takeoff := _start.origin + Vector3.UP*height + across*0.39 + forward*0.12
	var approach := end + Vector3.UP*0.54 - across*0.21 - forward*0.15
	# Clear the thatch horizontally before gaining height.
	if _leaving_reeds:
		takeoff = _start.origin + _out*0.94 + Vector3.UP*0.106
	if _destination == &"roost":
		approach = end + _out*0.87 + Vector3.UP*0.084
	var pos := _start.origin.bezier_interpolate(takeoff,approach,end,s)
	var air := sin(PI*s)
	var beside := Vector2(pos.x-feet.x,pos.z-feet.z)
	var avoid := 1.0 - smoothstep(0.22,0.85,beside.length())
	pos += air * (Vector3.UP * (0.039*sin(_clock*10.7)+0.49*avoid) + across*(0.062*sin(3.8*_clock)))
	var facing := Basis(Vector3.UP,atan2(forward.x,forward.z))
	var course := _start.basis.slerp(facing,smoothstep(0.04,0.39,t))
	course = course.orthonormalized().slerp(_at_rest().orthonormalized(),smoothstep(0.51,0.935,t))
	var bank := 0.19 * sin(TAU*s) * (-1.0 if _turn%2 else 1.0)
	guest.transform = Transform3D(course * Basis(Vector3.BACK,bank),pos)
	if t >= 1.0:
		mode = _destination
		_time = 0.0
	return 1.0 - smoothstep(0.84,0.98,t)

func advance(delta: float, hour: float, feet_local: Vector3, open_corollas: Array[Vector3]) -> void:
	if not guest or delta < 0.0:
		return
	var daylight := hour >= DAWN and hour < DUSK
	if not _bound:
		_bound = true
		_doze = 0.0 if daylight else 1.0
		mode = &"roost" if daylight else &"sleep"
		guest.visible = true
		guest.transform = Transform3D(_at_reeds,_perch())
	elif delta == 0.0:
		return
	_clock += delta
	_time += delta
	_choose(daylight,open_corollas)
	sleeping = mode == &"sleep"
	_doze = move_toward(_doze,1.0 if sleeping else 0.0,delta*1.35)
	var flying := 0.0
	if mode == &"fly":
		flying = _arc(feet_local)
	else:
		guest.transform = Transform3D(_at_rest(),_contact())
	var look := Vector3.BACK * 10.0
	if feet_local.is_finite():
		look = guest.basis.inverse() * (feet_local + Vector3.UP*0.75 - guest.position)
	var near := (1.0 - smoothstep(0.61,1.72,look.length())) * (1.0-_doze) * (1.0-flying)
	_attention = lerpf(_attention,near,1.0-exp(-5.4*delta))
	var yaw := clampf(atan2(look.x,look.z),-0.48,0.48)
	_glance = lerp_angle(_glance,yaw*_attention,1.0-exp(-6.9*delta))
	var sip := 0.0
	if mode == &"sip":
		sip = smoothstep(0.19,0.48,_time) * (1.0 - smoothstep(2.2,2.88,_time))
		sip *= (0.72 + 0.28*sin(_time*9.31)) * (1.0 - 0.38*_attention)
	(guest as BODY).pose(delta,flying,_doze,sip,_attention,_glance)

func reset() -> void:
	if guest:
		guest.free()
	guest = null
	_sites = null
	_bound = false
	_target = Vector3.INF
	_call = Vector3.INF
	_destination = &"roost"
	mode = &"roost"
	sleeping = false
	_turn = 0
	_time = 0.0
	_clock = 0.0
	_doze = 0.0
	_attention = 0.0
	_glance = 0.0
