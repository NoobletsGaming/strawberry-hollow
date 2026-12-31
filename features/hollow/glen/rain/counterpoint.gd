extends RefCounted
## The same frog and three places, with one extra choice when there's a
## phrase to hear. Only the active game owns these references and beats.
const SONG := preload("res://features/hollow/glen/rain/song.gd")
const DROPS := preload("res://features/hollow/glen/rain/drops.gd")
const LOCATIONS := ["By the root","In the middle","By the beach"]
const HEAR := 3
const STILL := -1
const REST := .32

var yard: Node3D
var skip: Node3D
var sound: DROPS
var turns := ""
var reply := ""
var old := ""
var later := false
var listening := false
var cursor := 1
var beat := 0
var note := STILL
var sung := false
var rest := .0
var _day := -1
var _revision := 0
var _missed_focus := false
var _line := ""
var _heard := ""
var _touch_at := STILL
var _swell := -1.0
var _from := Vector3.ZERO

## A wet flower and the pool are mutually exclusive uses of the same
## two droplet voices. Borrowing them never starts another frog scene.
func instrument(host: Node3D) -> DROPS:
	if not is_instance_valid(sound):
		sound = DROPS.new()
		host.add_child(sound)
		sound.setup(host.glen.sound)
		sound.withdrawn.connect(_interrupted)
	return sound

func begin(host: Node3D) -> void:
	yard = host
	_swell = -1.0
	skip = host.skipper
	var d: Dictionary = host.glen.record.state
	instrument(host)
	_missed_focus = false
	_day = int(d.minute/SONG.H.DAY)
	_revision = SONG.revision(d)
	old = SONG.previous(d)
	later = SONG.earlier(d)
	turns = ""
	reply = ""
	_line = ""
	_heard = ""
	listening = false
	cursor = HEAR if later else skip.choice()
	skip.invite(cursor==HEAR)
	beat = 0
	rest = .0
	note = STILL
	_touch_at = STILL

func _interrupted() -> void:
	if is_instance_valid(yard):
		_missed_focus = true

func finish() -> void:
	if is_instance_valid(yard) and _swell>=.0:
		yard.rill.ripple(0,_from,-1.0)
	_swell = -1.0
	if is_instance_valid(sound):
		sound.stop()
	yard = null
	skip = null
	turns = ""
	reply = ""
	old = ""
	_touch_at = STILL
	note = STILL
	listening = false

func _same(d: Dictionary) -> bool:
	return not _missed_focus and yard.glen.record.owns() and int(d.minute/SONG.H.DAY)==_day \
		and not yard.glen.day.away and d.rain.cast<0 and d.rain.bank[0]>=0 \
		and _revision==SONG.revision(d) and not yard.play.failed and not yard.play.done

func quiet() -> bool:
	return is_instance_valid(skip) and not listening and note==STILL and skip.quiet()

func _phrase() -> String:
	return turns if turns.length()==3 else old

func count() -> int:
	return 3 if _phrase().is_empty() else 4

func _select(place: int) -> void:
	cursor = place
	skip.invite(cursor==HEAR)
	if cursor!=HEAR and skip.choice()!=cursor:
		skip.choose(1 if posmod(cursor-skip.choice(),3)==1 else -1)

## The bank camera looks along the pool. Its leftmost mark is the
## beach, then the middle, then the root. The saved low-to-high
## pitches retain their physical site IDs in either direction.
static func across(index: int) -> int:
	return HEAR if index==HEAR else 2-index

func choose(dir: int) -> void:
	if dir!=0 and quiet():
		_select(across(posmod(across(cursor)+signi(dir),count())))

## Tap a mark directly, or choose a location using the ordinary swipe,
## tabs, keys or controller. A stray press in open water is harmless.
func _nearest(point: Vector2) -> int:
	var view := yard.get_viewport()
	var lens := view.get_camera_3d()
	if lens==null:
		return STILL
	var hit := STILL
	var radius := clampf(view.get_visible_rect().size.y*.096,36.,65.)
	for i in 3:
		var spot := yard.to_global(skip.spot(i))
		if lens.is_position_behind(spot):
			continue
		var gap := point.distance_to(lens.unproject_position(spot))
		if gap<=radius:
			hit = i
			radius = gap
	return hit

func pick_down(point: Vector2) -> void:
	_touch_at = _nearest(point) if quiet() and yard.play.cooldown<=.0 else STILL

