extends Node3D
## A small spring, a familiar pair of hands, a well-used path back to
## the clearing. The clock and care service own every change of hands.
const COMPANY := preload("res://features/hollow/rounds/neighbours.gd")
const OFFER := preload("res://features/hollow/rounds/gift.gd")
const SILK := preload("res://features/hollow/rounds/live_silk.gd")
const LEAVES := preload("res://features/hollow/moss/choices.gd")
const DROP := preload("res://assets/audio/grove/SFX_Grove_DewTok.wav")
const BASIN := Vector3(26.31,2.20,-35.1)
const WEB := preload("res://features/hollow/silk/lace.gd").STOP

var neighbours: COMPANY
var service
var active := false
var armed := false
var watching := false
var verb := &""
var _day: Node
var _route: Node
var _opening: Node
var _garden: Node
var _gift: OFFER
var _choices: LEAVES
const VISITS := preload("res://features/hollow/neighbours/visits.gd")
const WITNESS := preload("res://features/hollow/journal/gift_witness.gd")
var _witness: WITNESS
var _shown_post := {}
var visits := VISITS.new()
const LETTER_PAPER := preload("res://features/hollow/neighbours/letter.gd")
var paper: LETTER_PAPER
var _spot := &""
var _spring := false
var _silk: SILK
var _view := 0.0
var _from: Transform3D
var _target: Transform3D
var _near := 0.03
var _fov := 43.0
var _body_hidden := false
var _prior := Transform3D.IDENTITY
var _still := Transform3D.IDENTITY
var _facing := Transform3D.IDENTITY
var _voice: AudioStreamPlayer3D
var _then := {}
var _pouring := false

func setup(day: Node, restored := false) -> bool:
	_day = day
	_route = day.route
	_garden = day.garden
	_opening = _route.opening
	service = _opening.rounds
	if service == null or not service.begin(_garden.sim, _opening.trip):
		return false
	_then = service.state()
	if _then.is_empty():
		return false
	neighbours = COMPANY.new()
	neighbours.name = "WaterCarriers"
	add_child(neighbours)
	neighbours.setup(_route,restored)
	_silk = SILK.new()
	_silk.setup(_route.silk, _then)
	neighbours.serve_uv = _silk.next_mark()
	_gift = OFFER.new()
	_gift.name = "AnExtraPairOfHands"
	add_child(_gift)
	_gift.setup(_route)
	_water_player()
	_choices = LEAVES.new()
	_choices.name = "AtTheSpring"
	add_child(_choices)
	_choices.setup(_opening,_route.story._mode)
	_choices.chose.connect(_answer)
	neighbours.advance(0.0,_then)
	_pouring = neighbours.pouring
	visits.setup(self,_garden)
	paper = LETTER_PAPER.new()
	paper.name = "MorningPost"
	add_child(paper)
	visits.advance(0.0,service.post())
	return true

func _water_player() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = &"SFX"
	_voice.stream = DROP
	_voice.max_distance = 6.0
	_voice.unit_size = 1.8
	_voice.volume_db = -11.7
	add_child(_voice)

func _bead(at: Vector3, pitch: float) -> void:
	if _route.traversal.local_feet.distance_to(at) > 5.9:
		return
	_voice.position = at
	_voice.pitch_scale = pitch
	_voice.play()

func _observe(delta: float, state: Dictionary) -> void:
	var feet: Vector3 = _route.traversal.local_feet
	var close := feet.distance_to(WEB) < 6.6
	var continuous: bool = state.now >= _then.now and state.now - _then.now < 2.0
	if active:
		if state.phase == "gift":
			_gift.act(delta,state.progress)
		else:
			_gift.finish()
			active = false
	_silk.update(delta,state,close and continuous)
	# Hold the spout on its last target for the beat of departure.
	if state.phase != "return":
		neighbours.serve_uv = _silk.next_mark()
	neighbours.advance(delta,state,active and _gift.active)
	if continuous:
		if state.sips > _then.sips and close:
			_bead(WEB,0.83 + 0.019 * (state.sips % 4))
		if neighbours.pouring and not _pouring:
			_bead(neighbours.pour_to,1.12 if neighbours.sharing else 0.96)
		if state.pours > _then.pours and state.last_kind == "flower" and state.last_actor != "chibi":
			if _garden.flowers.has(state.last_site):
				_garden.flowers[state.last_site].watered()
	_pouring = neighbours.pouring
	_then = state

