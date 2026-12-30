extends RefCounted
## The calls share a breath. A distant cricket or a rustle can fill the
## silence later, but neither interrupts a phrase or a player's activity.
const WATCH := preload("res://features/hollow/immersion/watch.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const SIDE := Vector3(19.62,2.215,-28.13)
signal cue(kind: StringName, variant: int, point: Vector3, pitch: float, db: float)
# Set only while the synchronous cue signal is being delivered.
var _caller: VISITOR
var _rng := RandomNumberGenerator.new()
var _song_wait := 0.
var _answer := -1
var _brush_wait := 0.
var _insect_wait := 0.
var _flutter_wait := 0.
var _lead := 0
var _last := PackedInt32Array([-1,-1])
var _hush := true
var _nearby := false
var _hearing := 0.


func reset(day: int) -> void:
	_rng.seed = 5619 + 1327*day
	_answer = -1
	_song_wait = _rng.randf_range(2.1,4.1)
	_brush_wait = 4.5
	_insect_wait = 2.5
	_flutter_wait = 0.
	_lead = posmod(day+1,2)
	_last.fill(-1)
	_hush = true
	_nearby = false
	_hearing = 0.


func hold() -> void:
	_answer = -1
	_hearing = 0.
	_hush = true


func speaking_bird() -> VISITOR:
	return _caller


# Leave an imminent peck alone unless it would cover the reply.
func _reserve_answer(bird: VISITOR, wait: float) -> void:
	if bird._peck_wait <= wait + .05 and bird._peck_wait + .54 >= wait - .05:
		bird._peck_wait = maxf(bird._peck_wait, wait + .12)


func _phrase(bird: VISITOR, answer: bool) -> void:
	var voice := 1 if answer else 0
	var kind := &"answer" if answer else &"wren"
	var pitch := _rng.randf_range(.91,1.03) - .037*float(bird.index)
	var n := posmod(_last[voice]+1+_rng.randi_range(0,1),3)
	_last[voice] = n
	bird.sing(voice,n,pitch)
	_caller = bird
	cue.emit(kind,n,bird.seat+Vector3.UP*.88,pitch,-16.8 if answer else -17.7)
	_caller = null


func listening() -> bool:
	return not _hush and _hearing>.78 and _answer<0 and _song_wait>1.24 and _flutter_wait<=0.


func between_phrases(seconds: float) -> bool:
	return listening() and _song_wait > seconds + .48


# A short reply belongs to the normal voice and the same quiet periods.
# It takes the place of the next call if another one would come too soon.
func respond(bird: VISITOR) -> bool:
	if not _nearby or not between_phrases(.56) or not bird.can_sing():
		return false
	_phrase(bird,true)
	_song_wait = maxf(_song_wait,9.6)
	_brush_wait = maxf(_brush_wait,2.62)
	_insect_wait = maxf(_insect_wait,2.5)
	return true


func small(kind: StringName, take: int, point: Vector3, pitch: float) -> void:
	if not listening():
		return
	cue.emit(kind,take,point,pitch,-20.7 if kind==&"peep" else -25.6)
	_brush_wait = maxf(_brush_wait,2.28)
	_insect_wait = maxf(_insect_wait,2.15)


func detail(kind: StringName, point: Vector3) -> void:
	# Let a phrase finish, even if the leaf reaches the ground just now.
	if _hush or _hearing<.55 or _answer>=0 or _song_wait<1.5 or _flutter_wait>.13:
		return
	if _brush_wait>8.9:
		return
	cue.emit(kind,_rng.randi_range(0,1),point,_rng.randf_range(.93,1.055),-21.2)
	_brush_wait=_rng.randf_range(4.8,7.24)
	_insect_wait=maxf(2.05,_insect_wait)


func advance(dt:float, pair:Array[VISITOR], listener:Vector3, allowed:bool, hour:float, wind:float) -> void:
	if not allowed:
		hold()
		return
	if _hush:
		_hush = false
		_song_wait = maxf(1.88,_song_wait)
		_brush_wait = maxf(1.24,_brush_wait)
		_insect_wait = maxf(1.9,_insect_wait)
	var dist := listener.distance_to(SIDE)
	_hearing += dt
	_flutter_wait -= dt
	_brush_wait -= dt
	_insect_wait -= dt
	if dist < 6.21:
		_nearby = true
	elif dist > 8.42:
		_nearby = false
		_answer = -1
	for bird in pair:
		if bird.rustle and _hearing > .3 and _flutter_wait <= 0. and dist < 7.32:
			cue.emit(&"flutter", bird.index, bird.seat, _rng.randf_range(.84,1.0),-20.5)
			_flutter_wait = .78
			_brush_wait = maxf(_brush_wait,2.66)
			_answer = -1
			_song_wait = maxf(_song_wait,2.33)
	if _nearby:
		_song_wait -= dt
	if _song_wait <= 0. and _nearby:
		if _answer >= 0:
			var responder := pair[_answer]
			if responder.can_sing():
				_phrase(responder,true)
			elif responder.phase == VISITOR.Phase.REST and not responder.carry \
					and responder.age > .66 and responder.song_age > 1.6 and responder._peck_age <= .54:
				# A peck that slipped through gets at most its remaining tail.
				# Departure, quiet, or leaving range still cancels the answer.
				_song_wait = maxf(.02, .55 - responder._peck_age)
				responder._peck_wait = maxf(responder._peck_wait, _song_wait + .08)
				return
			_answer = -1
			_lead = 1-_lead
			_song_wait = _rng.randf_range(18.1,28.3)
		else:
			var which := _lead if pair[_lead].can_sing() else 1-_lead
			if pair[which].can_sing():
				_phrase(pair[which],false)
				if pair[1-which].can_sing():
					_answer = 1-which
					_song_wait = _rng.randf_range(1.36,2.22)
					_reserve_answer(pair[_answer], _song_wait)
				else:
					_song_wait = _rng.randf_range(19.2,31.6)
			else:
				_song_wait = 1.91
		_brush_wait = maxf(2.96,_brush_wait)
	if WATCH.insects(hour) and _insect_wait<=0. and _answer<0 and dist < 8.5:
		var off := Vector3(_rng.randf_range(-2.4,2.1),.15,_rng.randf_range(.0,.74))
		cue.emit(&"cricket",_rng.randi_range(0,1),SIDE+off,_rng.randf_range(.81,1.06),-25.2)
		_insect_wait = _rng.randf_range(6.5,14.6)
		_brush_wait = maxf(2.85,_brush_wait)
	if _brush_wait <= 0. and wind>.62 and _answer < 0 and dist < 7.75 and _song_wait>1.84:
		var off := Vector3(_rng.randf_range(-1.85,1.7),.34,.47)
		cue.emit(&"reed",_rng.randi_range(0,1),SIDE+off,_rng.randf_range(.87,1.02),-19.1)
		_brush_wait = _rng.randf_range(9.7,18.37)
		_insect_wait = maxf(2.96,_insect_wait)