func pick_up(point: Vector2) -> void:
	var at := _touch_at
	_touch_at = STILL
	if at>=0 and quiet() and at==_nearest(point):
		_select(at)
		yard.play.press()

func press() -> void:
	if not quiet():
		return
	if not _same(yard.glen.record.state):
		yard.play.done = true
		return
	if cursor==HEAR:
		reply = _phrase()
		if not SONG.melody(reply):
			return
		listening = true
		beat = 0
		rest = .51
		_heard = ""
		_line = "You remember!" if later and turns.length()<3 else "Your turn."
	else:
		_dip(cursor,false)
	yard.play.cooldown = .24

func _dip(index: int,answer: bool) -> void:
	_select(index)
	if not skip.tap(answer):
		yard.play.done = true
		return
	note = index
	sung = false
	if not answer:
		_fall(false)
		_line = ""

func _fall(answer: bool) -> void:
	# Refraction, bright edge and sound begin at one point on the actual
	# pool. Ground shadows and the moving landing share this water shader.
	_from = skip.spot(note)
	_swell = .0
	yard.rill.ripple(0,_from,_swell)
	sound.strike(note,_from,answer)

func _settled() -> void:
	if listening:
		skip.invite(true)
		_heard += str(note)
		beat += 1
		rest = REST if beat<3 else .46
	else:
		turns = (turns+str(note)).right(3)
		if turns.length()==3:
			_select(HEAR)
			_line = "That was a tune. Can you play it back?"
		elif turns.length()==2:
			_line = "One more, little frog?"
		else:
			_line = "Two little eyes, listening."
	note = STILL

func _arrived(d: Dictionary) -> void:
	# The three actual landings, including a stationary bob, must be
	# complete. Replaying a tune never spends or writes anything.
	if _heard!=reply or not _same(d):
		yard.play.done = true
		return
	if reply!=old:
		# A new verse starts a distinct contact. Revision also rejects a
		# duplicate if an input was already dispatched on this frame.
		var p: RefCounted = yard.play
		p.saved = false
		if not p.save(SONG.ACTION,0,[_revision,_day,reply]):
			return
		_revision += 1
		old = reply
	_line = "You kept our song." if later and turns.length()<3 else "We made a little song."
	turns = ""
	reply = ""
	listening = false
	later = false
	_select(HEAR)

func advance(delta: float,d: Dictionary) -> Dictionary:
	if not _same(d):
		if not yard.play.failed:
			yard.play.done = true
		return skip.camera()
	if _swell>=.0:
		_swell += delta
		if _swell>1.45:
			_swell = -1.0
		yard.rill.ripple(0,_from,_swell)
	if listening and note==STILL:
		rest = maxf(0.,rest-delta)
		if rest<=0.0:
			if beat==3:
				_arrived(d)
			else:
				_dip(reply.unicode_at(beat)-48,true)
	if note==STILL:
		skip.advance(delta)
	else:
		# A slow frame may not skip the answering splash, rush two notes
		# together or mark a response heard while still in the air.
		var step := delta
		if listening and not sung:
			step = minf(delta,maxf(.0,skip.until_splash()))
		skip.advance(step)
		if listening and not sung and skip.until_splash()<=.00001:
			sung = true
			_fall(true)
		if skip.quiet():
			_settled()
	return skip.camera()

func words(delta: float,lens: Camera3D) -> Dictionary:
	var p: RefCounted = yard.play
	if not quiet():
		p.tabs.close()
		yard.glen.pen.sites.clear()
		yard.glen.pen.queue_redraw()
		return {"label":"","text":_line if listening else skip.reaction()}
	if cursor==HEAR:
		yard.glen.pen.sites.clear()
		yard.glen.pen.queue_redraw()
		var each := "Play it back" if turns.length()==3 else "Our song"
		p.tabs.update_slip(each,cursor,4,Color("dbb467"),yard.glen.card._mode,p.cycle)
		var words_here := _line
		if later and turns.is_empty():
			words_here = "Did you wait here to sing it to me?"
		return {"label":"Listen together","text":words_here}
	p.tabs.update_slip(LOCATIONS[cursor],across(cursor),count(),Color("71b6af"),yard.glen.card._mode,p.cycle)
	p.pointer(delta,lens,skip.mark())
	return {"label":"Make a ripple","text":_line if _line!="" else skip.reaction()}
