extends RefCounted
## Local to the bank. Every mark is a function of the friendship schedule.
## No delta, arrival callback or player proximity is needed after a reload.
const PLAN := preload("res://features/hollow/neighbours/friendship.gd")
const POST := preload("res://features/hollow/neighbours/post.gd")
const TURF := 2.20
# Behind the western flower cluster. The flowers conceal the bend
# from the main path without crossing the west wall (x = 24).
const COVER := Vector3(24.53,TURF,-39.32)
const DOOR := Vector3(27.659,TURF,-39.390)
const BEND := 0.314
const JOIN := DOOR + Vector3.BACK * (2.0 * BEND)
# Top of the bevelled doorstep is 2.215. The paper is 0.006 thick.
const LETTER := Vector3(27.76,2.219,-39.719)
const SETTLED := 0.58

var letter: MeshInstance3D
var _source: MeshInstance3D


func _at(point: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,yaw),point)


func _glide(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> Transform3D:
	var tangent := a.bezier_derivative(b,c,d,u)
	return _at(a.bezier_interpolate(b,c,d,u),atan2(tangent.x,tangent.z))


func _round_door(u: float) -> Transform3D:
	# One half-circle brings his left bag beside the step. He completes
	# the other half only on mornings with an invitation.
	var angle := PI * u
	return _at(JOIN + Vector3(sin(angle),0,cos(angle)-1.0)*BEND,PI*0.5 + angle)


func pose(state: Dictionary) -> Transform3D:
	var u := smoothstep(0.0,1.0,float(state.get("progress",0.0)))
	match String(state.get("phase","away")):
		"approach":
			if u < 0.74:
				return _glide(COVER,COVER + Vector3.RIGHT,JOIN + Vector3.LEFT,JOIN,u/0.74)
			return _round_door((u - 0.74)/0.26)
		"delivery":
			return _at(DOOR,-PI*0.5)
		"invite":
			if u < 0.38:
				return _round_door(1.0 + u/0.38)
			var along := Basis(Vector3.UP,POST.YAW) * Vector3.BACK
			var hand := minf(0.52,JOIN.distance_to(POST.STOP)*0.32)
			return _glide(JOIN,JOIN + Vector3.RIGHT*hand,POST.STOP - along*hand,
					POST.STOP,(u - 0.38)/0.62)
		"tea","gift","goodbye":
			return _at(POST.STOP,POST.YAW)
		"leave":
			# meeting is false on both departures. The earlier walk goes
			# directly home from the letter, even if he has visited before.
			if fposmod(float(state.get("now",0.0)),PLAN.DAY) < PLAN.DEPART:
				return _glide(DOOR,DOOR + Vector3.LEFT,COVER + Vector3.RIGHT,COVER,u)
			var yaw := lerpf(POST.YAW,-PI*0.5,minf(1.0,u/0.12))
			# A long oval keeps the trailing foot clear of the cup stand.
			var west := POST.STOP + Vector3((cos(yaw)-cos(POST.YAW))*0.05,0,
					(sin(POST.YAW)-sin(yaw))*0.34)
			if u < 0.12:
				return _at(west,yaw)
			return _glide(west,west + Vector3.LEFT*1.52,COVER + Vector3.RIGHT*1.42,COVER,(u-0.12)/0.88)
	return Transform3D(Basis.IDENTITY,Vector3.INF)


func _paper(post: POST) -> bool:
	if not is_instance_valid(post):
		reset()
		return false
	if is_instance_valid(letter) and letter.get_parent() == post and is_instance_valid(_source):
		return true
	reset()
	if not is_instance_valid(post._letter):
		return false
	for part in post._letter.get_children():
		if part is MeshInstance3D and part.mesh is BoxMesh and part.has_node("Seal"):
			_source = part
			# One matching envelope in front of the next day's mail.
			letter = part.duplicate(0) as MeshInstance3D
			letter.name = "ByTheDoor"
			post.add_child(letter)
			return true
	return false


## Call immediately after post.advance(), even while the carrier is away.
## True means the resting seal is available to inspect. Leave it until
## midnight, independently of who saw him arrive or sat down for tea.
func present(post: POST, state: Dictionary) -> bool:
	if not _paper(post):
		return false
	var now := float(state.get("now",-1))
	var minute := fposmod(now,PLAN.DAY)
	var u := inverse_lerp(PLAN.DELIVERY,PLAN.INVITE,minute)
	letter.visible = now >= 0.0 and u >= 0.065
	if not letter.visible:
		return false
	var flat := Basis(Vector3.UP,0.14) * Basis(Vector3.RIGHT,-PI*0.5)
	if u >= SETTLED:
		letter.transform = Transform3D(flat,LETTER)
		return true
	# The bag's two ties stay put as the paper slides up through the flap.
	# A tiny flutter, then the seal lands face up on the right of the sill.
	var start := post.global_transform.affine_inverse() * _source.global_transform
	var rise := smoothstep(0.065,0.30,u)
	var slip := clampf((u - 0.30)/(SETTLED - 0.30),0.0,1.0)
	var top := start.origin + start.basis.z*0.007 + Vector3(0,0.091,-0.095)*rise
	var point := top.bezier_interpolate(top + Vector3(0.014,0.024,-0.049),
			LETTER + Vector3(-0.044,0.116,0.009),LETTER,slip)
	var turn := start.basis.slerp(flat,smoothstep(0.0,0.96,slip))
	turn = turn.rotated(Vector3.BACK,0.093*sin(TAU*slip))
	letter.transform = Transform3D(turn,point)
	return false


func reset() -> void:
	if is_instance_valid(letter):
		letter.free()
	letter = null
	_source = null
