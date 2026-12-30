extends Node3D
## All points are seat-relative. The world owns the decisions, the actors
## carry them out. A reload samples the current journey without replaying it.
const VESSELS := preload("res://features/hollow/rounds/pitchers.gd")
const SITES := preload("res://features/hollow/meadow/sites.gd")
const RESIDENT := preload("res://features/hollow/council/craft/resident.gd")
const CROSSING := preload("res://features/hollow/making/woven_bridge.gd")
const WELL := VESSELS.WELL
const PIP_HERE := WELL + Vector3(-0.43,0.11,0.38)
const SORREL_HERE := WELL + Vector3(0.45,0.275,0.32)
const OFFER := Vector3(26.83,2.20,-34.51)
const BEND := [
	Vector3(24.74,3.31,-31.32), Vector3(19.65,3.47,-30.92),
	Vector3(14.49,3.52,-31.07), Vector3(9.26,3.46,-32.46),
	Vector3(3.82,3.26,-32.43), Vector3(0.93,3.30,-29.31),
	Vector3(1.19,3.98,-23.88), Vector3(0.76,3.36,-18.49),
	Vector3(-0.48,3.29,-12.89), Vector3(0.31,3.07,-7.80),
	Vector3(1.38,1.98,-3.92)
]
## A brief social call may borrow the idle pose only. Real jobs,
## the approach and the first seed gesture always take priority.
var idle_visit := Callable()
var pip: Node3D
var sorrel: RESIDENT
var dipper: Node3D
var ewer: Node3D
var flask: Node3D
var spring: Node3D
var stream: Node3D
var sharing := false
var pouring := false
var pour_from := Vector3.ZERO
var pour_to := Vector3.ZERO
var serve_uv := Vector2(0.61,0.43)

var _route: Node
var _kit: VESSELS
var _rig: Skeleton3D
var _pip_pose: Transform3D
var _sorrel_pose: Transform3D
var _tool_pose: Transform3D
var _pip_mode := Node.PHYSICS_INTERPOLATION_MODE_INHERIT
var _tool_mode := Node.PHYSICS_INTERPOLATION_MODE_INHERIT
var _pip_face_start: Dictionary
var _old_water: Node3D
var _wet := true
var _gold_origin: Vector3
var _gold_energy := 0.0
var _contact: Node3D
var _shadow := true
var _clock := 0.0
var _wing := 0.0
var _raise := 0.0
var _arm := 0.0
var _first := true
var _arriving := false
var _pivot: Node3D
var _pip_grip := Vector3.ZERO
var _berry_grip := Vector3.ZERO
var _pip_aim := Vector3.RIGHT
var _sorrel_aim := Vector3.LEFT
var _pip_heading := Vector3.RIGHT
var _sorrel_heading := Vector3.LEFT
var _pip_speed := 0.0
var _sorrel_speed := 0.0
var _bob := 0.0
var _nod := 0.0
var _smile := 0.0
var _gift := false
var _fetch := false
var _pip_job := false
var show_pods := false
var seed_pending := false
var _visiting_pods := false
var _seed_time := 0.0
var _asked := false
var _rattled := false
var _breeze := 0.0
var _partner := false
var _chibi_source := false
var _web := false
var _takeoff := -1
var _skim := false
var _familiar := false
var _cancelled := false
var _phase := ""
var _p := 0.0
var _target := Vector3.ZERO
var _child := Vector3.ZERO
var _cup := Vector3.ZERO
var _exchange := 0.0
var _dip := 0.0
var _offer := 0.0

