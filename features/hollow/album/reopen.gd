extends RefCounted
## Reconstruct the same actors, clothes, ink and beads. Running a cut
## forward is only used for the linear parts before the first free walk.
## After the Tree, the world ledger always wins over an older bookmark.
const AT := preload("res://features/hollow/album/place.gd")
const HOME := preload("res://features/act_opening/arrival_record.gd")
const TRAIL := preload("res://features/act_opening/field_trail.gd")
const WALK := preload("res://features/hollow/trail/traversal.gd")
const COMMONS := preload("res://features/hollow/council/craft/workroom.gd")
const FRAME := preload("res://features/hollow/workshop/workshop.gd")
const EARLY := preload("res://features/hollow/morning/return.gd")

static func restore(s: Node, place: Dictionary, record: Dictionary) -> void:
	var matched := AT.matches(place,record)
	if not record.is_empty():
		EARLY.resume(s,record)
		if matched:
			_settled(s,place)
	elif not matched:
		s._start_ride()
	else:
		s.photo_pose = StringName(place.pose)
		match place.part:
			"ride":
				s._start_ride()
				s.advance(minf(54.,place.time))
			"arrival","wait","photo","departure","dash":
				_at_house(s,place)
			"inside","box","lunch","home_complete","porch","departed":
				_in_house(s,place)
			"bank","small","meeting","hollow":
				_below(s,place)
			_:
				s._start_ride()
	if matched:
		s.elapsed = float(place.playtime)
		if String(s.phase)==place.part:
			s.phase_time = float(place.time)
	s._ensure_phase_camera()

static func _at_house(s: Node, d: Dictionary) -> void:
	s._on_ride_finished()
	if d.part=="arrival":
		s.advance(minf(6.999,d.time))
		return
	s.advance(7.01)
	s.wait_elapsed = d.wait
	s.request_count = int(d.tugs)
	s.photo_ready = d.called
	if d.part=="wait":
		_human(s,d)
		s._update_stage()
		return
	s.set_player_position(AT.point(d.start) if AT.point(d.start).distance_to(s.PHOTO_MARK)<2.5 else s.PHOTO_MARK)
	s._begin_photo()
	if d.part!="photo":
		s.shutter_count = 1
		s._beeps_played = 3
		s._change_phase(&"departure" if d.part=="departure" else &"dash")
	elif d.time >= 3.:
		s.shutter_count = 1
		s._beeps_played = 3
	else:
		s._beeps_played = int(clampf(ceili(d.time-.05),0.,3.))
	s.advance(minf(d.time,s.DURATIONS[s.phase]-.0001))

static func _in_house(s: Node, d: Dictionary) -> void:
	s._on_ride_finished(true)
	HOME.restore(s,d.gear)
	if d.part=="departed" and d.has("pitch"):
		s.trail.kickabout.restore(s.trail.ball_motion,d.pitch)
		s.trail._ball.position=s.trail.ball_motion.position
	s.shutter_count = 1
	if d.crossed:
		s.trail._set_dirt()
	if d.part=="lunch":
		s._start_lunch()
		s.advance(minf(d.time,50.0))
	elif d.part=="box":
		s.set_player_position(Vector3(1.65,3.10,-1.68))
		s.request_home_box()
		s.advance(minf(d.time,7.0))
	else:
		_human(s,d)

static func _human(s: Node, d: Dictionary) -> void:
	var p := AT.point(d.feet)
	var garden: bool = d.part=="wait" and absf(p.x)<21. and p.z>0. and p.z<21.
	var home: bool = d.part in ["inside","home_complete","porch"] and absf(p.x)<15. and p.z > -16. and p.z<10.
	var outside: bool = d.part=="departed" and p.x> -16. and p.x<221. and p.z> -95. and p.z<25.
	if (garden or home or outside) and p.y> -2.5 and p.y<7.1:
		s.set_player_position(p)
		_look(s,d)
		_settle(s,p,s.PHOTO_MARK if garden else Vector3(3.,.12,3.1) if outside else Vector3(3.,.12,-1.0))

