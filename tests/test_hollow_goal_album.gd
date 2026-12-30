extends "res://tests/test_hollow_album.gd"
## One adventure can keep both the unplayed pitch and a first goal.
const ARRIVAL := preload("res://features/act_opening/arrival_record.gd")

func _cycle()->bool:
	_open()
	s._on_ride_finished()
	if not check(ARRIVAL.restore(s,{"version":2,"checkpoint":"park","photo_pose":"smile",
			"map_taken":true,"invited":false,"trainers":true,"goggles":true,"scarf":true,"window_seen":true}),
			"Outside the cottage"):return false
	s.set_player_position(Vector3(63,.05,-17.))
	var pristine:Dictionary=PLACE.describe(s)
	if not check(PLACE.valid(JSON.parse_string(JSON.stringify(pristine))),"New park survives file encoding"):return false
	pristine.erase("pitch")
	if not check(PLACE.valid(pristine),"An older album can still be used"):return false
	if not _save(1,"My first look at the field"):return false
	var play=s.trail.kickabout
	play.spare.reset(Vector3(65,0,-17))
	play.spare.kick(Vector3.RIGHT,6.9)
	for i in 103:s.advance(1./60.)
	s.thoughts.refresh()
	if not check(play.goals==1 and "goal" in s.album.notes.memories,"A goal earns a page"):return false
	var at:Vector3=play.spare.position
	if not _save(2,"Into the net"):return false
	var bad:Dictionary=PLACE.describe(s)
	bad.pitch.field[1]=-101.
	if not check(not PLACE.valid(bad),"An escaped ball is rejected"):return false
	if not await _reopen(&"departed",1):return false
	if not check(s.trail.kickabout.goals==0 and "goal" not in s.album.notes.memories and
			s.trail.kickabout.spare.position==play.PRACTICE,"An earlier walk has no future kick"):return false
	if not await _reopen(&"departed",2):return false
	for i in 67:s.advance(1./60.)
	var restored=s.trail.kickabout
	return check(restored.goals==1 and restored.spare.velocity==Vector3.ZERO and
			restored.spare.position.distance_to(at)<.001 and s.album.notes.memories.count("goal")==1,
			"Both the ball and the memory stayed where Chibi left them")