func _clear() -> void:
	verb = &""
	armed = false
	_choices.clear()

func _place() -> StringName:
	if _day.maker and _day.maker.active:
		return &""
	if _garden.tending and _garden.tending.phase != &"":
		return &""
	if _day.beat != &"morning" or _day.reply.visible or not _route.traversal.grounded \
			or (_garden._action == &"tend" and _garden.choices.visible) \
			or _garden.hands.active or _garden.site >= 0 or _garden.watching or _garden.armed:
		return &""
	var feet: Vector3 = _route.traversal.local_feet
	if feet.distance_to(BASIN) <= 1.15:
		return &"spring"
	if feet.distance_to(WEB) <= 2.10:
		return &"web"
	return visits.spot(feet)

func advance(delta: float) -> void:
	if delta <= 0.0 or _opening._is_paused():
		return
	var state: Dictionary = service.state()
	if state.is_empty() or _day.beat != &"morning":
		visits.advance(0.0,{})
		if active:
			_gift.finish()
			active = false
		_release()
		_clear()
		return
	_observe(delta,state)
	_shown_post = service.post()
	visits.advance(delta,_shown_post)
	var spot := _place()
	if active or spot == &"" or (watching and spot != _spot):
		_release()
		_clear()
		return
	if _garden.choices.visible:
		_garden.choices.clear()
	_spot = spot
	_spring = spot == &"spring"
	if watching:
		_inspect(delta)
	var can := _spring and bool(service.can_help(&"spring"))
	verb = &"spring" if can else &""
	var next := "Step back" if watching else "Look closer"
	# Keep the doorstep clear, even while the letter is still falling.
	var by_door := spot == VISITS.TEA or spot == VISITS.LETTER
	if by_door and not watching:
		next = "See the cups" if spot == VISITS.TEA else "See the note"
	var action := "Offer a refill" if can else ""
	var reading := watching and spot == VISITS.LETTER and visits.delivered
	if reading:
		paper.advance(delta,visits.walk.letter,_opening.sequence_camera,int(_day._clock.day))
		if _view >= 0.55:
			action = "Fold" if paper.opened else "Unfold"
			if paper.turn > 0.0 and paper.turn < 1.0:
				action = "Reverse fold"
			verb = &"letter"
	_choices.ask(delta,spot,action,next,"",by_door and action.is_empty())
	armed = _choices.armed

func _answer(first: bool) -> void:
	if not armed or active or _day.away or _opening._is_paused() or _place() != _spot:
		return
	_clear()
	if not first:
		if watching:
			_release()
		else:
			_peek()
	elif watching and _spot == VISITS.LETTER and visits.delivered and _view >= 0.55:
		paper.toggle()
	elif _spring and service.help(&"spring"):
		_release()
		active = true
		_gift.begin(float(service.state().progress))

func _peek() -> void:
	var eye: Camera3D = _opening.gameplay_camera
	var lens: Camera3D = _opening.sequence_camera
	_from = eye.global_transform
	_near = lens.near
	_fov = lens.fov
	_view = 0.0
	if _spring:
		var mid := BASIN + Vector3(0,0.65,0.30)
		var offset: Vector3 = _route.traversal.local_feet - mid
		var pivot: Node3D = _garden.hands._pivot
		_prior = pivot.transform
		_still = global_transform.affine_inverse() * pivot.global_transform
		var look := _still.origin - BASIN
		look.y = 0.0
		if look.length_squared() < 0.0001:
			look = Vector3.RIGHT
		var at := BASIN + look.normalized() * maxf(0.97,look.length())
		at.y = _still.origin.y
		_facing = Transform3D(Basis.looking_at(look.normalized(),Vector3.UP),at)
		var side := -1.0 if offset.x > 0.0 else 1.0
		var position_in_scene := mid + Vector3(0.63*side,0.48,2.35)
		_target = Transform3D(Basis.looking_at(mid-position_in_scene,Vector3.UP),to_global(position_in_scene))
	elif _spot in [VISITS.TEA,VISITS.LETTER]:
		var current := get_viewport().get_camera_3d()
		if current:
			_from = current.global_transform
		_target = visits.focus(_spot)
	else:
		_target = _route.silk.camera_pose()
	watching = true
	_route.moss._lock(true)
	if _spot == VISITS.TEA and DisplayServer.get_name() != "headless" and not _opening.trip.read().has("witnessed_gift"):
		_witness = WITNESS.new()
		RenderingServer.frame_post_draw.connect(_tea_draw)


