extends Node3D
## One living cutaway on the old side of the water. The flower and its
## visitor go about their day even when Chibi is back at the door.
const BANK := preload("res://features/hollow/creek/bank.gd")
const PATCH := preload("res://features/hollow/creek/patch.gd")
const GUEST := preload("res://features/hollow/creek/visitor.gd")
const ARM := preload("res://features/hollow/creek/quiet_hand.gd")
const FLOWER := preload("res://features/hollow/flowers/flower_view.gd")
const FLIT := preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav")
const DIRT := 0.043

var visitor: GUEST
var flower: FLOWER
var hand: ARM
var state := {}
var inviting := false
var perch := Vector3.INF
var kindness := 0.0
var _garden: Node
var _bed: PATCH
var _listen := 0.0
var _smile := 0.0
var _arm := 0.0
var _pose := false
var _sound: AudioStreamPlayer3D
var _sound_hold := 0.0
var _was_here := false
var _familiar := false
var _ease := 0.0


func setup(garden: Node) -> void:
	_garden = garden
	_bed = PATCH.new()
	_bed.name = "BetweenTwoPebbles"
	_bed.position = BANK.BED
	add_child(_bed)
	_bed.setup()
	visitor = GUEST.new()
	visitor.name = "UnderTheHoneysuckle"
	add_child(visitor)
	hand = ARM.new()
	if DisplayServer.get_name()!="headless":
		_sound = AudioStreamPlayer3D.new()
		_sound.stream = FLIT
		_sound.bus = &"Foley"
		_sound.max_distance = 4.5
		_sound.unit_size = 0.72
		_sound.volume_db = -15.5
		_sound.pitch_scale = 1.47
		add_child(_sound)


func refresh() -> void:
	if _garden.sim._dirty:
		return
	state = BANK.read(_garden.sim)
	if state.get("id",0)<1:
		return
	if not flower:
		flower = FLOWER.new()
		flower.name = "Watermark"
		flower.position = BANK.BED+Vector3.UP*DIRT
		add_child(flower)
		flower.setup(state.id,FLOWER.MEADOW,state.petal)
	flower.sync(state.stage,state.progress,state.moisture)
	if state.present and not _was_here:
		visitor.setup(_garden.route.opening)
		_was_here = true
	if not state.present:
		inviting = false


func can_stand(feet: Vector3) -> bool:
	var trip = _garden.route.traversal
	return not state.is_empty() and not _garden.sim.nursery.active() and not _garden.sim.making.carrying() \
		and trip.grounded and absf(feet.y-BANK.BED.y)<0.085 and feet.distance_to(BANK.BED)<1.14 \
		and not trip.stations.has_active_station()


func has_seed() -> bool:
	return state.get("id",-1)==0 and _garden._condition.seeds>0 and not _garden.sim.pending


func plant(petal: int) -> bool:
	if not has_seed() or not BANK.plant(_garden.sim,petal):
		return false
	refresh()
	return true


func invite() -> void:
	if not state.get("present",false):
		return
	if not _garden.watching:
		_garden._examine()
	inviting = not inviting
	if inviting:
		# Keep the greeting that belonged to this approach even after
		# the first held moment has been written to the world.
		_familiar = state.get("held",false)
	_garden.choices.clear()


func offer(dt: float) -> void:
	var watching: bool = _garden.watching
	var first := ""
	var second := "Step back" if watching else "Look closer"
	var action := &""
	var line := ""
	if not flower:
		if has_seed():
			if watching:
				first = "Next seed"
				second = "Keep this one"
				action = &"choose"
				line = _garden.SAMPLES[_garden._selected]
			else:
				first = "Plant %s" % _garden.SEEDS[_garden._selected]
				second = "Choose seed"
				action = &"plant"
				line = "The creek keeps this spot damp."
		else:
			line = "A seed from home would like it here."
	elif state.present:
		first = "Lower hand" if inviting else "Offer a hand"
		action = &"creek"
		if watching and visitor.landed_on_hand and _listen>0.45 and _listen<3.35:
			if state.held and _smile>0.95:
				line = "Chibi   ·   Hello again." if _familiar else "Chibi   ·   You found me."
	elif state.visited:
		if watching:
			line = "A little gold on the leaf."
	elif state.stage==2:
		line = "A soft dusting of pollen." if watching else ""
	elif watching:
		line = "The water’s found the roots."
	if _garden._until>0.0:
		line = _garden._after
	_garden._offer(dt,&"creek_bank",action,first,second,line)


func _crown() -> Vector3:
	return to_local(flower.crown_global()) if flower else BANK.BED+Vector3.UP*DIRT