func setup(route: Node, restored := false) -> void:
	if _kit:
		reset()
	_route = route
	_pivot = route.opening.runner.get_node("AnimationPresenter").visual_pivot
	_arriving = not restored
	_start_seeds(not restored)
	pip = route.guide.pip
	_rig = route.guide.rig
	sorrel = route.council.company.wonder
	dipper = route.meeting._dipper
	_pip_pose = pip.transform
	_sorrel_pose = sorrel.transform
	_tool_pose = dipper.transform
	# The original actors are under Meeting. Match Hollow's render-time
	# poses so a clock jump can't leave the handle a frame behind its bowl.
	_pip_mode = pip.physics_interpolation_mode
	_tool_mode = dipper.physics_interpolation_mode
	pip.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	dipper.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pip_face_start = route.meeting._pip_controls.face_weights()
	_gold_origin = route.guide._gold.position
	_gold_energy = route.guide._gold.light_energy
	_old_water = dipper.get_child(2) as Node3D
	_wet = _old_water.visible
	_old_water.hide()
	for part in sorrel.get_children():
		if part is MeshInstance3D and part.mesh is PlaneMesh:
			_contact = part
			_shadow = part.visible
			break
	_kit = VESSELS.new()
	add_child(_kit)
	_kit.build()
	spring = _kit.spring
	ewer = _kit.ewer
	flask = _kit.flask
	stream = _kit.stream
	_first = true

func _pulse(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t))

func _mark(s: Dictionary) -> Vector3:
	if _web:
		return to_local(_route.silk.target(serve_uv))
	var site := int(s.get("site",-1))
	if site >= 0 and site < SITES.PLACES.size():
		var root: Vector3 = SITES.PLACES[site]
		if _route and _route.day and _route.day.garden:
			root = _route.day.garden._position(site)
		return root + Vector3(-0.103,0.051,0.11)
	return WELL + VESSELS.POOL

func advance(delta: float, state: Dictionary, gift_live := false) -> void:
	if not _kit or state.is_empty() or delta < 0:
		return
	_clock += delta
	_phase = String(state.get("phase","idle"))
	_p = clampf(float(state.get("progress",0.0)),0.0,1.0)
	# A saved gift may finish while Chibi is back at her bedside. Only
	# put the flask in the player's hand during the live performance.
	_gift = _phase == "gift" and gift_live
	if _phase != "idle" or int(state.get("sips",0)) > 0:
		_arriving = false
		_visiting_pods = false
	_fetch = _phase == "fetch"
	_pip_job = String(state.get("actor","")) == "pip"
	_partner = String(state.get("partner","")) == "sorrel"
	_chibi_source = String(state.get("partner","")) == "chibi"
	_web = String(state.get("kind","")) == "web"
	_familiar = bool(state.get("familiar",false))
	_cancelled = bool(state.get("cancelled",false))
	var outbound := _web and _phase == "travel" and not _cancelled and int(state.get("water",0)) == 1
	var since := int(state.get("started",-1)) if outbound else -1
	if since != _takeoff:
		_takeoff = since
		_skim = since >= 0 and _tied_before(since)
	_child = to_local(_pivot.global_position)+Vector3.UP*0.73
	_target = _mark(state)
	sharing = _phase == "share" or _gift
	_exchange = _pulse(_p,0.47,0.535,0.766,0.81) if sharing else 0.0
	_dip = _pulse(_p,0.11,0.36,0.5,0.84) if _fetch else 0.0
	_offer = _pulse(_p,0.62,0.71,0.95,1.0) if _phase == "offer" and not _cancelled else 0.0
	_marks(delta)
	if _phase == "idle" and not _arriving and not _visiting_pods and idle_visit.is_valid():
		idle_visit.call(self,delta)
	_wings(delta)
	_bearer(delta)
	_tools(int(state.get("water",0)) > 0)
	_first = false

func _tied_before(started: int) -> bool:
	# At restore the water carriers sample their path before the bridge
	# view mounts. Both records already use the same world ticks.
	var plan: Dictionary = _route.day.garden.sim.making.state()
	if plan.is_empty() or not plan.complete or plan.placed != 4 or plan.knots != 2:
		return false
	return plan.finished_at >= 0 and plan.finished_at < started

