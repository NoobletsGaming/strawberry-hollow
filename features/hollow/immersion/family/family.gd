extends Node3D
## Local observations only. The family lives on the existing perch and has
## no simulation tick, clock, inputs, player references or persisted fields.
const DOWN := preload("res://features/hollow/immersion/family/down.gd")
const BROOD := preload("res://features/hollow/immersion/family/brood.gd")
const LESSON := preload("res://features/hollow/immersion/family/lesson.gd")
const YOUNG := preload("res://features/hollow/immersion/family/young.gd")
const SCRAP := preload("res://features/hollow/immersion/family/remnant.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const PAIR := preload("res://features/hollow/immersion/visitor.gd")
const CUP := preload("res://features/hollow/immersion/nesting/lining.gd")
const TWIG := preload("res://features/hollow/immersion/verge/hedgerow.gd")
const CALLS := preload("res://features/hollow/immersion/chorus.gd")
const MARK := preload("res://features/hollow/immersion/rise.gd").MARK
var brood := BROOD.new()
var lesson := LESSON.new()
var bird: YOUNG
var feather: DOWN
var clipping: SCRAP
var _away := false


func wake(day: Node, year: YEAR, cup: CUP, twig: TWIG, hour: float) -> void:
	_away = false
	if cup._stage>0:
		brood.read(day,year)
	else:
		brood.today(year,false,{},[])
	if not clipping and (brood.cloth>=0 or brood.flower!=""):
		clipping = SCRAP.new()
		clipping.name = "Offcuts"
		clipping.position = MARK
		add_child(clipping)
		clipping.setup()
	if clipping:
		clipping.dress(cup._stage,brood.cloth,brood.flower)
	if clipping and DOWN.eligible(year,cup._stage,brood.flower_day):
		if not feather:
			feather = DOWN.new()
			feather.name = "AfterTheFlight"
			add_child(feather)
		feather.seat(clipping,cup._stage,brood.flower_day)
	elif feather:
		feather.empty()
	if not bird and brood.maturity>=0.:
		bird = YOUNG.new()
		bird.name = "LittleOne"
		add_child(bird)
		bird.setup()
	lesson.wake(year.absolute,brood.maturity,brood.visiting(hour),MARK+cup.target(),MARK+twig.foothold())
	twig.young_contact(.0,.0,.0)
	cup.shade(.0,.0)
	_pose(twig,cup)


func heard(which: int) -> void:
	if bird and bird.visible:
		lesson.heard(which)


func lookout(feet: Vector3) -> Vector3:
	if bird and bird.visible and lesson.interesting():
		var point := bird.transform * bird.face()
		if point.y-feet.y<3.6 and point.distance_squared_to(feet)<42.:
			return point
	return Vector3.INF


func _pose(twig: TWIG, cup: CUP) -> void:
	if not bird:
		return
	bird.visible = lesson.phase!=LESSON.Phase.HIDDEN
	if not bird.visible:
		return
	# The small claws share the slope of the curved crown when they land.
	bird.position = lesson.position
	bird.basis = Basis(Vector3.BACK,lesson.roll)*Basis(Vector3.UP,lesson.yaw)*Basis(Vector3.RIGHT,lesson.lean)
	bird.pose(lesson.moment,lesson.maturity,lesson.gaze,lesson.crouch,lesson.wing,lesson.beat,
			lesson.voice,lesson.blink,lesson.tucked)
	cup.shade(1.-smoothstep(.01,.33,lesson.position.distance_to(lesson.home)),lesson.maturity)
	twig.young_contact(lesson.contact,lesson.yaw,lesson.maturity)


func advance(dt: float, day: Node, year: YEAR, cup: CUP, twig: TWIG, feet: Vector3,
		speed: float, hour: float, quiet: bool, visitors: Array[PAIR], chorus: CALLS) -> void:
	# Look for changes since waking only on the far side of the path. A
	# clipping can be present on the way home, never pop in before our eyes.
	var far := feet.distance_squared_to(MARK)
	if far>241.:
		_away = true
	elif _away and far<182. and cup._stage>0:
		wake(day,year,cup,twig,hour)
	if not bird or brood.maturity<0.:
		return
	lesson.advance(dt,feet,speed,hour,brood.visiting(hour),quiet,visitors,chorus.listening())
	_pose(twig,cup)
	if quiet or not bird.visible or far>39.:
		return
	if lesson.answer>=0:
		chorus.small(&"peep",lesson.answer,bird.transform*bird.beak(),lesson.rate)
	if lesson.impact>=0:
		chorus.small(&"hop",lesson.impact,bird.position,1.-lesson.maturity*.08)
	if lesson.answer>=0 or lesson.impact>=0:
		for adult in visitors:
			adult.notice(bird.transform*bird.face(),1.24 if lesson.answer>=0 else .77)
