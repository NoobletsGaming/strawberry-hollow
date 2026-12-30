extends RefCounted
## Only the visible actor leaves the dry approach. The one traversal
## body stays where it boarded until the last step reaches dry land.
## Boat and cargo belong to the existing cast_off and the shared clock.
const F := preload("res://features/hollow/glen/ferry_book.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const STOP := preload("res://features/hollow/glen/ferry_stops.gd")
const SADDLE := preload("res://features/hollow/glen/blooms/reed_saddle.gd")
const PLAYER := preload("res://features/hollow/glen/reed_player.gd")
const RAMP := preload("res://features/hollow/glen/land/reed_ramp.gd")
const CAMERA := preload("res://features/hollow/glen/land/reed_camera.gd")

enum { APPROACH, BOARD, READY, DRIFT, LAND }
const BOARD_TIME := 2.26
const LAND_TIME := 3.61

var yard: Node3D
var glen: Node3D
var saddle: Node3D
var ramp: Node3D
var actor: SkeletonModifier3D
var hip := Transform3D.IDENTITY
var feet := Transform3D.IDENTITY
var source := 0
var target := 1
var side := -1
var seated := .0
var active := false
var arrived := false
var wave := .0
var _wave_time := -1.0
var _waved := false
var _near := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _cast := -1
var _open_seat := Transform3D.IDENTITY

func begin(host: Node3D, index: int) -> bool:
	yard = host
	glen = yard.glen
	var d: Dictionary = glen.record.state
	var rig: Skeleton3D = glen.opening.player_skeleton()
	if not is_instance_valid(rig) or not yard.installed or not STOP.can_ride(d,index):
		return false
	source = index
	target = 1-index
	side = -1 if source == F.EAST else 1
	_to = LANE.shore_pose(target)
	var dry: Vector3 = glen.safe_point(_to.origin)
	if dry.distance_to(_to.origin) > .20:
		return false
	_to.origin = dry
	if not is_instance_valid(saddle):
		saddle = SADDLE.new()
		saddle.name = "UnderTheGunwale"
		yard.boat._hull.add_child(saddle)
		saddle.setup()
	if not is_instance_valid(ramp):
		ramp = RAMP.new()
		ramp.name = "APlaitOfReeds"
		yard.reach.add_child(ramp)
		ramp.setup()
	actor = PLAYER.new()
	actor.name = "SittingOnTheReed"
	rig.add_child(actor)
	if not actor.begin(glen):
		actor.queue_free()
		actor = null
		ramp.hide()
		saddle.hide()
		return false
	# Start at the visible walk pose, even if we came from behind the post.
	_near = (glen.global_transform.affine_inverse() * yard.play._from).orthonormalized()
	_near.origin = glen.route.traversal.local_feet
	wave = .0
	_wave_time = -1.0
	_waved = false
	active = true
	arrived = false
	_cast = -1
	seated = .0
	feet = _near
	saddle.show()
	ramp.show()
	saddle.present(yard.boat.pot_count(),side,1.0)
	_open_seat = saddle.seat_pose()
	_show_seat(.0)
	return true

func _show_seat(amount: float) -> void:
	saddle.present(yard.boat.pot_count(),side,amount)
	hip = yard.boat.transform*yard.boat._hull.transform*_open_seat

func press() -> void:
	if not active:
		return
	var play: RefCounted = yard.play
	match play.stage:
		APPROACH:
			play._start(BOARD)
		READY:
			# No passenger ticket or second shipment is written. Use the
			# same transaction whether watching or sitting on the ferry.
			if not STOP.can_ride(glen.record.state,source):
				play.done = true
				return
			if play._keep("cast_off"):
				_cast = glen.record.state.ferry.cast
				play._start(DRIFT)
		DRIFT:
			if _wave_time < .0 and F.moving(glen.record.state):
				_wave_time = .0
				_waved = true
				yard.boat.respond("touch")
				glen.sound.cue("rustle","bell",source+3,yard.boat.position)

func _over_reeds(along: float,back: bool) -> Transform3D:
	# The sole target underneath the basket faces away from the hull.
	# Approach looking ahead, turn at the lip, then face the same way
	# on the first step down. On the arc the toes follow its tangent.
	var pose: Transform3D = ramp.standing(along)
	var a: Transform3D = ramp.standing(maxf(.0,along-.026))
	var b: Transform3D = ramp.standing(minf(1.0,along+.026))
	var direction := (b.origin-a.origin)*(-1.0 if back else 1.0)
	var toward := atan2(direction.x,direction.z)
	var out := atan2(hip.basis.z.x,hip.basis.z.z)
	var turn := smoothstep(.72,.996,along)
	if back:
		turn = smoothstep(.91,1.0,along)
		toward = lerp_angle(toward,out,turn)
	else:
		var angle := wrapf(out-toward,-PI,PI)
		# Boarding is a half-turn. Pick a consistent shoulder so a
		# tiny bob at the waterline cannot swap the direction.
		if absf(angle)>2.12 and signf(angle)!=float(side):
			angle += TAU*side
		toward += angle*turn
	pose.basis = Basis(Vector3.UP,toward)
	return pose

func _step(p: float,delta: float) -> float:
	var play: RefCounted = yard.play
	var d: Dictionary = glen.record.state
	var walking := .0
	var bank := source
	var spread := 1.0
	var along := 1.0
	var width := 1.0
	seated = 1.0
	match play.stage:
		APPROACH:
			width = smoothstep(.0,.50,p)
			spread = smoothstep(.06,.62,p)
			along = .0
			seated = .0
			walking = sin(PI*smoothstep(.0,.58,p))
		BOARD:
			along = smoothstep(.12,BOARD_TIME-.58,p)
			seated = smoothstep(BOARD_TIME-.66,BOARD_TIME,p)
			walking = sin(PI*along)
			if p >= BOARD_TIME:
				play._start(READY)
		DRIFT:
			spread = 1.0-smoothstep(.0,.42,p)
			if d.ferry.side != target or d.ferry.cast != _cast:
				play.done = true
			elif not F.moving(d):
				play._start(LAND)
				_wave_time = -1.0
				wave = .0
		LAND:
			bank = target
			spread = smoothstep(.0,.54,p)*(1.0-smoothstep(LAND_TIME-.33,LAND_TIME,p))
			seated = 1.0-smoothstep(.37,.92,p)
			along = 1.0-smoothstep(.90,LAND_TIME-.34,p)
			walking = sin(PI*along)
			width = 1.0-smoothstep(1.63,2.25,p)
			if p >= LAND_TIME:
				play.done = true
	if _wave_time >= .0:
		_wave_time += delta
		wave = smoothstep(.0,.27,_wave_time)*(1.0-smoothstep(.63,.94,_wave_time))
		if _wave_time >= .94:
			_wave_time = -1.0
	_show_seat(width)
	# Use the open hip position even while stowing the empty seat.
	# Keep the same end of the gangplank on dry ground.
	if spread > .0 or play.stage != DRIFT:
		ramp.show()
		ramp.present(bank,spread,hip)
		feet = _over_reeds(along,play.stage==LAND)
		if play.stage == APPROACH:
			feet = _near.interpolate_with(feet,smoothstep(.0,.58,p))
	else:
		ramp.hide()
		feet = hip.translated_local(SADDLE.step_at_hip())
	return walking

func shot(delta: float) -> Dictionary:
	if not active:
		yard.play.done = true
		return LANE.camera_mark(yard.t)
	var last := feet
	var walking := _step(yard.play.phase,delta)
	# The way round the bow is longer than the straight step aboard.
	# Drive the same walk clip by the distance of this step, including
	# the small turn in place, so the boots stay with the plait.
	var pace := .0
	if walking > .001 and delta > .0001:
		var stride := last.origin.distance_to(feet.origin)
		var turn := last.basis.z.angle_to(feet.basis.z)
		pace = minf(3.94,maxf(stride,.144*turn)/delta)
	glen.opening.adaptive_actor.stage_walk(pace,delta)
	actor.pose(glen.global_transform*feet,saddle,seated,delta,wave)
	var framing := seated
	if yard.play.stage == BOARD:
		framing = smoothstep(.52,BOARD_TIME,yard.play.phase)
	elif yard.play.stage == LAND:
		framing = 1.0-smoothstep(.02,1.55,yard.play.phase)
	return CAMERA.shot(yard.t,hip,feet,seated,wave,framing)

func words() -> Dictionary:
	var play: RefCounted = yard.play
	match play.stage:
		APPROACH:
			return {"label":"Climb aboard","text":"There’s a little seat tucked under the edge."}
		BOARD:
			return {"label":"","text":"One foot. Then the other."}
		READY:
			var name_here := "the nursery" if target == F.EAST and glen.record.state.ferry.found>=0 else "the far bank"
			return {"label":"Slip the loop","text":"All set for "+name_here+"."}
		DRIFT:
			var ask := "Wave" if _wave_time < .0 else ""
			var text := "The trees are moving in the water."
			if _waved:
				text = "She tipped her wings!" if yard.guide.visible else "Little rings, all the way to the reeds!"
			return {"label":ask,"text":text}
		_:
			return {"label":"","text":"There’s the reed. We’re here."}

func docked() -> bool:
	if not active or yard.play.stage != LAND or _cast < 0:
		return false
	var d: Dictionary = glen.record.state
	return F.at(d,target) and d.ferry.cast == _cast

func finish(allow_landing := true) -> void:
	if not active:
		return
	# Once the rope is tied, shortening the final walk or taking focus
	# away should leave us on that shore. Teardown never moves the actor.
	arrived = allow_landing and docked()
	active = false
	if is_instance_valid(actor):
		actor.finish()
		actor.queue_free()
	actor = null
	if is_instance_valid(saddle):
		saddle.hide()
	if is_instance_valid(ramp):
		ramp.hide()
	wave = .0
	seated = .0
	if arrived and is_instance_valid(glen) and glen.is_inside_tree():
		if glen.safe_point(_to.origin).distance_to(_to.origin)<.025:
			glen.route.traversal.at_mark(_to.origin,_to.basis.get_euler().y)
