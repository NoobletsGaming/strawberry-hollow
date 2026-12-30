extends "res://features/hollow/glen/visitors/tea_visit.gd"
## On two short breaks a day the postman stops at the table. The same bee
## and the same snail resume their rounds. A visit is never a job in the book.
const G := preload("res://features/hollow/glen/garden.gd")
const PROPS := preload("res://features/hollow/glen/keepsakes.gd")
const SECONDS := 23.0
var _last := -1
var _linger := 0.0
var _until := -1
var _elapsed := 0.0
var _day := -1
var _asked := false
var _leave := false

static func break_at(d: Dictionary) -> int:
	if not d.seen:
		return -1
	var today := G.day(d)
	var shift := posmod(17*today+23*G.season(d),44)
	var now := int(d.minute)%G.DAY
	if now >= 546+shift and now < 666+shift:
		return 2*today
	if now >= 813+shift and now < 953+shift:
		return 2*today+1
	return -1

static func off_duty(d: Dictionary, visits: Dictionary) -> bool:
	if visits.snail == -2 or visits.bee in [-2,G.H.BERRY,G.H.RAIL] or d.habitat.carry != "":
		return false
	# Regular feeding continues between flights. A bee needed on a
	# strawberry flight has priority, even if the postman is already here.
	return not G.H.ready_for_dust(d) or visits.bee < 0

func reset_visit() -> void:
	_linger = 0
	_elapsed = 0
	_asked = false
	_leave = false
	if active():
		finish()

func gather(host: Node, d: Dictionary, delta: float, eye: Vector3, step: Vector3, crowns: Array) -> void:
	var team: Node = host.guests
	var visits: Dictionary = host._visit
	var skip: bool = not d.seen or not off_duty(d,visits) or host._snack > 0.0 or host.mode in ["brush","paint","meal"] \
		or host._actor in ["bee","snail"]
	if active():
		if skip or _day != G.day(d) or d.minute > _until or step.distance_to(PROPS.TABLE) >= 23.0:
			reset_visit()
		else:
			_elapsed = minf(SECONDS,_elapsed+delta)
			_leave = _elapsed >= SECONDS
	elif not skip and host.mode == "" and step.distance_to(PROPS.TABLE) < 8.75:
		var interval := break_at(d)
		if interval >= 0 and interval != _last and team.point("bee").is_finite() and team.point("snail").is_finite():
			_linger += delta
			if _linger > 1.05:
				_last = interval
				_day = G.day(d)
				_until = d.minute+60
				_elapsed = 0
				_linger = 0
				begin(team.tea_frame("bee"),team.tea_frame("snail"),team.tea_target("bee",visits.bee,crowns),
					team.tea_target("snail",visits.snail,crowns))
	else:
		_linger = 0
	advance(delta,_elapsed/SECONDS,eye,step)

func settle_visit(host: Node) -> void:
	if not active():
		return
	if _leave:
		reset_visit()
		return
	if host.mode == "two_cups" and host._time >= .52 and _phase > .49 and _phase < .715 and \
			sip("bee") > .55 and sip("snail") > .55 and not _asked and not host.record.state.memories.has("cups"):
		_asked = true
		host._commit("share_view")

func can_watch(feet: Vector3) -> bool:
	return active() and _phase < .76 and feet.distance_to(PROPS.TABLE) <= 2.40

func line() -> String:
	if _phase < .25:
		return "He’s brought his own teacup."
	if _phase < .44:
		return "I think she’s telling him where the flowers are."
	if _phase < .64:
		return "They both lift their cups at exactly the same time."
	if _phase < .78:
		return "There. They did it again!"
	return "They’ll be off in a moment."

func shot() -> Dictionary:
	var target := PROPS.TABLE+Vector3(-.035,.73,.015)
	var shift := smoothstep(.18,.45,_phase)*(1.0-smoothstep(.69,.87,_phase))
	return {"eye":target+Vector3(.12,.87,3.49).lerp(Vector3(-.04,.63,2.23),shift),
		"aim":target,"fov":42.0}
