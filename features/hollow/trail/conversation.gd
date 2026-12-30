extends CanvasLayer
## A short exchange that belongs to this walk. The scene supplies its own
## timing, speaker and tone. No timers run while the player reads the book.
const TYPE := preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("fff5d9")
var _paper: Control
var _speaker := ""
var _words := ""
var _life := 0.0
var _length := 0.0
var _top := false
var reaction := &"warm"
var _box := StyleBoxFlat.new()
var _bounds := Rect2()
var _available := Rect2()

func _ready() -> void:
	layer = 42
	_paper = Control.new()
	_paper.name = "InTheirOwnWords"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_paper)
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper.draw.connect(_paint)
	_paper.resized.connect(_paper.queue_redraw)
	_box.set_corner_radius_all(22)
	_box.bg_color = Color("291d2adf")
	_box.border_color = Color("f4cda18f")
	_box.set_border_width_all(1)
	_box.shadow_size = 4
	_box.shadow_color = Color(0.05,0.04,0.03,0.24)
	hide()

func say(who: String, words: String, seconds: float, top := false, tone := &"warm") -> void:
	reaction = tone
	_speaker = who
	_words = words
	_life = seconds
	_length = seconds
	_top = top
	_paper.accessibility_name = who + ". " + words
	var owner_story := get_parent()
	if who == "Chibi" and owner_story and is_instance_valid(owner_story.meeting._face):
		var cues := []
		var syllables := "aeiouy"
		var shapes := ["AA","EE","EE","OO","OO","EE"]
		for i in words.length():
			var index := syllables.find(words[i].to_lower())
			if index >= 0:
				var at := 0.13 + maxf(0.3, seconds - 0.60) * i / maxf(1.0,words.length())
				if cues.is_empty() or at > cues.back().time + 0.10:
					cues.append({"time":at, "viseme":shapes[index], "duration":0.13, "weight":0.53})
		owner_story.meeting._face.play_visemes(cues)
	_paper.queue_redraw()
	show()

func speech(speaker: String) -> float:
	if _speaker != speaker or not visible:
		return 0.0
	var t := _length - _life
	return smoothstep(0.09,0.23,t)*smoothstep(0.42,0.67,_life)*(0.28+0.17*sin(t*21)+0.12*sin(t*31))

func hush() -> void:
	_life = 0.0
	hide()

func advance(dt: float, suspended := false) -> void:
	visible = _life > 0.0 and not suspended
	if not visible:
		return
	if _top:
		var space := _room()
		if space != _available:
			_available = space
			_paper.queue_redraw()
	_life = maxf(0.0,_life-dt)
	var alpha := smoothstep(0.0,0.21,_length-_life) * smoothstep(0.0,0.28,_life)
	_paper.modulate.a = alpha
	_paper.position.y = (1.0-alpha)*4.0
	visible = _life > 0.0

# The travel conversation is spoken while both Chibi and the compass
# are moving. Reserve the top strip and fit around an open thought card.
func _room() -> Rect2:
	var size := _paper.size
	var rect := Rect2(12.,32.,maxf(1.,size.x-24.),size.y)
	var story := get_parent()
	if not is_instance_valid(story) or not is_instance_valid(story.opening):
		return rect
	var guide = story.opening.get("compass")
	if not is_instance_valid(guide) or not guide.visible:
		return rect
	if guide.compass.visible:
		rect.position.y = maxf(rect.position.y,guide.compass.get_rect().end.y+5.)
	var header: Rect2 = guide.ribbon._head_rect
	rect.position.y = maxf(rect.position.y,header.end.y+7.)
	if guide.ribbon.is_expanded() and header.end.x < size.x-340.:
		rect.position.x = header.end.x+10.
		rect.size.x = size.x-rect.position.x-12.
	return rect

func _paint() -> void:
	var size := _paper.size
	var speaker_size := 20
	var letters := 25
	var lip := TYPE.get_string_size(_speaker, HORIZONTAL_ALIGNMENT_LEFT,-1,speaker_size).x
	var width := TYPE.get_string_size(_words, HORIZONTAL_ALIGNMENT_LEFT,-1,letters).x
	var space := _room() if _top else Rect2(12.,size.y-113.,size.x-24.,56.)
	var max_width := minf(size.x*.87,space.size.x)
	if width + lip + 94 > max_width:
		letters = maxi(16,floori(float(letters)*(max_width-lip-94)/width))
		width = TYPE.get_string_size(_words,HORIZONTAL_ALIGNMENT_LEFT,-1,letters).x
	var tint := Color("ffcf7e") if _speaker == "Pip" else Color("ffb5b7")
	var whole := minf(space.size.x,lip + width + 92.0)
	var centre := Vector2(space.get_center().x,space.position.y+28.)
	var rect := Rect2(centre-Vector2(whole*0.5,28), Vector2(whole,56))
	_bounds = rect
	_paper.draw_style_box(_box,rect)
	var x := rect.position.x+25
	_paper.draw_string(TYPE,Vector2(x,centre.y+7),_speaker,HORIZONTAL_ALIGNMENT_LEFT,-1,speaker_size,tint)
	x += lip+17
	_paper.draw_circle(Vector2(x,centre.y),2.6,tint)
	_paper.draw_string(TYPE,Vector2(x+17,centre.y+letters*0.33),_words,
			HORIZONTAL_ALIGNMENT_LEFT,whole-lip-70,letters,INK)
