extends "res://features/hollow/moss/labour/hands.gd"
## Chibi comes close enough for the right hand to meet a real petal.
## The capsule stays at the last grounded position throughout the gesture.
var _glen: Node3D
var _body: Node3D
var _prior: Transform3D
var _from: Transform3D
var _rest: Transform3D
var _face: Node
var _ground: Vector3
var _side: Vector3
var _elapsed := 0.0
var _stroke := -1.0
var _spot := 0
var _bloom: Node3D
var _after := 0.0
var _contact := false
var _show := 0.0
var _toward := Vector3.ZERO
var _side_go := 1.0
var _arm := 0.0
const CASE := preload("res://features/hollow/glen/blooms/seed_case.gd")
var _ink: Node3D
var contact_error := INF
var _started := false
var _is_pollen := false

func begin(view: Node3D, bed: Node3D, pollen := false) -> void:
	_glen = view
	_bloom = bed
	_is_pollen = pollen
	meeting = view.route.meeting
	_face = meeting._face
	_body = view.opening.runner.get_node("AnimationPresenter").visual_pivot
	_prior = _body.transform
	_from = view.global_transform.affine_inverse()*_body.global_transform
	_ground = bed.position
	var dir := _ground-_from.origin
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > .09 else Vector3.FORWARD
	# Let the closer shoulder and the flower share the frame. Face partly
	# into the returning light, whichever bank she approached from.
	_side = dir.cross(Vector3.UP)
	var marks: Array[Vector3] = bed.tickle_sites()
	var lateral := Vector3.ZERO
	if marks.size() == 3 and not pollen:
		var across := marks[0]-marks[1]
		across.y = 0
		if across.length() > .05:
			_side = across.normalized()
			dir = Vector3.UP.cross(_side)
		lateral = (marks[0]+marks[1])*.5
		lateral.y = 0
		lateral = lateral.limit_length(.18)
	if pollen:
		var face: Vector3 = bed.pollen_face()
		face.y = 0
		if face.length_squared() > .002:
			dir = -face.normalized()
			_side = dir.cross(Vector3.UP)
		var stem: Vector3 = bed.pollen_point()
		stem.y = 0.0
		lateral = -_side*.144 + stem.limit_length(.475)
		bed.invite_brush(1.0)
		_ink = CASE.make_brush()
		_ink.hide()
		_glen.add_child(_ink)
	var distance := .584 if pollen else .336
	_rest = Transform3D(Basis.looking_at(-dir,Vector3.UP),_ground-dir*distance+lateral)
	_rest.origin.y = _from.origin.y
	_toward = _ground + bed.bloom_point()
	_face.set_expression("curious")
	view.opening._disable_runner()

func poke(index: int) -> bool:
	if _elapsed < .37 or _stroke >= 0.0:
		return false
	_stroke = 0.0
	_contact = false
	_spot = index
	return true

func camera() -> Dictionary:
	var leaf: Vector3 = _ground + _bloom.bloom_point()
	var height := clampf(leaf.y-_ground.y,.60,1.0)
	var look := _ground.lerp(_rest.origin,.35) + Vector3.UP*(height*.43+.184)
	look.y += .075
	var eye := look + _side*1.80 + _rest.basis.z*.31 + Vector3.UP*.38
	# Make room for both faces when Pip comes to show us the first touch.
	var fov := 43.0
	if _is_pollen:
		look = (_ground+_bloom.pollen_point()).lerp(_rest.origin+Vector3.UP*.70,.4)
		var up: float = _bloom.pollen_face().y
		eye = look + _side*1.86 + _rest.basis.z*(.23 if up < 0 else -.23) + Vector3.UP*(.35 if up < 0 else .77)
	if _glen._target == 6 and _glen.breakfast.company.near_flower:
		var toward: Vector3 = _glen.route.guide.pip.position - look
		toward.y = 0
		look += Vector3.UP*.173 + toward.limit_length(.13)
		eye += _side*.32 + Vector3.UP*.098
		fov = 46.0
	return {"aim":look,"eye":eye,"fov":fov}

func delight() -> void:
	_after = 1.58
	_face.set_expression("happy")

func _position(index: int) -> Vector3:
	if _is_pollen:
		return _ground + _bloom.pollen_point()
	var marks: Array[Vector3] = _bloom.tickle_sites()
	if index >= 0 and index < marks.size():
		return _ground + marks[index]
	return _ground + _bloom.bloom_point()

func _place_hand(rig: Skeleton3D, level: float, arm: float) -> void:
	var leaf := _spot > 0
	var opening := _spot == 2
	var aim := _position(_spot)
	var reach := aim-_rest.basis.z*(.041 if leaf else .032)
	reach.y += (-.025 if opening else .020) + arm*.012*sin(_stroke*42.0)
	var gasp := clampf(_after,0,1)
	var idle := _rest*Vector3(-.158,.525-.09*crouch,.185)
	idle += Vector3.UP*(gasp*.10+.006*cos(_elapsed*2.3))
	var left := _rest*Vector3(.146,.468+.14*gasp-.09*crouch,.18-.08*gasp)
	var rising := .29 if opening else -.10 if leaf else .59
	var curl := Vector3(.03*_side_go,rising,.92)
	var up := Vector3(.61*_side_go,.94 if opening else -.92,.12)
	clasp = .14 + .42*gasp
	if _is_pollen:
		# Keep the bristles just inside the stamens. The wrist approaches
		# at an angle and the last turn combs across the crown.
		var arc := sin(clampf((_stroke-.218)/.16,-1.0,1.0)*1.42)
		var anchor := _rest * Vector3(-.17,.624,.058)
		reach = aim + (anchor-aim+_side*arc*.08).normalized()*CASE.brush_tip().length()
		idle = _rest * Vector3(-.22,.554,.142)
		curl = Vector3(.49,.14,.88)
		up = Vector3(-.28,-.87,.21)
		clasp = .95
	var r := _side_go > 0.0
	var hand := (idle if r else left).lerp(reach,arm)
	_hand(rig,"_r" if r else "_l",rig.to_local(_glen.to_global(hand)),curl,up,-_side_go,level)
	var other := left if r else idle
	_hand(rig,"_l" if r else "_r",rig.to_local(_glen.to_global(other)),Vector3(-.48*_side_go,-.39,.88),Vector3(-.7*_side_go,-.64,.26),_side_go,level*.82)

