extends Node3D
## This is a view of the morning, not another simulation. It never writes a
## record, starts a timer, handles input or changes the camera.
const RISE := preload("res://features/hollow/immersion/rise.gd")
const GREEN := preload("res://features/hollow/immersion/tufts.gd")
const VERGE := preload("res://features/hollow/immersion/verge/hedgerow.gd")
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const WATCH := preload("res://features/hollow/immersion/watch.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const CHORUS := preload("res://features/hollow/immersion/chorus.gd")
const SOUNDS := preload("res://features/hollow/immersion/soundscape.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const PLANTS := preload("res://features/hollow/immersion/underfoot/understory.gd")
const CUP := preload("res://features/hollow/immersion/nesting/lining.gd")
const SPRING := preload("res://features/hollow/immersion/nesting/spring.gd")
const AIR := preload("res://features/hollow/immersion/windfall.gd")
const STREAM := preload("res://features/hollow/immersion/stream/hearing.gd")
const FAMILY := preload("res://features/hollow/immersion/family/family.gd")
const AIR_MIX := preload("res://features/hollow/immersion/canopy/acoustics.gd")
const LIGHTS := preload("res://features/hollow/immersion/lantern/lights.gd")
const NAP := preload("res://features/hollow/immersion/nap/nap.gd")
const SHELTER := preload("res://features/hollow/immersion/shelter/underwing.gd")
const SIGHT := preload("res://features/hollow/immersion/wren/sight.gd")
const COPYCAT := preload("res://features/hollow/immersion/verge/copycat.gd")
const GUEST := preload("res://features/hollow/immersion/orchard/visit.gd")
const WINTER := preload("res://features/hollow/immersion/winter/winter.gd")
var winter := WINTER.new()
var guest := GUEST.new()
var echo := COPYCAT.new()
var sight := SIGHT.new()
var nap: NAP
var shelter: SHELTER
var _wet := -.1
var lights: LIGHTS
var acoustics := AIR_MIX.new()
var family: FAMILY
var stream: STREAM
var year := YEAR.new()
var spring := SPRING.new()
var plants: PLANTS
var cup: CUP
var air: AIR
var _chill := -1.
var visitors: Array[VISITOR] = []
var birds: Array[WREN] = []
var chorus := CHORUS.new()
var sounds: SOUNDS
var twig: VERGE
var tufts: GREEN
var _day: Node3D
var _clock: Node
var _feet := Vector3.INF
var _day_id := -1
var _elapsed := .0
var _speed := .0
var _rest := .0
var _active := false


func setup(day: Node3D) -> void:
	if _active:
		return
	name = "UnderTheWillow"
	_day = day
	_clock = day._clock
	var rise := RISE.new()
	add_child(rise)
	rise.setup()
	tufts = GREEN.new()
	add_child(tufts)
	tufts.setup()
	twig = VERGE.new()
	twig.position = RISE.MARK
	add_child(twig)
	twig.setup()
	plants = PLANTS.new()
	plants.name="GroundCover"
	plants.position=RISE.MARK
	add_child(plants)
	plants.setup()
	cup=CUP.new()
	cup.name="TheFork"
	cup.position=RISE.MARK
	add_child(cup)
	cup.setup()
	family = FAMILY.new()
	family.name = "NewWings"
	add_child(family)
	lights = LIGHTS.new()
	add_child(lights)
	lights.setup()
	nap = NAP.new()
	add_child(nap)
	nap.setup()
	shelter = SHELTER.new()
	add_child(shelter)
	shelter.setup()
	air=AIR.new()
	air.name="OnTheWind"
	air.position=RISE.MARK
	add_child(air)
	air.setup(plants)
	for i in 2:
		var visit := VISITOR.new()
		visit.setup(twig.position+twig.perch(i), i)
		visitors.append(visit)
		var wren := WREN.new()
		wren.name = "Russet" if i==0 else "Chestnut"
		add_child(wren)
		wren.setup(i)
		birds.append(wren)
	sounds = SOUNDS.new()
	add_child(sounds)
	sounds.setup()
	sounds.bind_chorus(chorus)
	stream = STREAM.new()
	add_child(stream)
	stream.setup()
	chorus.cue.connect(_cue)
	_active = true
	after_sleep()
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_pre_draw.connect(_guard_view)


func after_sleep() -> void:
	if not _active:
		return
	_day_id = int(_clock.day)
	_elapsed = 0.
	_feet = Vector3.INF
	_rest = 0.
	_speed = 0.
	chorus.reset(_day_id)
	echo.reset()
	guest.wake()
	sounds.hush()
	stream.hush()
	for visit in visitors:
		visit.wake(_day_id,_day._hour())
	year.read(_day_id,_day.glen)
	cup.season(year.index,year.day)
	plants.season(year.index,year.day)
	air.reset(_day_id,year.index)
	spring.wake(cup,_day_id,year.nesting())
	family.wake(_day,year,cup,twig,_day._hour())
	_chill=-1.
	var hour: float = _day._hour()
	winter.wake(self,_day.opening,year,hour)
	var breeze := year.breeze(0.,hour)
	lights.wake(_day,year,hour,breeze)
	shelter.wake(_day_id)
	_present(breeze,hour)


func _outside_verge(feet: Vector3) -> bool:
	return feet.x>=31.1 or feet.distance_squared_to(RISE.MARK)>115.


func _quiet(feet: Vector3) -> bool:
	return _outside_verge(feet) or _occupied()


# The first private base predates the optional visit with Briar.
static func waiting_at_nest(host: Object) -> bool:
	var nest: Variant = host.get(&"briar_nest")
	return is_instance_valid(nest) and nest.has_method(&"busy") and nest.busy()


func _occupied() -> bool:
	# Chibi's friends, occupations and book always have the first word.
	if _day.cutaway>.002 \
			or _day.window_view.active or _day.armed or _day._garden_problem or _day._wait!=&"":
		return true
	# Some hosts have a nest conversation near the walking path. Respect
	# the whole visit, including pauses between lines of dialogue.
	if waiting_at_nest(_day):
		return true
	var story: Node = _day.route.story
	if is_instance_valid(story) and is_instance_valid(story.talk) and story.talk.visible:
		return true
	var host: Node = _day.opening
	if host._leaving or host.adaptive_actor.hud.is_world_modal():
		return true
	if not host.gameplay_camera.current or host._is_paused() or not host.adaptive_actor.player._controls_enabled:
		return true
	if _day.loom and _day.loom.handles():
		return true
	if _day.glen and (_day.glen.busy() or _day.glen.breakfast_active() or _day.glen.actions.visible):
		return true
	if _day.rounds and (_day.rounds.watching or _day.rounds.active):
		return true
	if _day.garden and (_day.garden.watching or _day.garden.hands.active or _day.garden.tending.phase!=&""):
		return true
	return (_day.maker and _day.maker.active) or (_day.desk and _day.desk.phase!=&"") \
			or _day.route.moss._visit>=0. or _day.route.moss._locked or _day.route.traversal._busy()


## Optional idle gaze for existing walkers. Return an actual face in route
## space for a short gesture, then give attention back to the path.
func lookout(feet: Vector3) -> Vector3:
	if not _active or not _feet.is_finite() or not feet.is_finite() or _day.beat!=&"morning" \
			or not _day.awake or _day.away or _feet.distance_squared_to(RISE.MARK)>115. \
			or feet.distance_squared_to(RISE.MARK)>57. or _occupied():
		return Vector3.INF
	if winter.glance.is_finite() and feet.distance_squared_to(winter.glance)<36.:
		return winter.glance
	var glow := lights.lookout(feet)
	if glow.is_finite():
		return glow
	var shoulder := shelter.glance(feet)
	if shoulder.is_finite():
		return shoulder
	var small := family.lookout(feet)
	if small.is_finite():
		return small
	var step := echo.lookout(feet)
	if step.is_finite():
		return step
	for i in 2:
		var v := visitors[i]
		var bird := birds[i]
		if not bird.visible or v.phase==VISITOR.Phase.AWAY:
			continue
		if v.phase==VISITOR.Phase.REST and not v.carry and v.impulse<=0. and v.song_age>1.02:
			continue
		var head := bird.transform * (bird.grip() * Vector3(0,.09,.20))
		if head.y-feet.y<4.25 and head.distance_squared_to(feet)<54.:
			return head
	return Vector3.INF


func _cue(kind: StringName, variant: int, point: Vector3, pitch: float, db: float) -> void:
	if kind==&"wren" or kind==&"answer":
		for bird in birds:
			if bird.visible and bird.position.distance_squared_to(point-Vector3.UP*.88)<.04:
				family.heard(0 if bird==birds[0] else 1)
				point = bird.transform*bird.beak()
				break
	sounds.cue(kind,variant,point,pitch,db)


# The journal suspends process callbacks. Drop a pending reply on the
# notification itself, even when the player immediately closes the book.
func _notification(what: int) -> void:
	if _active and what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_PAUSED,
			NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_silence()


func _silence() -> void:
	if not _feet.is_finite():
		return
	_feet = Vector3.INF
	guest.hush()
	var posed := 1 if winter.age>=.0 else echo.which
	winter.stop()
	echo.hush()
	if posed >= 0:
		_pose_visitor(posed)
		_contacts(sight.cut)
	chorus.hold()
	family.lesson.hush()
	lights.hush()
	shelter.rest()
	sounds.hush()
	stream.hush()


func _air_mix(dt: float, hour: float, feet: Vector3, quiet: bool, stopped: bool) -> void:
	var field = _day.route.sounds
	if not is_instance_valid(field) or not field.has_method(&"shelter"):
		return
	var level := AIR_MIX.outside(hour,year.index,feet.x,year.gust) if not stopped else .0
	field.shelter(acoustics.shape(dt,level,_day.cutaway,quiet,stopped))


func _process(delta: float) -> void:
	# The opening stops forwarding advance() while its pause book is open.
	if _active and (_day._wait!=&"" or _day._garden_problem \
			or _day.away or _day.opening._is_paused() or _day.opening._leaving):
		_air_mix(delta,0.,Vector3.ZERO,true,true)
		_silence()


func _more_visible(feet: Vector3) -> bool:
	if echo.phase!=COPYCAT.Phase.FOLLOW or echo._still<.28 or echo.which<0:
		return false
	var lens := get_viewport().get_camera_3d()
	if not lens or lens!=_day.opening.gameplay_camera:
		return false
	var near_seat := visitors[echo.which].seat
	var far_seat := visitors[1-echo.which].seat
	var centre := Vector3.UP*.6
	if not lens.is_position_in_frustum(to_global(far_seat+centre)):
		return false
	if not lens.is_position_in_frustum(to_global(near_seat+centre)):
		return true
	return SIGHT.clearer(to_local(lens.get_camera_transform().origin),feet,near_seat,far_seat)


func advance(delta: float) -> void:
	if not _active or delta<=0. or not is_finite(delta):
		return
	if _day.away or _day.beat!=&"morning" or not _day.awake or _day.opening._is_paused():
		_air_mix(delta,.0,Vector3.ZERO,true,true)
		_silence()
		return
	if _day_id != int(_clock.day):
		after_sleep()
	var feet: Vector3 = _day.route.traversal.local_feet
	if not feet.is_finite():
		_silence()
		return
	var step := minf(delta,.12)
	var gap := _feet.distance_to(feet)
	# Loading a page, travelling out of range or returning from a pause is
	# never interpreted as running at an animal.
	if gap>maxf(.92,delta*9.6):
		_speed = 0.
		guest.hush()
		winter.stop()
		echo.hush()
		chorus.hold()
		family.lesson.hush()
		lights.hush()
		shelter.rest()
		sounds.hush()
	else:
		_speed = lerpf(_speed,gap/delta,1.-exp(-delta*14.))
	_feet = feet
	var held := _occupied()
	# Forced movement in a conversation or close-up is not an approach.
	# Keep the foot position current so handing back control is quiet too.
	if held:
		_speed = 0.
	var hour: float = _day._hour()
	_air_mix(step,hour,feet,held,false)
	if feet.x>=48. or stream.active():
		stream.advance(step,feet,held,_day.glen,_day.route.sounds.river_weight)
	guest.advance(self,_day,step,feet,_speed,held,hour,year.index,_day_id)
	var quiet := _outside_verge(feet) or held
	sounds.enabled(step,not quiet)
	_elapsed += step
	var far := feet.distance_squared_to(RISE.MARK) > 175.
	_rest += step
	if far and _rest < .23:
		chorus.hold()
		return
	var dt := _rest
	_rest = 0.
	var breeze := year.breeze(_elapsed,hour)
	lights.advance(dt,_day,hour,breeze,feet,_speed,quiet)
	for i in 2:
		visitors[i].advance(dt,feet,_speed,WATCH.visiting(_day_id,hour,i),quiet)
	spring.advance(dt,feet,_speed,quiet,hour,visitors,cup)
	chorus.advance(dt,visitors,feet,not quiet,hour,breeze)
	family.advance(dt,_day,year,cup,twig,feet,_speed,hour,quiet,visitors,chorus)
	if not quiet and family.feather:
		family.feather.stir(dt,breeze,lights.dusk.wet)
	var dry := not quiet and hour >= 6.45 and hour < 10.12 and lights.dusk.exposed \
			and lights.dusk.rain < .052 and lights.dusk.wet < .19 and not lights.occupied() \
			and shelter.which < 0 and sight.cut == 0
	echo.advance(dt,feet,_speed,dry,family.lesson.branch_free(echo.needs_room()),
			visitors,chorus,dry and _more_visible(feet))
	var burst:=maxf(visitors[0].impulse,visitors[1].impulse)
	var silence:=quiet or feet.distance_to(RISE.MARK)>7.42 or hour<6. or hour>18.78
	var landing:=air.advance(dt,breeze,year.gust,burst,silence)
	var settled:=_present(breeze,hour)
	var room:=chorus.between_phrases(SHELTER.LENGTH) and family.lesson.branch_free(SHELTER.LENGTH)
	shelter.advance(dt,lights,feet,_speed,quiet,birds,visitors,room)
	if winter.cloth>=0:
		var busy := quiet or sight.cut!=0 or shelter.which>=0 or echo.which>=0 or family.lesson.interesting()
		winter.advance(dt,hour,year.chill(hour),lights,feet,_speed,busy,visitors[1],birds[1],chorus)
	if not silence and (settled or landing!=&""):
		var sound:=&"nest" if settled else landing
		var spot:=cup.target() if settled else air._end
		chorus.detail(sound,RISE.MARK+spot)


func _contact(v: VISITOR) -> float:
	if v.phase==VISITOR.Phase.AWAY:
		return 0.
	return (1.-v.flight)*(echo.contact if v.index==echo.which else 1.)


func _pose_visitor(i: int) -> void:
	var visit := visitors[i]
	var bird := birds[i]
	bird.visible = visit.phase != VISITOR.Phase.AWAY
	if not bird.visible:
		return
	bird.rotation = Vector3(visit.lean,visit.yaw,visit.bank)
	bird.position = visit.feet
	# A sip turns only the upper body. Reset its swivel before every
	# ordinary pose, including an interrupted drink or a page turn.
	if i==1 and bird._body.rotation.y!=0.:
		bird._body.rotation.y = 0.
	if visit.carry:
		spring.pose(bird,visit)
	else:
		bird.pose(visit.elapsed,visit.gaze.x,visit.gaze.y,visit.peck,visit.flight,
				visit.flap,visit.song,visit.blink,visit.crouch)


func _present(breeze:float, hour:float) -> bool:
	var chill:=year.chill(hour)
	var wet:=lights.dusk.wet if lights.dusk.exposed else .0
	if absf(_wet-wet)>.01 or absf(_chill-chill)>.005:
		_wet=wet
		nap.tone(year.leaves,chill,wet)
	if absf(_chill-chill)>.005:
		_chill=chill
		tufts.tone(year.leaves,year.petals,chill)
		twig.tone(year.leaves,chill)
	plants.advance(_elapsed,breeze,hour)
	tufts.advance(_elapsed,breeze)
	twig.advance(_elapsed,breeze,visitors[0].impulse,visitors[1].impulse)
	for i in 2:
		_pose_visitor(i)
	echo.present(birds,visitors)
	_contacts(0)
	return spring.present(birds[1],cup)


func _contacts(cut: int) -> void:
	var contact:=_contact(visitors[1])
	if visitors[1].carry:
		contact*=1.-smoothstep(.0,.074,spring._lift)
	twig.set_contacts(0. if cut & 1 else _contact(visitors[0]), 0. if cut & 2 else contact,
			birds[0].rotation.y,birds[1].rotation.y,echo.shift)


# Sample after the spring arm has settled, including frames where player
# control is paused. A cutaway changes neither the lens nor the visitor.
func _guard_view() -> void:
	if not _active or not is_inside_tree() or not is_instance_valid(_day):
		return
	var previous := sight.cut
	var camera: Camera3D = get_viewport().get_camera_3d()
	var eye := Vector3.INF
	var focus := _feet
	if camera and is_instance_valid(_day.opening) and camera == _day.opening.gameplay_camera:
		eye = to_local(camera.get_camera_transform().origin)
		# The pause book clears the last step, but the camera behind it
		# still looks over the same shoulder. Keep it clear while closing.
		if not focus.is_finite() and is_instance_valid(_day.route) and is_instance_valid(_day.route.traversal):
			focus = _day.route.traversal.local_feet
	if family.feather:
		family.feather.lens(eye,focus+Vector3.UP*.76)
	guest.lens(eye)
	var cut := sight.frame(eye,focus+Vector3.UP*.76,birds,family.bird)
	if winter.cloth>=0:
		winter.lens(eye,focus+Vector3.UP*.76,(cut & 2)!=0)
	if not (previous | cut):
		return
	_contacts(cut)
	if (previous | cut) & 4:
		var lesson := family.lesson
		twig.young_contact(.0 if cut & 4 else lesson.contact,lesson.yaw,lesson.maturity)
		var shade := 1.-smoothstep(.01,.33,lesson.position.distance_to(lesson.home))
		cup.shade(.0 if cut & 4 or not family.bird.visible else shade,lesson.maturity)
	sight.props(cup._wisp,visitors[1].carry,shelter.drop,shelter.which if shelter.drop.flight<.0 else -1)


func reset() -> void:
	if not _active:
		return
	if RenderingServer.frame_pre_draw.is_connected(_guard_view):
		RenderingServer.frame_pre_draw.disconnect(_guard_view)
	_active = false
	winter.stop()
	guest.hush()
	echo.hush()
	family.lesson.hush()
	lights.hush()
	shelter.rest()
	sounds.hush()
	stream.hush()
	chorus.cue.disconnect(_cue)
	_day = null
	_clock = null
	hide()
	queue_free()