func frame(delta: float, feet: Vector3) -> void:
	_bed.act(delta,state.get("visited",false))
	if not flower:
		return
	flower.advance(delta,to_global(feet))
	if not _was_here:
		return
	if _garden.watching and _garden.site==_garden.CREEK and _garden._wake.beat==&"morning":
		# After the visual pose has been composed. Do not advance twice.
		return
	visitor.frame(delta,_crown(),feet,Vector3.INF,0.0,1.0 if state.get("present",false) else 0.0)


## Return true when composing our own close frame in place of the
## single-stem macro. Leave the seed wallet to the ordinary camera.
func watch(delta: float) -> bool:
	if not flower:
		return false
	var g = _garden
	var opening = g.route.opening
	var crown := _crown()
	var angle: float = smoothstep(0.0,0.58,float(g._view))
	var root: Vector3 = g._from.origin
	var gap := root-BANK.BED
	gap.y = 0
	if gap.length_squared()<0.004:
		gap = Vector3.LEFT
	var behind := gap.normalized()
	var facing := Basis.looking_at(behind,Vector3.UP)
	var shoulder := BANK.BED+behind*0.608
	shoulder.y = root.y
	# Keep her boots and both knees on the narrow strip, including a
	# player approaching from the log rather than the deck.
	shoulder.z = clampf(shoulder.z,-16.82,-15.77)
	var mark := Transform3D(facing,shoulder)
	var pose: Transform3D = g._from.interpolate_with(mark,angle)
	g.hands._pivot.global_transform = global_transform*pose
	opening.adaptive_actor.stage_walk(0.0,delta)
	if not _pose:
		_pose = true
		hand.setup(g.route)
	var present: bool = state.get("present",false)
	var arm_wanted := inviting and present and angle>0.83
	_arm = move_toward(_arm,1.0 if arm_wanted else 0.0,delta/(0.77 if arm_wanted else 0.86))
	kindness = smoothstep(0.0,1.0,_arm)
	_smile = move_toward(_smile,1.0 if visitor.landed_on_hand else 0.0,delta*1.65)
	perch = hand.frame(pose.origin,crown,kindness,_smile,delta)
	if _was_here:
		visitor.frame(delta,crown,pose.origin,perch,kindness,1.0 if present else 0.0)
	_sound_hold = maxf(0.0,_sound_hold-delta)
	if visitor.landed_on_hand and arm_wanted and hand.ready and not g._wake.away:
		if _listen==0 and _sound and _sound_hold==0:
			_sound.position = perch
			_sound.play()
			_sound_hold = 8.0
		_listen += minf(delta,0.125)
		if _listen>=0.71 and not state.held and not g.sim._dirty:
			BANK.befriended(g.sim,state.id)
	else:
		_listen = 0.0
	# Her face and the flower share the frame. Settle just enough to
	# show the weight of the legs on an open palm without losing either.
	var side := Vector3.UP.cross(behind)
	if side.z<0.0:
		side *= -1.0
	# Move toward her fingertips *as* the hand comes up. Keep the
	# wings against the water instead of the fringe on the approach.
	var look := (side + (0.34-0.43*kindness)*(-behind)).normalized()
	_ease = move_toward(_ease,1.0 if visitor.landed_on_hand else 0.0,delta*1.25)
	var height := 0.47+0.097*smoothstep(0.0,4.5,flower.maturity)
	var target := BANK.BED.lerp(shoulder,0.43)+Vector3.UP*height
	if perch.is_finite():
		target = target.lerp(perch+Vector3.UP*0.073,_ease*0.27)
	# Close to the soil the same two-shot hides the first leaves
	# behind the line of text. Start on the shoot beside her shoes,
	# then ease out with the growing stem and make room for the bud.
	var sprout := 1.0 - smoothstep(0.18,3.0,flower.maturity)
	var at_soil := BANK.BED.lerp(shoulder,0.16) + Vector3.UP*(DIRT+0.093)
	target = target.lerp(at_soil,sprout)
	var distance := lerpf(1.866-0.235*_ease,1.064,sprout)
	var rise := lerpf(0.37-0.25*kindness,0.755,sprout)
	var eye := target+look*distance+Vector3.UP*rise
	var frame_goal := Transform3D(Basis.looking_at(target-eye,Vector3.UP),to_global(eye))
	var lens: Camera3D = opening.sequence_camera
	lens.near = 0.034
	lens.global_transform = g._frame.interpolate_with(frame_goal,angle)
	lens.fov = lerpf(opening.gameplay_camera.fov,43.0,angle)
	if not lens.current:
		lens.make_current()
	return true


func leave() -> void:
	if _pose:
		hand.reset()
	_pose = false
	inviting = false
	perch = Vector3.INF
	_arm = 0.0
	kindness = 0.0
	_smile = 0.0
	_listen = 0.0
	_ease = 0.0


func reset() -> void:
	leave()
	if _was_here:
		visitor.reset()
	if flower:
		flower.reset()
	_garden = null
	queue_free()
