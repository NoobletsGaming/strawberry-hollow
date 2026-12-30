extends "res://tests/test_glen_rain_margin.gd"
## The frog remembers only a completed, deliberate answer. Test the ledger
## through the same garden and save validation as the rest of Rainwater.
const SONG := preload("res://features/hollow/glen/rain/song.gd")
const JOURNEY := preload("res://features/hollow/morning/checkpoint.gd")


## Reach the first possible valid invitation by playing the actual watercourse.
func _first_bank() -> Dictionary:
	var d := _east()
	var arg := [0,G.day(d),"012"]
	_check(_reject(d,SONG.ACTION,0,arg), "No song before finding the water")
	if not _check_step(d,"rain_find",0) or not _check_step(d,"rain_turn",-2) \
			or not _check_step(d,"rain_tip",-2):
		return {}
	_check(d.rain.lift[0]>=0 and d.rain.bank[0]<0 and _reject(d,SONG.ACTION,0,arg),
		"Floating the raft does not unlock a song")
	var cast: int = d.minute
	if not _check_step(d,"rain_launch",0,[0,"0000",0,""]):
		return {}
	_check(_reject(d,SONG.ACTION,0,arg), "No answer during the first crossing")
	if not G.advance(d,cast+W.TOW) or not _check_step(d,"rain_greet",0,cast):
		return {}
	_check(_reject(d,SONG.ACTION,0,arg), "The frog must have a shaped bank")
	if not _check_step(d,"rain_bank",0):
		return {}
	return d