func _grip(rig: Skeleton3D, arm: float) -> void:
	if not _palms.has("_r"):
		return
	var palm: Transform3D = _palms["_r"]
	var hand := rig.get_bone_global_pose(rig.find_bone("hand_r"))
	var grip: Vector3 = _glen.to_local(rig.to_global(hand*palm.origin))
	var centre := _position(0)
	var across := _side*.049*sin((_stroke-.218)*16.0)
	var tip := centre+across
	var direction := (_rest.basis.z + Vector3.UP*.51).lerp((tip-grip).normalized(),arm)
	_ink.transform = Transform3D(Basis.looking_at(direction,Vector3.UP),grip)
	_ink.visible = _elapsed >= .17
	contact_error = (_ink.transform*CASE.brush_tip()).distance_to(centre)

## Returns true once per contact, never merely because a tap was queued.
func play(dt: float) -> bool:
	_elapsed += dt
	_after = maxf(0.0,_after-dt)
	if _is_pollen and _elapsed >= .43 and not _started:
		_started = poke(0)
	var hit := false
	var stretch := 0.0
	if _stroke >= 0.0:
		_stroke += dt
		stretch = smoothstep(.018,.205,_stroke)*(1.0-smoothstep(.34,.60,_stroke))
		if _stroke >= .218 and not _contact:
			_contact = true
			hit = true
		if _stroke >= .60:
			_stroke = -1.0
	if _is_pollen and _elapsed < .42:
		# Follow the bending flower as it turns its open face to the brush.
		# Both feet settle before the wrist begins to turn.
		var stance := _position(0)-_rest.basis.z*.520-_side*.144
		stance.y = _from.origin.y
		_rest.origin = stance
	var step := smoothstep(0,.43,_elapsed)
	var settle := smoothstep(.13,.45,_elapsed)
	_side_go = -1.0 if _spot > 0 else 1.0
	_arm = stretch
	var pose := _from.interpolate_with(_rest,step)
	pose.origin.y += .041 * sin(PI*step)
	pose.origin += _rest.basis.z * stretch * (.021 if _spot else .051)
	_body.global_transform = _glen.global_transform*pose
	_glen.opening.adaptive_actor.stage_walk(sin(step*PI)*1.29,dt)
	var rig := get_skeleton()
	crouch = settle * (.015 + (.91 if _spot == 2 else .71 if _spot > 0 else 0.0)*stretch)
	if crouch > .005:
		_squat(rig)
	var bloom := _position(_spot)
	_toward = _toward.lerp(bloom,1.0-exp(-dt*12.0))
	var eyes := rig.get_bone_global_pose(rig.find_bone("head")).origin + Vector3.UP*.13
	var look := rig.to_local(_glen.to_global(_toward))-eyes
	var nod_amount := clampf(atan2(-look.y,Vector2(look.x,look.z).length()),-.18,.35)
	var head_back := sin(maxf(0.0,1.58-_after)*7.0)*minf(_after,1.0)
	var lean := (.038 - .04*stretch + crouch*.095 - .058*head_back)*settle
	meeting._turn(rig,"spine_01",Vector3.RIGHT,lean*.69)
	meeting._turn(rig,"spine_02",Vector3.RIGHT,lean*.31)
	var turn := _side_go*stretch*(.18 if _is_pollen else .61)
	meeting._turn(rig,"spine_01",Vector3.UP,turn*.63)
	meeting._turn(rig,"spine_02",Vector3.UP,turn*.37)
	meeting._turn(rig,"head",Vector3.UP,-turn*.85)
	meeting._turn(rig,"head",Vector3.RIGHT,(nod_amount-.17*head_back)*settle-lean*.80)
	meeting._turn(rig,"head",Vector3.UP,clampf(atan2(look.x,look.z),-.49,.49)*.75*settle)
	meeting._turn(rig,"head",Vector3.BACK,(.072+sin(_elapsed*2.7)*.029)*settle)
	var bow := 1.0 if _spot == 0 and not _is_pollen else 0.0
	var hand := _rest * Vector3(-.14,.551,.16)
	_bloom.aim_petal(hand-_ground,bow*settle*clampf(.40+stretch,0.0,1.0) if _after < .01 else 0.0)
	_place_hand(rig,settle,stretch)
	if _is_pollen:
		_grip(rig,stretch)
	_face.advance_face(dt)
	return hit

func finish() -> void:
	if is_instance_valid(_ink):
		_ink.queue_free()
	if is_instance_valid(_bloom):
		_bloom.invite_brush(0.0)
		_bloom.aim_petal(Vector3.ZERO,0.0)
	if is_instance_valid(_body):
		_body.transform = _prior
	if is_instance_valid(_face):
		_face.clear_expression_override()
	if is_instance_valid(_glen) and is_instance_valid(_glen.opening):
		_glen.opening._enable_runner()
	queue_free()
