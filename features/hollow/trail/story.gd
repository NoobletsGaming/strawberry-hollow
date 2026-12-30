extends Node3D
## Both replies leave the same path open. Keep the same actors, map and web
## in the clearing so that turning round leaves the choices visible.

const TRAVERSAL := preload("res://features/hollow/trail/traversal.gd")
const GARDEN := preload("res://features/hollow/trail/garden.gd")
const GUIDE := preload("res://features/hollow/trail/guide.gd")
const MAP := preload("res://features/hollow/trail/home_on_paper.gd")
const FIELD := preload("res://features/hollow/trail/listening.gd")
const PROMPTS := preload("res://features/hollow/trail/footnotes.gd")
const DAY := preload("res://features/hollow/morning/day.gd")
const MOSS := preload("res://features/hollow/moss/errand.gd")
const COUNCIL := preload("res://features/hollow/council/gathering.gd")

var phase: StringName = &"map"
var since := 0.0
var story: Node
var opening: Node
var meeting: Node
var traversal
var garden
var guide
var paper
var silk
var sun
var voice
var sounds
var hints
var council
var moss
var day
var chat := preload("res://features/hollow/trail/two_friends.gd").new()
var _tool_pose: Transform3D

func setup(adventure: Node, web: Node3D, light: Node3D, song: Node,
		prepared: GARDEN = null, workshop: COUNCIL.CAST = null) -> void:
	story = adventure
	opening = story.opening
	meeting = story.meeting
	global_position = meeting._seat
	silk = web
	sun = light
	# A pale page reflects the key light straight into the close lens.
	for node in sun.get_children():
		if node is OmniLight3D:
			node.light_energy *= 0.55
	voice = song
	silk.reparent(self)
	sun.reparent(self)
	voice.reparent(self)
	silk.show_cursor(Vector2.ZERO, false)
	# Leave the emptied tool by the foot of the web.
	_tool_pose = meeting._dipper.transform
	meeting._dipper.position = meeting._web_frame.position + Vector3(1.65, 0.042, -0.16)
	meeting._dipper.rotation = Vector3(0.10, 0.38, -0.05)
	if is_instance_valid(prepared):
		garden = prepared
		garden.reparent(self)
	else:
		garden = GARDEN.new()
		garden.name = "AlongTheWater"
		add_child(garden)
	garden.setup(opening)
	traversal = TRAVERSAL.new()
	traversal.name = "SteppingStones"
	add_child(traversal)
	traversal.setup(opening)
	sounds = FIELD.new()
	add_child(sounds)
	hints = PROMPTS.new()
	add_child(hints)
	hints.setup(story)
	guide = GUIDE.new()
	add_child(guide)
	guide.setup(self)
	council = COUNCIL.new()
	council.name = "UnderTheOak"
	add_child(council)
	council.setup(self, workshop)
	moss = MOSS.new()
	moss.name = "HazelTurn"
	add_child(moss)
	moss.setup(self)
	council.accepted.connect(moss.begin)
	day = DAY.new()
	day.name = "TillMorning"
	add_child(day)
	day.setup(self)
	paper = MAP.new()
	paper.setup(self)
	traversal.arrived.connect(_arrive)
	traversal.crossed.connect(_crossed)
	traversal.missed.connect(_missed)
	traversal.vine_ready.connect(_vine_ready)
	traversal.vine_reached.connect(guide.tangle)

func advance(delta: float) -> void:
	since += delta
	if phase == &"map" or traversal.distance_along < 10.0:
		silk.advance(delta)
		sun.advance(delta, 0.0)
	garden.advance(delta)
	match phase:
		&"map":
			paper.advance(delta, since)
			if since >= MAP.DURATION - 0.00001:
				_walk()
		&"trail", &"tree":
			traversal.advance(delta)
			if phase == &"trail":
				chat.speak(self, delta)
				guide.advance(delta)
			council.advance(delta)
			moss.advance(delta)
			day.advance(delta)
			traversal.listening_at_nest = day.briar_nest != null and day.briar_nest.busy()
			sounds.advance(delta, traversal.distance_along, traversal.local_feet.x)
			_clear_walking_hud()
	hints.advance(delta, self)

func pose_chibi(rig: Skeleton3D) -> void:
	if phase == &"map" and paper != null:
		paper.pose_chibi(rig, since)

func _walk() -> void:
	meeting.lift_clover(1.0)
	paper.close()
	paper = null
	phase = &"trail"
	since = 0.0
	meeting.phase = &"idle"
	meeting._overlay.hide()
	meeting._face.clear_expression_override()
	meeting._expression = ""
	sun.set_closeup(false, false)
	traversal.enable()
	_clear_walking_hud()
	guide.lead()

func _clear_walking_hud() -> void:
	var interface: Node = opening.adaptive_actor.hud.get_node_or_null("HUDRoot")
	if interface == null:
		return
	# Keep the existing movement, pause and Grip controls. Chibi has no
	# satchel yet. Returning from a pause can reconstruct the hotbar.
	for widget in ["InventoryHotbarHUD", "Expressions"]:
		var item := interface.get_node_or_null(NodePath(widget)) as CanvasItem
		if item != null:
			item.hide()
			item.modulate.a = 0.0
			if item is Control:
				item.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _arrive() -> void:
	if phase != &"trail":
		return
	story.talk.hush()
	phase = &"tree"
	since = 0.0
	sounds.cue(&"leaf", 0.83)
	guide.welcome()
	council.begin()

func _crossed(kind: StringName) -> void:
	guide.cheer(kind)
	if kind == &"swing":
		hints.caption("Pip sings back from the other bank.")
		sounds.cue(&"wing", 1.18)
		voice.play(&"answer", 1.15, -17.0)
	elif kind == &"balance":
		sounds.cue(&"leaf", 1.1)

func _missed(kind: StringName) -> void:
	guide.return_to_friend()
	if kind == &"swing":
		sounds.cue(&"drop", 0.79)
	hints.retry(kind)

func _vine_ready() -> void:
	sounds.cue(&"leaf", 0.93)
	voice.play(&"answer", 1.04, -20.0)
	hints.caption("A leaf shakes loose. Pip calls.")

func reset() -> void:
	day.reset()
	meeting._dipper.transform = _tool_pose
	moss.reset()
	council.reset()
	if paper != null:
		paper.close()
		paper = null
	guide.reset()
	traversal.reset()
	garden.reset()
	silk.reset()
	sun.reset()
	sounds.stop()
	hints.hide()
	phase = &"idle"
