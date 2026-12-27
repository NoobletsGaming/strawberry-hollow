extends RefCounted
## Rounds owns the camera and buttons. These neighbours have their own
## route even while Chibi is on the other side of the stream.
const POST := preload("res://features/hollow/neighbours/post.gd")
const ROUTE := preload("res://features/hollow/neighbours/post_route.gd")
const LETTER := &"doorstep"
const TEA := &"tea"
const EAVES := preload("res://features/hollow/neighbours/eaves.gd")
const PLOT := preload("res://features/hollow/meadow/sites.gd")
var eaves: EAVES
var _garden: Node
var post: POST
var walk := ROUTE.new()
var _bee: Node3D
var _invited := false
var _route: Node
var _touch: AudioStreamPlayer3D
var _then := -1.0
var _poured := false
var _pocketed := false
var _chime_rest := 0.6
const SLIDE := preload("res://assets/audio/grove/SFX_Grove_CupSlide.wav")
const DROP := preload("res://assets/audio/grove/SFX_Grove_DewTok.wav")
const FOLD := preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav")
var delivered := false


func setup(rounds: Node3D, garden: Node) -> void:
	_garden = garden
	# Visits and sounds can run without scenery. In a mounted meadow
	# the cups ride the very same nursery lift as the roof, even when hidden.
	var plot := garden.get("terrain") as PLOT
	if is_instance_valid(plot) and is_instance_valid(plot.reed_bank):
		eaves = EAVES.new()
		eaves.name = "UnderTheEave"
		eaves.hide()
		plot.reed_bank.add_child(eaves)
		eaves.setup()
	_bee = garden.guest
	post = POST.new()
	post.name = "ByThePost"
	rounds.add_child(post)
	post.setup(garden)
	if DisplayServer.get_name() != "headless":
		_attach_listener(garden)


func _attach_listener(garden: Node) -> void:
	_route = garden.route
	_touch = AudioStreamPlayer3D.new()
	_touch.bus = &"Foley"
	_touch.max_distance = 6.0
	_touch.unit_size = 2.0
	post.add_child(_touch)


func _near(clip: AudioStream, at: Vector3, pitch: float, level: float) -> void:
	# Physical range follows Chibi. The listening camera only places the sound.
	if _touch.playing or _route.traversal.local_feet.distance_to(at) > 3.15:
		return
	_touch.position = at
	_touch.stream = clip
	_touch.pitch_scale = pitch
	_touch.volume_db = level
	_touch.max_db = level
	_play_contact()


func _play_contact() -> void:
	_touch.play()


func _cups(delta: float, state: Dictionary) -> void:
	if not is_instance_valid(eaves):
		return
	# service.post() validates the slot, bee, settlement and friendship row.
	# The second receipt lands before the guests say goodbye. On later mornings
	# keep the cups even while the third invitation is still in progress.
	var earned: bool = is_instance_valid(_garden) and is_instance_valid(_bee) \
		and state.get("visits",0) >= 2 and state.resident_id > 0 \
		and _garden._condition.get("resident",false) \
		and state.resident_id == _garden._condition.get("resident_id",0)
	if earned and state.visits == 2 and state.meeting \
			and fposmod(float(state.now),POST.PLAN.DAY) >= POST.PLAN.HANDOVER:
		earned = false
	eaves.visible = earned
	if delta <= 0.0 or not eaves.is_visible_in_tree():
		return
	var guest: Node3D = _bee.guest
	var near_door: bool = _bee.mode == &"fly" and is_instance_valid(guest) and guest.is_visible_in_tree() \
		and guest.global_position.distance_to(eaves.to_global(Vector3(0,0.52,0.36))) < 0.42
	eaves.advance(delta,near_door)


func advance(delta: float, state: Dictionary) -> void:
	var together := not state.is_empty() and bool(state.meeting)
	if together != _invited:
		_invited = together
		if together:
			_bee.visit(post.perch)
		else:
			_bee.end_visit()
	_cups(delta,state)
	post.visible = not state.is_empty()
	if state.is_empty():
		if _touch:
			_touch.stop()
		_then = -1.0
		delivered = false
		return
	var paper := delivered
	var tea := post._together
	var shoulder := post._worn
	var place := walk.pose(state)
	var shared: bool = together and state.phase != "invite"
	post.advance(delta,place.origin,place.basis.get_euler().y,shared,state.pouch,state.familiar,
			fposmod(float(state.now),1440.0))
	delivered = walk.present(post,state)
	if not _touch:
		return
	var now := float(state.now)
	var live := delta > 0.0 and delta <= 0.25 and _then >= 0.0 and now >= _then and now - _then < 2.0
	_then = now
	if not live:
		_chime_rest = 0.6
		_touch.stop()
		_poured = shared
		_pocketed = state.pouch
		return
	if not together:
		_poured = false
	if not paper and delivered and state.phase == "delivery":
		_near(SLIDE,ROUTE.LETTER,1.24,-10.0)
	if not _poured and tea < 1.47 and post._together >= 1.47:
		_poured = true
		_near(DROP,POST.TEA+POST.LIPS[1],1.18,-18.5)
	if not _pocketed and post._present and shoulder > 0.0 and shoulder < 0.83 and post._worn >= 0.83:
		_pocketed = true
		_near(FOLD,post.pouch.position,1.31,-15.0)
	# On a live visible frame only a fresh wing stroke sets _flutter to
	# exactly zero. Let the post take priority and never queue a missed tap.
	if not is_instance_valid(eaves) or not eaves.is_visible_in_tree():
		_chime_rest = 0.6
		return
	_chime_rest = maxf(0.0,_chime_rest-delta)
	if _chime_rest == 0.0 and eaves._flutter == 0.0:
		_chime_rest = 4.5
		var rim := post.to_local(eaves.to_global(Vector3(-0.36,0.44,0.45)))
		if _route.traversal.local_feet.distance_to(rim) <= 2.1:
			_near(DROP,rim,1.50,-27.5)


# The tray is close to the reeds. Keep the nearer interaction, so looking
# in the reed door or carrying on with a plant never requires a detour.
func spot(feet: Vector3, nearer := INF) -> StringName:
	if not post or not post.visible or absf(feet.y - POST.TEA.y) > 0.17:
		return &""
	var tray := feet.distance_to(POST.TEA)
	var paper := feet.distance_to(ROUTE.LETTER)
	if delivered and feet.z >= -39.91 and feet.x >= 27.24 \
			and paper < minf(1.07,nearer) and paper <= tray:
		return LETTER
	if tray < minf(1.17,nearer):
		return TEA
	return &""


func focus(spot_name: StringName) -> Transform3D:
	var aim := POST.TEA + Vector3(-0.04,0.28,0.05)
	var offset := Vector3(-0.10,0.36,1.27)
	if spot_name == LETTER:
		aim = ROUTE.LETTER + Vector3.UP*0.014
		offset = Vector3(-0.11,0.61,0.28)
	return Transform3D(Basis.looking_at(-offset,Vector3.UP),post.to_global(aim + offset))


func reset() -> void:
	if is_instance_valid(eaves):
		eaves.free()
	eaves = null
	_garden = null
	if _invited and is_instance_valid(_bee):
		_bee.end_visit()
	_invited = false
	delivered = false
	if is_instance_valid(_touch):
		_touch.stop()
	_touch = null
	_route = null
	_then = -1.0
	_poured = false
	_pocketed = false
	_chime_rest = 0.6
	walk.reset()
	if is_instance_valid(post):
		post.reset()
		post.free()
	post = null
	_bee = null