func _over_panels(at: Vector3) -> Vector3:
	# Keep the same progress along the stream. Dip between the two
	# shoulders, swinging just a little to either side of the centre seam.
	var near_z := CROSSING.LIP.z
	var far_z := near_z + CROSSING.SPAN
	var blend := _pulse(at.z,BEND[4].z,near_z,far_z,BEND[8].z)
	var u := smoothstep(near_z,far_z,at.z)
	var bow := sin(PI*u)
	at.x = lerpf(at.x,CROSSING.LIP.x+0.105*sin(TAU*u),blend)
	at.y = lerpf(at.y,CROSSING.LIP.y+1.25-0.69*bow*bow,blend)
	# The rendered feet trail this sample by a little. Keep the jug
	# lifted until the carrier has passed Chibi, even on a jump.
	var gap := Vector2(at.x-_child.x,at.z-_child.z)
	gap.y -= clampf(gap.y,0.0,1.65)
	var rise := 1.0-smoothstep(1.1,3.4,gap.length())
	var clear := _pulse(at.z,BEND[4].z,near_z-2.0,far_z+2.0,BEND[8].z)
	at.y = lerpf(at.y,maxf(at.y,_child.y+0.84),rise*clear)
	return at

func _flight(from: Vector3, to: Vector3, t: float) -> Vector3:
	# Come round the same two corners as the player. Skirt the shelter,
	# the trunk of the Tree and the hanging vine on the way back to silk.
	var f := t*t*(3.0-2.0*t)*0.28 + t*0.72
	if not _web:
		# Fly behind the plant. Clear the working child's actual shoulder,
		# including when the runner has stayed put during a watering step.
		var at := from.bezier_interpolate(from+Vector3(0,0.74,0.12),to+Vector3(-0.11,0.68,-0.16),to,f)
		var gap := Vector2(at.x-_child.x,at.z-_child.z).length()
		var lift := 1.0-smoothstep(0.27,0.63,gap)
		at.y = lerpf(at.y,maxf(at.y,_child.y+0.56),lift*smoothstep(0.0,0.17,t))
		return at
	var n := BEND.size()
	var segment := minf(f*(n+1),n+1.0)
	var i := mini(n,floori(segment))
	var a: Vector3 = BEND[i-1] if i else from
	var b: Vector3 = BEND[i] if i<n else to
	var prev: Vector3 = BEND[i-2] if i>1 else from
	var next: Vector3 = BEND[i+1] if i+1<n else to
	var point := a.cubic_interpolate(b,prev,next,segment-i)
	# A full bundle comes up over the boots on the hazel walk. Carry the
	# flask over the flowers at the side and clear the path both ways.
	# The arc belongs to the round, even if Chibi puts the bundle down.
	# Trail the end of the wood as well as the pile. Chibi's camera
	# looks back from the first turn until the vine comes into view.
	if i>=2 and i<=6:
		var rise := smoothstep(2.12,3.38,segment)*(1.0-smoothstep(5.78,6.91,segment))
		point.y += 1.44*rise
		point.z += 0.38*rise*(1.0-smoothstep(4.1,5.0,segment))
	return _over_panels(point) if _skim and i >= 5 and i <= 8 else point

func _start_seeds(fresh: bool) -> void:
	seed_pending = fresh
	_visiting_pods = fresh
	_seed_time = 0.0
	_asked = false
	_rattled = false
	_breeze = 0.0
	show_pods = false


# Only the gesture waits. Sorrel's flight, the water round and the world
# clock continue, including the first sip while Chibi is still indoors.
func _seeds(dt: float, garden: Node) -> void:
	if not seed_pending and not _visiting_pods and not show_pods:
		return
	if not garden.first_seeds() or (_asked and not garden.near_pods()):
		seed_pending = false
	if garden.pip_in_view:
		_asked = true
	if _visiting_pods:
		var step_aside: bool = garden.site == garden.WILD or not seed_pending and not _rattled
		if _seed_time < 3.05:
			_seed_time = minf(3.05,_seed_time+dt)
		elif _seed_time >= 5.45 or _rattled:
			_seed_time += dt*(2.2 if step_aside else 1.0)
		elif step_aside or _clock >= 9.5:
			# Fly on before the scheduled drink, even if she never came out.
			_seed_time = 5.68
		elif garden.pip_in_view:
			_seed_time = minf(4.97,_seed_time+minf(dt,0.18))
			if _seed_time >= 4.97 and garden.brush_pods(pip.position):
				_rattled = true
				seed_pending = false
		_visiting_pods = _seed_time < 6.96
	show_pods = _visiting_pods and _seed_time >= 2.6 and _seed_time < 5.45 and (seed_pending or _rattled)
	# Seeing only the grain still counts. A passing breeze needs a short
	# uninterrupted look, and never calls Pip away from the spring.
	if seed_pending and garden.pods_in_view and not garden.pip_in_view and (not _visiting_pods or show_pods):
		_breeze += minf(dt,0.15)
		if _breeze >= (0.90 if _visiting_pods else 0.28) and garden.brush_pods():
			seed_pending = false
			show_pods = false
	else:
		_breeze = 0.0


