extends RefCounted
## The motion authority remains the live player. Never persist a body RID,
## a station binding, a velocity, or a view of someone else's save.
const KICKS := preload("res://features/hollow/park/kickabout.gd")
const WEB := preload("res://features/hollow/dew_web.gd")
const FORM := preload("res://features/hollow/morning/journey_record.gd")
const STUDY := preload("res://features/act_opening/field_trail.gd")
const WALK := preload("res://features/hollow/trail/traversal.gd")
const HOME := preload("res://features/act_opening/arrival_record.gd")

static func number(value: Variant, lo: float, hi: float) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= lo and value <= hi

static func vec(value: Variant, size: int, bound := 4096.) -> bool:
	if not value is Array or value.size()!=size:
		return false
	for v in value:
		if not number(v,-bound,bound):
			return false
	return true

static func point(values: Array) -> Vector3:
	return Vector3(values[0],values[1],values[2])

static func coords(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

static func photo_pose(label: Variant) -> bool:
	return label is String and StringName(label) in HOME.POSES

static func describe(s: Node) -> Dictionary:
	var p: Vector3 = s.player_position()
	if s.phase == &"wait" and is_instance_valid(s.photo_choices) and s.photo_choices.has_method("feet_before_preview") and s.photo_choices.previewing():
		p = s.photo_choices.feet_before_preview()
	var player: ChibiPlayer = s.adaptive_actor.player
	var phase := String(s.phase)
	var wait: float = s.wait_elapsed
	var place := {"part":phase,"time":s.phase_time,"playtime":s.elapsed,
		"feet":coords(p),"face":s.runner.rotation.y,"look":[player._camera_yaw,player._camera_pitch],
		"tugs":s.request_count,"wait":wait,"called":s.photo_ready,"pose":String(s.photo_pose),
		"gear":HOME.capture(s),"crossed":s.trail.dirt}
	var active := s.trip.read() as Dictionary
	place["progress"] = active.get("stage","")
	place["morning"] = active.get("wake_minute",0)
	place["seams"] = active.get("seams",0)
	if phase == "log_climb":
		place["part"] = "departed"
		place["feet"] = coords(STUDY.SADDLE - STUDY.LOG_FORWARD * 1.12)
	elif phase in ["photo","departure","dash"]:
		place["start"] = coords(s._photo_start)
	elif phase == "meeting":
		place["start"] = coords(s.meeting._start)
		place["time"] = s.meeting.time
	elif phase == "small":
		place["map"] = s.bank.map_checks
	elif phase == "hollow":
		var story = s.hollow
		var route = story.route
		place["scene"] = String(story.phase)
		place["since"] = story.since
		place["took"] = story.took_dipper
		var web = route.silk if route else story.web
		if web:
			var beads := []
			for drop in web._drops:
				var centre: Vector3 = drop.landing + drop.shift
				beads.append([centre.x,centre.y,drop.radius])
			place["beads"] = beads
			place["count"] = web.count
			place["cursor"] = [story.cursor.x,story.cursor.y]
			if story.phase == &"placing":
				# The cursor can move while the dipper still aims at the old spot.
				if story._dip_time >= 0.:
					place["pour"] = {"aim":[story._landing.x,story._landing.y],
						"elapsed":story._dip_time, "touched":story._landed, "back":story._waiting_to_return}
				if story._answer_at > story.since:
					place["hum"] = {"after":story._answer_at-story.since, "high":story._high_note}
		if route:
			var path = route.traversal
			var feet: Vector3 = path.to_local(p)
			var council = route.council
			place["route"] = String(route.phase)
			place["since"] = route.since
			place["feet"] = coords(feet)
			place["crossing"] = int(path._checkpoint)
			place["climb"] = path.has_climbed
			place["balance"] = path.has_balanced
			place["swing"] = path.has_swung
			place["vine"] = path.vine_free
			place["ground"] = path.grounded
			place["council"] = String(council.beat)
			place["beat"] = council.elapsed
			place["waiting"] = council.deferred
			place["day_part"] = String(route.day.beat)
			place["day_at"] = route.day.elapsed
			place["return_part"] = String(council.return_phase)
			place["at_return"] = council._return_time
			if is_instance_valid(route.day.glen) and route.day.glen.contains(feet):
				var safe: Vector3 = route.day.glen.safe_point(feet)
				place["feet"] = coords(feet if path.grounded and usable(feet,safe) else safe)
	if place.part=="departed":
		place["pitch"]=s.trail.kickabout.page(s.trail.ball_motion)
	return place

## A moved cottage may have the same floor height as the old lawn.
## Apply horizontal exclusions before the newly mounted walls reach physics.
static func usable(feet: Vector3, safe: Vector3) -> bool:
	return absf(feet.y-safe.y)<=.28 and Vector2(feet.x-safe.x,feet.z-safe.z).length()<=.094

static func valid(place: Dictionary) -> bool:
	if not vec(place.get("feet"),3) or not vec(place.get("look"),2,100.) or not number(place.get("face"),-32,32):
		return false
	for name in ["time","playtime","wait"]:
		if not number(place.get(name),0,1.e9):
			return false
	if not number(place.get("tugs"),0,3) or int(place.tugs)!=place.tugs or not place.get("called") is bool \
			or not place.get("crossed") is bool or not photo_pose(place.get("pose")):
		return false
	if not place.get("progress") is String or not FORM._whole(place.get("morning")) \
			or not number(place.get("seams"),0,2) or not place.get("gear") is Dictionary:
		return false
	var part: Variant = place.get("part")
	if part != "hollow" and place.progress!="":
		return false
	if place.has("pitch") and (part!="departed" or not KICKS.valid(place.pitch)):
		return false
	match part:
		"ride","arrival","wait","bank":
			return true
		"photo","departure","dash","meeting":
			return vec(place.get("start"),3)
		"small":
			return FORM._whole(place.get("map"))
		"inside","box","lunch","home_complete","porch","departed":
			var stages := {"inside":["home","bedroom"],"box":["home"],"lunch":["bedroom"],
				"home_complete":["quiet","ready"],"porch":["porch"],"departed":["park"]}
			return HOME.valid(place.gear) and place.gear.photo_pose == place.pose \
					and place.gear.checkpoint in stages[part]
		"hollow":
			return _visit_ok(place)
	return false

static func _visit_ok(place: Dictionary) -> bool:
	if place.get("scene") not in ["tending","offer","take","placing","return","decline","route"] \
			or not number(place.get("since"),0,1.e9) or not place.get("took") is bool \
			or not vec(place.get("cursor"),2,1.0) or not FORM._whole(place.get("count")) \
			or not place.get("beads") is Array or place.beads.is_empty() or place.beads.size()>24:
		return false
	if place.beads.size()>int(place.count)+2 or (place.count>0 and not place.took):
		return false
	for row in place.beads:
		if not vec(row,3) or not number(row[0],1.07,2.37) or not number(row[1],.21,.97) or not number(row[2],.025,.044):
			return false
	if place.has("pour"):
		var pour: Variant = place.pour
		if place.scene!="placing" or not place.took or not pour is Dictionary \
				or not number(pour.get("elapsed"),0.,WEB.REFILL) or not pour.get("back") is bool \
				or not pour.get("touched") is bool or not vec(pour.get("aim"),2,1.) \
				or pour.aim[0] < 0. or pour.aim[1] < 0. or pour.elapsed > place.since+.00001:
			return false
		if pour.touched and (place.count<1 or pour.elapsed<WEB.TOUCH-.00001):
			return false
		if not pour.touched and pour.elapsed>WEB.TOUCH+.00001:
			return false
	if place.has("hum"):
		var hum: Variant = place.hum
		if place.scene!="placing" or place.count<1 or not hum is Dictionary \
				or not number(hum.get("after"),0.,.481) or not hum.get("high") is bool:
			return false
	if place.scene!="route":
		return place.progress==""
	if place.get("route") not in ["map","trail","tree"] or not number(place.get("crossing"),0,3) \
			or place.crossing!=int(place.crossing):
		return false
	for flag in ["climb","balance","swing","vine","ground","waiting"]:
		if not place.get(flag) is bool: return false
	for key in ["council","day_part","return_part"]:
		if not place.get(key) is String or place[key].length()>32: return false
	for key in ["beat","day_at","at_return"]:
		if not number(place.get(key),0,1.e9): return false
	return place.progress=="" or (place.route=="tree" and (place.progress in FORM.STAGES or place.progress in ["morning","sleep_pending"]))

static func matches(place: Dictionary, record: Dictionary) -> bool:
	return not place.is_empty() and place.progress==record.get("stage","") and place.morning==record.get("wake_minute",0) \
		and place.seams==record.get("seams",0)

static func where(place: Dictionary) -> String:
	match place.get("part"):
		"ride": return "On the road"
		"arrival","wait","photo","departure","dash": return "The front garden"
		"inside","box","lunch","home_complete","porch": return "Our new house"
		"departed": return "The park"
		"bank","small": return "Under the clover"
		"meeting": return "A small clearing"
		"hollow":
			if place.get("scene")!="route" or place.get("route")=="map": return "Pip’s web"
			var p := point(place.feet)
			if p.x>=103.5: return "Rainwater Hollow"
			if p.x>=69.3: return "Clover Reach"
			if p.x>=56.3: return "Fern Bank"
			if p.x>=31.45: return "Bumblecup Glen"
			if p.x>23.7 and p.z< -39.: return "The guest room"
			if p.x>17.5: return "Sunrise Meadow"
			if p.x>4.8: return "Briar’s workshop"
			if p.z< -27.5: return "Tree of Life"
			return "The way to the Tree"
	return "Strawberry Hollow"