static func _below(s: Node, d: Dictionary) -> void:
	s._on_ride_finished(true)
	HOME.restore(s,{"version":2,"checkpoint":"park","photo_pose":d.pose,
		"map_taken":true,"invited":true,"trainers":true,"goggles":true,"scarf":true,"window_seen":true})
	s.shutter_count=1
	s.trail._set_dirt()
	s._start_bank()
	if d.part=="bank":
		s.advance(minf(d.time,s.bank.RECOVERY_END-.0001))
		return
	s.bank._cue_index = 6
	s.bank.advance(s.bank.RECOVERY_END)
	s._change_phase(&"small")
	if d.part=="small":
		var p := AT.point(d.feet)
		var local: Vector3 = s.trail.mini_to_cm(p)
		if local.x>=-5. and local.x<=250. and absf(local.y)<100. and absf(local.z)<3. and not s.bank.at_meeting(p):
			s.set_player_position(p)
			_look(s,d)
			_settle(s,p,s.trail.mini_point(3,0,.15))
		s.bank.map_checks=int(d.map)
		s._enable_runner()
		return
	var start: Vector3 = s.trail.mini_point(190,45,0)
	if d.part=="meeting" and AT.point(d.start).distance_to(s.meeting._seat)<13.:
		start = AT.point(d.start)
	s.set_player_position(start)
	s._overlay.hide()
	s._change_phase(&"meeting")
	s.meeting.begin()
	if d.part=="meeting":
		s.meeting.advance(minf(d.time,s.meeting.END-.0001),true)
		return
	s.meeting.advance(s.meeting.END,true)
	s._change_phase(&"hollow")
	s.hollow.begin()
	_at_silk(s,d)

static func _at_silk(s: Node,d: Dictionary) -> void:
	var h = s.hollow
	if d.scene=="tending":
		h.advance(minf(d.since,h.TEND-.00001))
		return
	h.took_dipper = d.took
	h.returned_with = int(d.count)
	h.web.restore_water(h.returned_with,d.beads)
	h.cursor = Vector2(d.cursor[0],d.cursor[1]).clamp(Vector2.ZERO,Vector2.ONE)
	if d.scene!="route":
		h._enter(StringName(d.scene))
		# First settle the hand and lay out only the drops that actually
		# landed. A pour still in the air resumes on the next ordinary tick.
		h.advance(clampf(d.since,.0001,60.))
		if d.scene=="placing":
			h.since = d.since
			if d.has("pour"):
				h._landing = Vector2(d.pour.aim[0],d.pour.aim[1])
				h._dip_time = d.pour.elapsed
				h._landed = d.pour.touched
				h._waiting_to_return = d.pour.back
				h.pip.dip(h.web.target(h._landing))
				h.pip._pour = h._dip_time
			if d.has("hum"):
				h._answer_at = h.since+d.hum.after
				h._high_note = d.hum.high
			h.advance(0.)
		return
	h._leave_clearing()
	var r = h.route
	if d.route=="map":
		var t := minf(d.since,r.paper.DURATION-.0001)
		r.advance(t)
		return
	r._walk()
	var path = r.traversal
	path.has_climbed = d.climb
	path.has_balanced = d.balance
	path.has_swung = d.swing
	path._checkpoint = int(d.crossing)
	if d.route=="tree":
		_restore_council(r,d)
	else:
		r.since = d.since
		if d.vine or d.crossing>=2:
			path._reached = true
			path._wood.unwind(1.)
			path.swing.reset_fixture()
			path.swing.enabled=true
			path.swing.show()
			path.vine_free=true
		_walk_to(s,d)
		r.guide.return_to_friend()
		s.gameplay_camera.make_current()

static func _restore_council(r: Node,d: Dictionary) -> void:
	var path = r.traversal
	path.restore_east()
	path.at_mark(Vector3(0,2.24,-31.07),0.)
	r._arrive()
	var elders = r.council
	var idx: int = elders.BEATS.find(StringName(d.council))
	if d.council=="wait":
		elders.deferred = true
		elders.beat = &"wait"
		elders.stood_beside=true
		elders.heard_elders=true
		elders._release_player()
		_walk_to(r.opening,d)
	elif idx>=0:
		elders._set_beat(idx)
		elders.stood_beside=idx>=elders.BEATS.find(&"stand")
		elders.heard_elders=idx>=elders.BEATS.find(&"try")
	elders.advance(minf(d.beat,10.))

static func _settled(s: Node,d: Dictionary) -> void:
	var route = s.hollow.route
	var day = route.day
	# At the shelter and bed only settled actions count. Let the original
	# camera finish the handoff when the player was in a locked performance.
	if d.progress in ["morning","home"] and day.beat==StringName(d.day_part):
		day.elapsed = d.day_at
	if d.progress=="morning" and (day._garden_problem or not is_instance_valid(day.garden)):
		return
	if d.progress in ["morning","home","twig","moss","carry","help","weave","rest","promise"]:
		_walk_to(s,d)
		if is_instance_valid(day.lens) and day.beat in [&"home",&"morning"]:
			day.lens.frame(0.,route.traversal.local_feet)

# Older pages may place Chibi on bare ground that has since acquired a
# woven stool, a hearth or the four posts of the work shelter. Check the
# actual footprints before probing the support. A tabletop is not a floor.
static func _occupied(p: Vector3, center: Vector3, size: Vector3, yaw := 0.) -> bool:
	var d := (p - center).rotated(Vector3.UP, -yaw)
	var h := size * .5
	return d.y <= h.y+.13 and d.y >= -h.y-1.04 and absf(d.x) <= h.x+.235 and absf(d.z) <= h.z+.235