func _seed_stop(start: Vector3, finish: Vector3) -> Vector3:
	# The flight continues to the same spring. At first light Pip looks
	# from Chibi to the seed heads before joining Sorrel.
	var at := SITES.GATHER + Vector3(0.48,0.59,-0.82)
	var shake := _pulse(_seed_time,4.32,4.98,5.29,5.68)
	at += Vector3(-0.25,-0.12,0.26)*shake
	at.y += 0.043*sin(_clock*5.65)
	if _seed_time < 3.05:
		return start.bezier_interpolate(start+Vector3(-0.88,1.08,1.84),
			at+Vector3(1.13,0.92,0.16),at,smoothstep(0.08,3.05,_seed_time))
	var toward := smoothstep(5.45,6.96,_seed_time)
	return at.bezier_interpolate(at+Vector3(0.14,0.85,0.32),finish+Vector3(-0.38,0.76,-0.42),finish,toward)


func _arrive(start: Vector3, finish: Vector3) -> Vector3:
	# From the cottage, cross the porch. From the workshop, come through
	# the gap in the hazel and follow the bend above the moss, like Chibi.
	if start.x > 18.0:
		var u := smoothstep(0.08,2.84,_clock)
		return start.bezier_interpolate(start+Vector3(0,1.05,1.39),
			finish+Vector3(0.41,1.11,-1.32),finish,u)
	var t := clampf((_clock-0.12)/6.84,0.0,1.0)
	var slide := 6.0*lerpf(t,smoothstep(0.0,1.0,t),0.46)
	var segment := mini(5,floori(slide))
	var path := [start,start,BEND[4],BEND[3],BEND[2],BEND[1],BEND[0],finish,finish]
	var point: Vector3 = path[segment+1].cubic_interpolate(path[segment],path[segment+2],
		path[segment+3],slide-segment)
	return point+Vector3.UP*0.54*sin(PI*t)