func _run() -> void:
	var legacy := _east()
	legacy.erase("rain")
	_check(_json(legacy) and not legacy.has(SONG.KEY) and SONG.valid(legacy) \
		and SONG.revision(legacy)==0 and SONG.previous(legacy)=="" and not SONG.earlier(legacy),
		"An old garden needs no song or Rainwater migration")
	_check(_reject(legacy,SONG.ACTION,0,[0,G.day(legacy),"000"]), "No answer without the watercourse")
	var fresh := G.new_garden(0)
	_check(_reject(fresh,SONG.ACTION,0,[0,0,"000"]), "An unvisited garden cannot write a song")
	var d := _first_bank()
	if d.is_empty():
		quit(1)
		return
	_check(d.rain.bank[1]<0 and _json(d) and not d.has(SONG.KEY),
		"The first bank alone is enough, with no automatic discovery")
	var today := G.day(d)
	for side: int in [-1,1,2]:
		_check(_reject(d,SONG.ACTION,side,[0,today,"012"]), "Only the still pool accepts a song")
	for bad: Variant in [null,false,0,"012",{},[],[0],[0,today],[0,today,"012",0], \
			[false,today,"012"],[0.0,today,"012"],[-1,today,"012"],[SONG.LIMIT,today,"012"], \
			[0,false,"012"],[0,float(today),"012"],[0,today-1,"012"],[0,today+1,"012"], \
			[0,today,null],[0,today,[]],[0,today,""],[0,today,"01"],[0,today,"0120"], \
			[0,today,"013"],[0,today,"0 2"],[0,today,"abc"]]:
		_check(_reject(d,SONG.ACTION,0,bad), "Malformed or stale request is inert: %s" % str(bad))

	# All 27 possible phrases, including three identical dips and repeats.
	# Each branch begins at the same real first-bank witness.
	for a in 3:
		for b in 3:
			for c in 3:
				var tune := "%d%d%d" % [a,b,c]
				var branch := d.duplicate(true)
				var request := [0,today,tune]
				var line := G.apply(branch,SONG.ACTION,0,request)
				request[2] = "222" if tune!="222" else "000"
				var mark := {"tune":tune,"at":d.minute}
				_check(line!="" and SONG.valid(branch) and _json(branch) and SONG.revision(branch)==1 \
					and SONG.previous(branch)==tune and not SONG.earlier(branch) \
					and branch[SONG.KEY].first==mark and branch[SONG.KEY].last==mark,
					"First complete answer %s has its own exact witness" % tune)
				var without := branch.duplicate(true)
				without.erase(SONG.KEY)
				_check(without==d and _reject(branch,SONG.ACTION,0,[0,today,tune]) \
					and _reject(branch,SONG.ACTION,0,[1,today,tune]),
					"One answer changes only the song and cannot be replayed as a write: %s" % tune)
				var loaded: Dictionary = R.normalize(JSON.parse_string(JSON.stringify(branch)))
				_check(loaded==branch and _reject(loaded,SONG.ACTION,0,[1,today,tune]),
					"An unchanged replay after a JSON load is silent to the ledger: %s" % tune)

	var song := d.duplicate(true)
	if not _check_step(song,SONG.ACTION,0,[0,today,"012"]):
		quit(1)
		return
	var first: Dictionary = song[SONG.KEY].first.duplicate(true)
	# A cancelled preview has no command. A save/reload at that boundary
	# preserves the first and last stamps exactly.
	var interrupted := song.duplicate(true)
	var preview := "221"
	_check(SONG.melody(preview) and interrupted==song and _json(interrupted),
		"An unfinished phrase has no ledger effect")
	interrupted = R.normalize(JSON.parse_string(JSON.stringify(interrupted)))
	_check(interrupted==song and _reject(interrupted,SONG.ACTION,0,[0,today,preview]),
		"Reload after interruption retains the current revision")
	_check(not G.advance(song,song.minute-1), "World time cannot move backwards")
	if not G.advance(song,song.minute+G.DAY):
		quit(1)
		return
	var tomorrow := G.day(song)
	_check(tomorrow==today+1 and SONG.earlier(song) and SONG.previous(song)=="012" \
		and song[SONG.KEY].first==first and _json(song), "A later day remembers the first tune")
	_check(_reject(song,SONG.ACTION,0,[1,today,"201"]) and _reject(song,SONG.ACTION,0,[0,tomorrow,"201"]),
		"A stale day or revision cannot replace the song")
	if not _check_step(song,SONG.ACTION,0,[1,tomorrow,"201"]):
		quit(1)
		return
	_check(song[SONG.KEY].first==first and song[SONG.KEY].last=={"tune":"201","at":song.minute} \
		and SONG.revision(song)==2 and not SONG.earlier(song), "A new reply leaves the first witness intact")
	_check(_reject(song,SONG.ACTION,0,[1,tomorrow,"222"]) \
		and _reject(song,SONG.ACTION,0,[2,tomorrow,"201"]), "Stale and identical replies do not advance")
	if not _check_step(song,SONG.ACTION,0,[2,tomorrow,"012"]):
		quit(1)
		return
	_check(SONG.revision(song)==3 and song[SONG.KEY].first==first and song[SONG.KEY].last.tune=="012",
		"A third reply may return to the first tune")

	# Holding a cutting, board or bundle vetoes the ordinary garden command.
	var cut := song.duplicate(true)
	if not _check_step(cut,"find_cups") or not _check_step(cut,"pinch_shoot",0,"0000") \
			or not _check_step(cut,"lift_shoot",0):
		quit(1)
		return
	_check(_reject(cut,SONG.ACTION,0,[3,tomorrow,"222"]), "A carried cutting blocks the answer")
	var board := song.duplicate(true)
	if not _check_step(board,"lift_board"):
		quit(1)
		return
	_check(_reject(board,SONG.ACTION,0,[3,tomorrow,"222"]), "A carried board blocks the answer")
	var bundle := song.duplicate(true)
	if not _check_step(bundle,"gather_patch",2):
		quit(1)
		return
	_check(_reject(bundle,SONG.ACTION,0,[3,tomorrow,"222"]), "A bundle blocks the answer")
	var voyage := song.duplicate(true)
	var cast: int = voyage.minute
	if not _check_step(voyage,"rain_launch",0,[0,"0000",0,""]):
		quit(1)
		return
	_check(_reject(voyage,SONG.ACTION,0,[3,tomorrow,"222"]) and _json(voyage),
		"A new boat in flight preserves the old song but prevents a reply")
	if not G.advance(voyage,cast+W.TOW):
		quit(1)
		return
	_check(_reject(voyage,SONG.ACTION,0,[3,tomorrow,"222"]), "A waiting boat must be greeted first")
	if not _check_step(voyage,"rain_greet",0,cast):
		quit(1)
		return
	_check(_check_step(voyage,SONG.ACTION,0,[3,tomorrow,"222"]) \
		and voyage[SONG.KEY].first==first and SONG.revision(voyage)==4,
		"After the greeting the same bank can accept a new reply")

	# A saved optional object must be rejected before normalizing or indexing
	# its contents. Exercise each nested field as well as cross-field dates.
	var bad_values: Array = [null,false,0,1.5,"",[],{}, {"revision":1}, \
		{"first":{},"last":{},"revision":1,"owner":"other"}]
	for bad: Variant in bad_values:
		var broken := song.duplicate(true)
		broken[SONG.KEY] = bad
		_check(not SONG.valid(broken) and not R.valid(broken) \
			and _reject(broken,SONG.ACTION,0,[3,tomorrow,"222"]), "Reject malformed song: %s" % str(bad))
	for patch: Dictionary in [{"revision":0},{"revision":-1},{"revision":1.5},{"revision":true}, \
			{"revision":"3"},{"revision":SONG.LIMIT+1},{"first":null},{"first":[]}, \
			{"first":{"tune":"012"}},{"first":{"tune":"012","at":d.rain.bank[0]-1}}, \
			{"first":{"tune":"222","at":song.minute+1}}, \
			{"last":{"tune":"012","at":first.at-1}}, \
			{"last":{"tune":"012","at":song.minute+1}}, \
			{"last":{"tune":"012","at":0.5}}, \
			{"last":{"tune":"012","at":false}}, \
			{"last":{"tune":"012","at":first.at,"extra":0}}, \
			{"last":{"tune":"0x2","at":first.at}},{"extra":true}]:
		var broken := song.duplicate(true)
		broken[SONG.KEY].merge(patch,true)
		_check(not SONG.valid(broken) and not R.valid(broken) \
			and _reject(broken,SONG.ACTION,0,[3,tomorrow,"222"]), "Reject corrupt song fields: %s" % str(patch))
	for number: float in [NAN,INF,-INF]:
		var broken := song.duplicate(true)
		broken[SONG.KEY].last.at = number
		_check(not SONG.valid(broken) and not R.valid(broken), "Non-finite timestamps are rejected")
	var wrong_first := song.duplicate(true)
	wrong_first[SONG.KEY].revision = 1
	wrong_first[SONG.KEY].last.tune = "222"
	_check(not R.valid(wrong_first), "Revision one must match its first witness")
	wrong_first[SONG.KEY].last.tune = first.tune
	wrong_first[SONG.KEY].last.at = first.at+1
	_check(not R.valid(wrong_first), "Revision one must also retain the first timestamp")
	var wrong_second := song.duplicate(true)
	wrong_second[SONG.KEY].revision = 2
	wrong_second[SONG.KEY].last.tune = first.tune
	_check(not R.valid(wrong_second), "Revision two cannot repeat the first tune")
	for patch: Dictionary in [{"bank":null},{"bank":[]},{"bank":[-1,-1]},{"bank":[song.minute+1,-1]}, \
			{"bank":[0,-1]},{"visits":null},{"visits":[]},{"visits":[-1,-1]}, \
			{"visits":[song.minute+1,-1]}]:
		var broken := song.duplicate(true)
		broken.rain.merge(patch,true)
		_check(not SONG.valid(broken) and not R.valid(broken), "A song requires its actual first bank: %s" % str(patch))
	var no_rain := song.duplicate(true)
	no_rain.erase("rain")
	_check(not R.valid(no_rain), "A song cannot exist without Rainwater")
	var cap := song.duplicate(true)
	cap[SONG.KEY].revision = SONG.LIMIT-1
	_check(R.valid(cap) and _check_step(cap,SONG.ACTION,0,[SONG.LIMIT-1,tomorrow,"222"]) \
		and SONG.revision(cap)==SONG.LIMIT and _reject(cap,SONG.ACTION,0,[SONG.LIMIT,tomorrow,"111"]),
		"The revision ceiling never wraps or replaces the last tune")

	# The record, not a note field, binds the song to its home and Chibi.
	var record := R.new()
	var journey := JOURNEY.new()
	journey._chibi = "chibi-a"
	journey._home = "home-a"
	record.trip = journey
	var envelope := {"chibi_id":"chibi-a","home_adventure_id":"home-a","garden":song}
	_check(record._check(envelope)=="", "The current owner can validate the song")
	for patch: Dictionary in [{"chibi_id":"chibi-b"},{"home_adventure_id":"home-b"}]:
		var other := envelope.duplicate(true)
		other.merge(patch,true)
		_check(record._check(other)!="", "Another adventure cannot claim the song")
	print("GLEN RAIN SONG ", "PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