static func _clear_floor(p: Vector3, weaving: bool) -> Vector3:
	if weaving and _occupied(p, FRAME.SITE + Vector3.UP*.69, Vector3(1.97,1.38,1.18)):
		return FRAME.SITE + Vector3(0,.024,1.18)
	if _occupied(p,COMMONS.HEARTH_AT,COMMONS.HEARTH_SIZE) or _occupied(p,COMMONS.BENCH_AT,COMMONS.BENCH_SIZE,COMMONS.BENCH_YAW):
		return Vector3(1.38,2.224,-33.52)
	return p

static func _walk_to(s: Node,d: Dictionary) -> void:
	var r = s.hollow.route
	var path = r.traversal
	var feet := AT.point(d.feet)
	var safe: Vector3 = path.local_feet
	var north := -feet.z
	var in_glen: bool = is_instance_valid(r.day.glen) and r.day.glen.contains(feet)
	if in_glen:
		safe = r.day.glen.safe_point(feet)
	elif path.bend_open and feet.x>17.45 and feet.x<31.53 and north>29.0 and north<45.65 \
			and (north<32.6 or feet.x>24.0):
		safe = Vector3(26.92,2.24,-33.6) if feet.x>23.68 else Vector3(20.64,2.24,-31.)
	elif path.east_open and feet.x>4.6 and feet.x<18.6 and north>=28.5 and north<36.45:
		safe = Vector3(11.2,2.24,-32.12) if feet.x>10.2 else Vector3(5.56,2.24,-32.7)
	elif absf(feet.x)<=5.90 and north> -3.6 and north<36.1:
		safe = WALK.CHECKPOINTS[int(d.crossing)]
	else:
		return
	var at := feet
	# Immediately after a step or a release, is_on_floor can still be
	# false a few millimetres above a valid surface. The support test
	# below can choose that surface more accurately than a distant mark.
	if (in_glen and not AT.usable(feet,safe)) or (not in_glen and (feet.y<-.10 or feet.y>3.24)):
		at=safe
	if north>18.95 and north<26.77 and feet.y<2.14:
		at=safe
	if not in_glen:
		at=_clear_floor(at,is_instance_valid(r.day.loom))
	path.at_mark(at,float(d.face))
	_look(s,d)
	if not at.is_equal_approx(safe):
		_settle(s,path.to_global(at),path.to_global(safe))

static func _look(s: Node,d: Dictionary) -> void:
	var player: ChibiPlayer = s.adaptive_actor.player
	s.runner.rotation.y = float(d.face)
	player._camera_pitch=clampf(float(d.look[1]),player.MIN_CAMERA_PITCH,player.MAX_CAMERA_PITCH)
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,float(d.look[0])),s.player_position()))
	player.refresh_camera_target()
	s.runner.reset_physics_interpolation()

static func _settle(s: Node,desired: Vector3,backup: Vector3) -> void:
	# Bodies registered by _ready reach the physics space on the first tick.
	# Respect input or a transition that moved the child in the meantime.
	var phase: StringName = s.phase
	var weak: WeakRef = weakref(s)
	s.get_tree().physics_frame.connect(func():
		var open = weak.get_ref()
		if not is_instance_valid(open) or not open.is_inside_tree() or open.phase!=phase \
				or not is_instance_valid(open.runner) or open.player_position().distance_to(desired)>.13:
			return
		var body: CharacterBody3D = open.runner
		var space := body.get_world_3d().direct_space_state
		if not space: return
		var pos := desired
		var picked := false
		for offset: Vector3 in [Vector3.ZERO,Vector3.RIGHT,Vector3.FORWARD,Vector3.LEFT,Vector3.BACK]:
			var start := desired+offset*.38
			var query := PhysicsRayQueryParameters3D.create(start+Vector3.UP*.39,start-Vector3.UP*1.1,body.collision_mask,[body.get_rid()])
			var ground := space.intersect_ray(query)
			if ground.is_empty() or ground.normal.y<.60: continue
			var candidate: Vector3 = ground.position+Vector3.UP*.014
			if offset==Vector3.ZERO and absf(candidate.y-desired.y)<.04:
				candidate = desired
			var room := PhysicsShapeQueryParameters3D.new()
			var sphere := CapsuleShape3D.new()
			sphere.radius=.19
			sphere.height=.89
			room.shape=sphere
			room.collision_mask=body.collision_mask
			room.exclude=[body.get_rid()]
			room.transform = Transform3D(Basis.IDENTITY,candidate+Vector3.UP*.52)
			if space.intersect_shape(room,1).is_empty():
				pos = candidate
				picked = true
				break
		open.set_player_position(pos if picked else backup)
		if is_instance_valid(open.hollow.route):
			open.hollow.route.traversal._read_feet()
	,CONNECT_ONE_SHOT)