func _marks(dt: float) -> void:
	var idle := _phase == "idle"
	var going := _phase == "travel" or _phase == "return"
	var back := _phase == "return"
	var away := going or _phase == "offer"
	var t := (1.0-_p if back else _p) if going else (1.0 if away else 0.0)
	var watch := _pulse(fposmod(_clock,6.57),1.81,2.72,3.54,4.36)
	var familiar := 1.0 if _familiar else 0.0
	var notice := smoothstep(0.09,0.80,_p) if _phase == "notice" else 1.0
	var handoff := smoothstep(0.05,0.33,_p) if _gift else 0.0
	_bob = 0.021*sin(4.57*_clock)
	var p := PIP_HERE
	var s := SORREL_HERE
	var p_idle := PIP_HERE + Vector3(-0.33,0.18,-0.47)
	if idle:
		# Keep the close view between Chibi and the pods clear. A real
		# assignment always owns the original meeting and dipper marks.
		var gap: float = _route.traversal.local_feet.distance_to(SITES.GATHER)
		p_idle += Vector3(1.56,0.19,0.68)*(1.0-smoothstep(1.39,2.67,gap))
	var s_idle := SORREL_HERE + Vector3(0.16,-0.275,-0.43)
	var p_join := notice if _pip_job or _gift else 0.0
	var s_join := notice if _partner or _gift or (not idle and not _pip_job) else 0.0
	if away:
		# Sorrel waits to see her friend off after the first shared refill.
		var linger := 1.0-smoothstep(0.02+0.07*familiar,0.14+0.12*familiar,_p)
		if _pip_job:
			s_join = linger if _partner and not back and going else 0.0
	p = p_idle.lerp(p,p_join)
	s = s_idle.lerp(s,s_join)
	if _fetch:
		if _partner or not _pip_job:
			s += Vector3(0.002,-0.315,-0.40)*_dip
		else:
			p += Vector3(-0.003,-0.137,-0.36)*_dip
	if _gift:
		# Leave a place by the spring for Chibi. Both neighbours turn
		# towards her cup. The one on duty moves into the light.
		if _pip_job:
			s = s.lerp(WELL+Vector3(0.54,0.065,-0.47),handoff)
		else:
			p = p.lerp(WELL+Vector3(-0.56,0.33,-0.49),handoff)
			s = s.lerp(PIP_HERE,handoff)
	var end := _target + (Vector3(0.50,-0.145,0.20) if _web else Vector3(-0.19,0.206,-0.58))
	if _cancelled and not _web:
		# Give the near edge back to Chibi, wait across the flower, then
		# leave with the unused water. Never cut back through her can.
		end += Vector3(0.45,0.31,-0.37)
	var forward := _target
	if away:
		var start := PIP_HERE if _pip_job else SORREL_HERE
		if not _pip_job and _chibi_source:
			start = PIP_HERE
		var at := _flight(start,end,t)
		var tangent := _flight(start,end,clampf(t+(-0.044 if back else 0.044),0.0,1.0))-at
		if _pip_job:
			p = at.lerp(p_idle,smoothstep(0.92,1.0,_p)) if back else at
		else:
			s = at.lerp(s_idle,smoothstep(0.92,1.0,_p)) if back else at
		if going:
			forward = (at+tangent+Vector3.UP*0.6).lerp(_target,smoothstep(0.85,1.0,t))
	var blend := 1.0 if _first or dt == 0.0 else 1.0-exp(-dt*12.0)
	var last_p := pip.position
	var last_s := sorrel.position
	p.y += _bob*(1.0-_dip)
	s.y += 0.016*sin(3.92*_clock)*smoothstep(0.01,0.12,s.y-2.20)
	_seeds(dt,_route.day.garden)
	if _visiting_pods:
		p = _seed_stop(_pip_pose.origin,p)
	if _arriving:
		s = _arrive(_sorrel_pose.origin,s)
		_arriving = _clock < 6.96
	pip.position = p if last_p.distance_squared_to(p)>4.0 else last_p.lerp(p,blend)
	sorrel.position = s if last_s.distance_squared_to(s)>4.0 else last_s.lerp(s,blend)
	_pip_speed = 0.0 if _first else clampf(last_p.distance_to(pip.position)/maxf(0.001,dt*4.2),0,1)
	_sorrel_speed = 0.0 if _first else clampf(last_s.distance_to(sorrel.position)/maxf(0.001,dt*4.2),0,1)
	var meet := pip.position+Vector3.UP*0.57
	var friend := sorrel.position+Vector3.UP*0.61
	var look := _child if _child.distance_to(WELL)<1.9 else (WELL+VESSELS.POOL)
	_pip_heading = friend
	_sorrel_heading = meet
	_pip_aim = friend.lerp(look,watch)
	_sorrel_aim = meet.lerp(look,1.0-watch)
	_raise = 0.38
	_arm = 0.22
	_nod = 0.0
	_smile = 0.52
	if idle:
		_sorrel_heading = WELL+Vector3(0.34,0.32,0.48)
		_pip_heading = WELL+Vector3(0.17,0.5,0.67)
		if _visiting_pods:
			var attention := _pulse(_seed_time,1.86,2.96,5.57,6.72)
			var touch := _pulse(_seed_time,4.03,4.81,5.21,5.53)
			var ear := SITES.GATHER + Vector3(0,0.74,0)
			var turn := _child.lerp(ear,touch)
			_pip_heading = _pip_heading.lerp(turn,attention)
			_pip_aim = _pip_aim.lerp(turn,attention)
			_nod = 0.54 * _pulse(_seed_time,3.28,3.63,3.73,4.00) + 0.76*touch
			_smile += 0.24*attention
	elif _phase == "notice":
		_pip_aim = _target if _pip_job else friend
		_sorrel_aim = meet if _pip_job else _target
		_nod = _pulse(_p,0.18,0.3,0.38,0.58)
		_smile = 0.15
	elif _fetch:
		var pool := WELL+VESSELS.POOL
		_pip_aim = pool.lerp(friend,_dip*0.37)
		_sorrel_aim = pool
		_sorrel_heading = pool
		_arm = 0.8-0.58*_dip if _partner or not _pip_job else 0.25
		_raise = 0.61-0.55*_dip if _pip_job and not _partner else 0.43+0.22*familiar
		if _partner and _familiar:
			# On later visits Pip knows the cue. Look up and sign to
			# Sorrel with the free hand as she lifts the flask.
			_pip_aim = friend
			_nod = _pulse(_p,0.46,0.58,0.62,0.76)
			var reply := smoothstep(0.62,0.90,_p)
			_sorrel_aim = pool.lerp(meet,reply)
			_sorrel_heading = pool.lerp(meet,reply)
			_smile = 0.52+0.41*reply
	elif sharing:
		var late := smoothstep(0.72,0.94,_p)
		var reach := smoothstep(0.19-0.18*familiar,0.46-0.20*familiar,_p)
		_raise = 0.41+0.48*reach
		_arm = 0.72+0.46*_pulse(_p,0.1,0.43,0.78,1.0)
		var bowl := PIP_HERE+Vector3(0.35,0.42,0.14)
		_pip_aim = bowl.lerp(_child if _gift else friend,late)
		_sorrel_aim = bowl.lerp(_child if _gift else meet,smoothstep(0.57,0.78,_p))
		if _gift:
			_pip_heading = _child
			_sorrel_heading = _child
			_arm = 0.23 if _pip_job else 0.71
		_nod = _pulse(_p,0.75,0.84,0.86,0.96)
		_smile = 0.40+0.59*late
		if _familiar and not _gift:
			var glance := 1.0-smoothstep(0.14,0.38,_p)
			_pip_aim = _pip_aim.lerp(friend,glance)
			_sorrel_aim = _sorrel_aim.lerp(meet,glance)
			_raise = 0.65+0.24*reach
			_smile += 0.53*glance
	elif away:
		var offer := _phase == "offer"
		var reach := _pulse(_p,0.08,0.46,0.97,1.0) if offer and not _cancelled else 0.0
		if _pip_job:
			_pip_heading = forward
			_pip_aim = forward
			_raise = 0.53+reach*0.44
			_sorrel_aim = meet if s_join>0.05 else look
			_sorrel_heading = WELL+Vector3(0,0.32,0.43)
		else:
			_sorrel_aim = forward
			_sorrel_heading = forward
			_arm = 0.63+reach*0.38
			_pip_heading = WELL+Vector3(0.12,0.3,0.49)
			_pip_aim = look
		_nod = _pulse(_p,0.01,0.06,0.08,0.14) if back else 0.0
		if offer and _cancelled:
			_pip_aim = _child if _pip_job else _pip_aim
			_sorrel_aim = _child if not _pip_job else _sorrel_aim
			_nod = _pulse(_p,0.25,0.44,0.51,0.67)
		_smile = 0.93 if back or _cancelled else 0.47