func _stop_looking() -> void:
	if RenderingServer.frame_post_draw.is_connected(_tea_draw):
		RenderingServer.frame_post_draw.disconnect(_tea_draw)
	_witness = null


func _at_table() -> bool:
	if _witness == null or not watching or _spot != VISITS.TEA or _view < 0.55 \
			or not is_inside_tree() or _day.away or _day.beat != &"morning" or _opening._is_paused():
		return false
	var post := visits.post
	var eye: Camera3D = _opening.sequence_camera
	if not is_instance_valid(post) or not is_instance_valid(post.snail) or not is_instance_valid(post.pouch) \
			or not eye.current or not post.snail.is_visible_in_tree() or not post.pouch.is_visible_in_tree():
		return false
	var bee: Node3D = _garden.guest.guest
	if not is_instance_valid(bee) or not bee.is_visible_in_tree() or _garden.guest.mode != &"visit":
		return false
	if post._worn == 1.0:
		var breast := bee.get("_breast") as Node3D
		if not breast or breast.to_local(post.pouch.global_position).distance_to(Vector3(0.078,-0.011,-0.027)) > 0.005:
			return false
	return eye.is_position_in_frustum(post.snail.global_position + Vector3.UP*0.20) \
		and eye.is_position_in_frustum(bee.global_position) and eye.is_position_in_frustum(post.pouch.global_position)


func _tea_draw() -> void:
	if _witness == null:
		return
	if not _at_table():
		_witness.clear()
		return
	# Use the state that posed this frame, even at a tick boundary.
	var state := _shown_post
	if state.get("phase") != "gift" or not state.meeting or _garden.sim._world == null:
		_witness.clear()
		return
	var world: SimWorld = _garden.sim._world
	var settled: Variant = world.get_field(state.resident_id,WITNESS.POST.GARDEN.BEE,&"settled")
	if not WITNESS.POST._whole(settled):
		_witness.clear()
		return
	_witness.sample(state,int(settled),visits.post._worn,world.tick)

func _inspect(delta: float) -> void:
	_view += delta
	var t := smoothstep(0.0,0.46,_view)
	var lens: Camera3D = _opening.sequence_camera
	if _spring:
		_garden.hands._pivot.global_transform = global_transform * _still.interpolate_with(_facing,t)
	lens.global_transform = _from.interpolate_with(_target,t)
	lens.near = 0.031
	lens.fov = lerpf(_opening.gameplay_camera.fov,43.0 if _spring else 38.0,t)
	if not lens.current:
		lens.make_current()
	# Chibi can stand between the lens and a small discovery. Once
	# the shoulder leaves the frame, let the view become her own.
	if not _spring and not _body_hidden and t > 0.42 and _opening.runner.visible:
		_opening.runner.hide()
		_body_hidden = true
	# Commit on the next normal update, never inside the renderer. Wait for a
	# bound physics tick, but do not retry a refused save on every draw.
	if _witness != null and not _witness.memory.is_empty() and _opening.trip._gift_bound(self,_witness.memory):
		_opening.trip.remember_gift(self)
		_stop_looking()

func _notification(event: int) -> void:
	if not watching:
		return
	if event in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		_return_to_walk()
	elif event == NOTIFICATION_WM_GO_BACK_REQUEST:
		_return_to_walk.call_deferred()


func _return_to_walk() -> void:
	if watching:
		_release()
		_clear()


func _release() -> void:
	if not watching:
		return
	_stop_looking()
	watching = false
	if _spot == VISITS.LETTER and paper:
		paper.reset()
		if not visits.delivered and is_instance_valid(visits.walk.letter):
			visits.walk.letter.hide()
	if _spring:
		_garden.hands._pivot.transform = _prior
	if _body_hidden:
		_opening.runner.show()
		_body_hidden = false
	_opening.sequence_camera.near = _near
	_opening.sequence_camera.fov = _fov
	_route.moss._lock(false)

func reset() -> void:
	_release()
	if paper:
		paper.reset()
		paper.free()
		paper = null
	visits.reset()
	if _choices:
		_clear()
	if _gift:
		_gift.reset()
	if neighbours:
		neighbours.reset()
	active = false
