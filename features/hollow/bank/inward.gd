extends CanvasLayer
## A private thought, set apart from speech. The line has no speaker, voice
## cue or mouth shapes. The first tear belongs to the clearing.
const WORDS := "I want my mum."
const TYPE := preload("res://assets/fonts/lora/Lora.ttf")
var _paper: Control
var _face: Node
var _pose := ""

func bind(actor: Node) -> void:
	_face = actor.get_node_or_null("HeroFace")
	layer = 43
	_paper = Control.new()
	_paper.name = "SteadyingBreath"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.accessibility_name = WORDS
	add_child(_paper)
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper.draw.connect(_paint)
	_paper.resized.connect(_paper.queue_redraw)
	hide()

func clear() -> void:
	if _pose!="" and is_instance_valid(_face):
		_face.clear_expression_override()
	_pose = ""
	hide()

func advance(t: float) -> void:
	var mood := "surprised"
	if t<.18:mood="curious"
	elif t<1.42:mood="scared"
	elif t<2.26:mood="worried"
	elif t<3.19:mood="determined"
	elif t<4.03:mood="surprised"
	elif t<4.75:mood="scared"
	elif t<5.63:mood="blink"
	elif t<6.42:mood="sleepy"
	elif t<7.21:mood="worried"
	elif t<7.88:mood="surprised"
	elif t<8.61:mood="worried"
	elif t<10.46:mood="sad"
	elif t<10.71:mood="blink"
	else:mood="worried"
	if _pose != mood and is_instance_valid(_face):
		_face.set_expression(mood)
		_pose = mood
	var strength := smoothstep(9.50,9.99,t)*(1.-smoothstep(11.52,11.94,t))
	visible = strength>.001
	if visible:
		_paper.modulate.a = strength
		_paper.position.y = 5.0*(1.0-strength)

func _paint() -> void:
	var size := _paper.size
	var letters := clampi(roundi(.047*size.y),26,42)
	var bounds := TYPE.get_string_size(WORDS,HORIZONTAL_ALIGNMENT_LEFT,-1,letters)
	var origin := Vector2(roundf((size.x-bounds.x)*.5),roundf(size.y*.862))
	var p := origin+Vector2(bounds.x*.5,-.28*letters)
	# A soft pool of ink leaves the map edge free.
	_paper.draw_set_transform(p,0.,Vector2(1.,.235))
	for i in 28:
		var r := bounds.x*lerpf(.976,.491,i/27.)
		_paper.draw_circle(Vector2.ZERO,r,Color(.081,.038,.065,.057),true,-1.,true)
	_paper.draw_set_transform(Vector2.ZERO)
	for side: Vector2 in [Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
		_paper.draw_string(TYPE,origin+side*1.35,WORDS,HORIZONTAL_ALIGNMENT_LEFT,-1,letters,Color(.17,.065,.09,.78))
	_paper.draw_string(TYPE,origin,WORDS,HORIZONTAL_ALIGNMENT_LEFT,-1,letters,Color("fff1cb"))