func _wings(dt: float) -> void:
	var meeting: Node = _route.meeting
	var ease := 1.0 if _first else 1.0-exp(-7.5*dt)
	var head := pip.position+Vector3.UP*0.61
	var facing := _pip_heading-head
	var look := _pip_aim-head
	var speed := _pip_speed
	pip.rotation.y = lerp_angle(pip.rotation.y,atan2(-facing.x,-facing.z),ease)
	var yaw := angle_difference(pip.rotation.y,atan2(-look.x,-look.z))
	var lean := 0.059+speed*0.19+0.021*sin(_clock*4.0)
	_rig.reset_bone_poses()
	meeting._pip_turn("body",Vector3.RIGHT,lean)
	meeting._pip_turn("head",Vector3.UP,clampf(yaw,-0.55,0.55))
	var pitch := -atan2(look.y,Vector2(look.x,look.z).length())
	meeting._pip_turn("head",Vector3.RIGHT,clampf(pitch,-0.43,0.46)+0.22*_nod-lean*0.52)
	meeting._pip_turn("head",Vector3.BACK,0.12*_smile+0.041*sin(_clock*3.6))
	_wing += dt*(27.7+6.5*speed)
	for side: String in ["_l","_r"]:
		var sign_x := 1.0 if side == "_l" else -1.0
		var flutter := 0.34+0.34*sin(_wing+0.06*sign_x)
		meeting._pip_turn("wing"+side,Vector3.UP,flutter*sign_x)
		meeting._pip_turn("wing"+side,Vector3.BACK,(0.24+0.13*speed)*sign_x)
		meeting._pip_turn("leg"+side,Vector3.RIGHT,0.17+speed*0.55+sign_x*(0.13*sin(_clock*4.5)+0.37*_nod))
	meeting._pip_controls.aim_arm("_l",pip.global_basis*Vector3(-0.09,-0.122+0.14*_nod,0.035-0.14*_nod))
	var palm: Vector3 = meeting._pip_controls.aim_arm("_r",
		pip.global_basis*Vector3(0.084-0.06*_raise,-0.142+0.156*_raise,-0.098-0.084*_raise),1.0,0.84)
	_pip_grip = to_local(palm)
	var blink: float = meeting._pip_controls.blink(_clock)
	var surprise := 0.48*(1.0-smoothstep(0.15,0.78,_p)) if _phase == "notice" else 0.0
	meeting._pip_controls.face({
		"Expr_Happy": 0.78*clampf(_smile,0.0,1.0)*(1.0-surprise),
		"Expr_Surprised": surprise,
		"Look_Left": 0.48*maxf(yaw,0.0), "Look_Right": 0.48*maxf(-yaw,0.0),
		"Look_Up": minf(0.48*maxf(-pitch,0.0),1.0),
		"Look_Down": minf(0.48*maxf(pitch,0.0),1.0),
		"Brow_Raise_R": 0.21*_nod*(1.0-surprise),
		"Blink_L": blink, "Blink_R": blink,
	})
	_route.guide._gold.position = pip.position+Vector3.UP*0.44
	_route.guide._gold.light_energy = 0.37+0.11*_smile

func _bearer(dt: float) -> void:
	var ease := 1.0 if _first else 1.0-exp(-7.9*dt)
	var face := _sorrel_heading-sorrel.position
	sorrel.rotation.y = lerp_angle(sorrel.rotation.y,atan2(face.x,face.z),ease)
	var tilt := -0.11-0.17*_nod+0.068*sin(_clock*3.1)
	sorrel.perform(dt,&"Idle",_sorrel_aim,tilt,_smile,0.37,_arm,0.0)
	var flying := smoothstep(0.012,0.13,absf(sorrel.position.y-2.2))
	if _contact:
		_contact.visible = _shadow and flying < 0.05
	var beat := sin(_wing*0.91)*(0.18+0.13*_sorrel_speed)*flying
	sorrel._turn(RESIDENT.Joint.WING_L,Vector3.UP,beat)
	sorrel._turn(RESIDENT.Joint.WING_R,Vector3.UP,-beat)
	_berry_grip = to_local(sorrel._right.to_global(Vector3(0.151,0.31,0.024)))

func _tool(at: Vector3, goal: Vector3, tilt: float) -> Transform3D:
	var dir := goal-at
	var yaw := atan2(-dir.z,dir.x)
	return Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,-tilt),at)

func _palm_world() -> Vector3:
	var rig: Skeleton3D = _route.opening.player_skeleton()
	var hand := rig.find_bone("hand_r")
	if hand < 0:
		return Vector3(26.55,2.90,-34.65)
	var grip := ChibiPosePreset.station_palm_offset(rig,&"hand_r")
	return to_local(rig.to_global(rig.get_bone_global_pose(hand)*grip.origin))

func _tools(full: bool) -> void:
	var web_tilt := _pulse(_p,0.28,0.64,0.95,1.0) if _phase == "offer" and not _cancelled else 0.0
	var sharing_tilt := _pulse(_p,0.26,0.49,0.78,0.95) if sharing else 0.0
	var pool := WELL+VESSELS.POOL
	var other := _pip_grip+(_pip_heading-pip.position)
	if _fetch or sharing:
		other = _child if _gift else _berry_grip
	if _phase == "offer" and _pip_job:
		other = _target
	var tip := web_tilt*0.83 if _pip_job else 0.0
	if _fetch and _pip_job and not _partner:
		other = pool
		tip = _dip*0.51
	_kit.shell.transform = _tool(_pip_grip,other,tip-0.059)
	dipper.global_transform = global_transform*_kit.shell.transform
	_cup = _kit.shell.transform*VESSELS.CUP
	var pitch := 0.73*sharing_tilt if not _gift else 0.0
	var aim := _berry_grip+(_sorrel_heading-sorrel.position)
	if _fetch and (_partner or not _pip_job):
		aim = pool
		pitch = _dip*0.75
	elif _phase == "share":
		aim = _cup
	elif _phase == "offer" and not _pip_job:
		aim = _target
		pitch = web_tilt*0.82
	ewer.transform = _tool(_berry_grip,aim,pitch)
	var brim := ewer.transform*Vector3(0.112,0.081,0)
	flask.visible = _gift and _p>0.07 and _p<0.96
	if _gift:
		var hand := _palm_world()
		var lift := _pulse(_p,0.07,0.14,0.90,0.96)
		var to := _cup if _pip_job else brim
		# Pivot on the loop in her palm. Let the actual wrist
		# height limit the tilt to leave a short fall into the cup.
		var spout := VESSELS.NECK - VESSELS.HANDLE
		var drop := clampf((to.y+0.045-hand.y)/spout.length(),-1.0,1.0)
		var angle := clampf(atan2(spout.y,spout.x)-asin(drop),0.0,0.68)
		var grip := _tool(hand,pool.lerp(to,smoothstep(0.23,0.43,_p)),sharing_tilt*angle)
		grip.basis = grip.basis.scaled(Vector3.ONE*maxf(0.01,lift))
		grip.origin -= grip.basis*VESSELS.HANDLE
		flask.transform = grip
	var cup := 1.0 if full and _pip_job else 0.0
	var jug := 1.0 if full and not _pip_job else 0.0
	var gift := 0.0
	if _fetch:
		if _pip_job and not _partner:
			cup = smoothstep(0.28,0.54,_p)
		else:
			jug = smoothstep(0.28,0.54,_p)
	if sharing:
		var passed := smoothstep(0.48,0.82,_p)
		cup = passed if _pip_job else 0.0
		jug = passed if not _pip_job else (0.0 if _gift else 1.0-passed)
		gift = smoothstep(0.19,0.32,_p)*(1.0-passed) if _gift else 0.0
	if _phase == "offer" and not _cancelled:
		var left := 1.0-smoothstep(0.66,1.0,_p)
		cup *= left
		jug *= left
	_kit.levels(_clock,cup,jug,gift)
	if sharing:
		pour_from = (flask.transform if _gift else ewer.transform)*VESSELS.NECK
		pour_to = _cup if _pip_job else brim
	else:
		pour_from = _kit.shell.transform*(VESSELS.CUP+Vector3.RIGHT*0.068) if _pip_job else ewer.transform*VESSELS.NECK
		pour_to = _target
	var width := maxf(_exchange,_offer if full else 0.0)
	_kit.flow(pour_from,pour_to,_clock,width)
	pouring = stream.visible

func reset() -> void:
	if not _kit:
		return
	if is_instance_valid(pip):
		pip.transform = _pip_pose
		pip.physics_interpolation_mode = _pip_mode
		pip.reset_physics_interpolation()
		_rig.reset_bone_poses()
		_route.meeting._pip_controls.face(_pip_face_start)
		_route.guide._gold.position = _gold_origin
		_route.guide._gold.light_energy = _gold_energy
	if is_instance_valid(sorrel):
		sorrel.transform = _sorrel_pose
	if is_instance_valid(_contact):
		_contact.visible = _shadow
	if is_instance_valid(dipper):
		dipper.transform = _tool_pose
		dipper.physics_interpolation_mode = _tool_mode
		dipper.reset_physics_interpolation()
		_old_water.visible = _wet
	_kit.free()
	_kit = null
	_takeoff = -1
	_skim = false
	pip = null
	sorrel = null
	dipper = null
	_contact = null
	_rig = null
	_old_water = null
	ewer = null
	stream = null
	flask = null
	spring = null
	_clock = 0.0
	_wing = 0.0
	pouring = false
	sharing = false
	_route = null
	_pivot = null
	_arriving = false
	_start_seeds(false)
