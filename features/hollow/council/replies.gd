extends "res://features/hollow/dew_choices.gd"
## The words are translations of the little voices. Names match the colour
## each listener wears. There is no reward or obligation attached to the web.

const HUES := {"Pip": Color("ffe18e"), "Briar": Color("ffc6a5"), "Sorrel": Color("e6ceff"),
	"Elder": Color("bfe8c6"), "Nell": Color("a9e0e0")}
const LINES := {
	&"measure": ["Sorrel", "Oh! She’s hardly any taller than me."],
	&"loss": ["Briar", "The city road took our last hazel.\nThe nests went with it."],
	&"rule": ["Elder", "Pip. You know we’re supposed to\nstay away from humans."],
	&"know": ["Pip", "I know."],
	&"ask": ["Elder", "Then why did you bring her here?"],
	&"stand": ["Pip", "She was lost and crying.\nI couldn’t just leave her there."],
	&"appeal": ["Pip", "She made room for me.\nWe can make room for her."],
	&"wish": ["Pip", "Could we help her grow big again?"],
	&"try": ["Elder", "Briar, take her with you.\nPip, stay here a moment."],
	&"errand": ["Briar", "A dormouse needs a roof by dusk.\nCan you hold this end?"],
	&"farewell": ["Briar", "You did good today."],
	&"verdict": ["Elder", "We can’t promise we’ll find a way home.\nBut we can promise we’ll try."],
	&"host": ["Elder", "Nell has a room ready for you.\nStay with us while we look."],
}
var _council: Node
var _speaker := ""
var _line := ""
var _age := 0.0
var _fresh := false
var _vicinity := false

func setup(stage: Node) -> void:
	_council = stage
	layer = 37
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(false)
	_take.accessibility_name = "Go with Briar"
	_back.accessibility_name = "Stay a moment"
	_sound.hide()

func set_line(beat: StringName, water: int) -> void:
	var words: Array = LINES.get(beat, ["", ""])
	_speaker = words[0]
	_line = words[1]
	# Pip's defence is the same whether Chibi helped with the web or watched.
	if beat == &"huddle" and _council.route.story._saved_cc:
		_line = "Whispers, and the creak of a twig."
	_phase = beat
	_paper.accessibility_name = (_speaker + ". " if not _speaker.is_empty() else "") + _line
	_age = 0.0
	_over = &""
	_layout()
	_paper.queue_redraw()

func _layout() -> void:
	if not is_instance_valid(_sound):
		return
	super._layout()
	_sound.hide()
	_take.accessibility_name = "Go with Briar"
	_back.accessibility_name = "Stay a moment"
	if _phase == &"wait":
		_take.visible = _vicinity
		_take.position = Vector2((_paper.size.x - _take.size.x) * 0.5, _paper.size.y - 119.0)

func update_reply(beat: StringName, t: float, mode: StringName, ready_to_act: bool, near: bool) -> void:
	_phase = beat
	_age = t
	_mode = mode
	_fresh = ready_to_act
	if _vicinity != near:
		_vicinity = near
		_layout()
	if _council.opening._is_paused():
		hide()
		return
	visible = not _line.is_empty() or beat == &"offer" or (beat == &"wait" and near)
	_shown = smoothstep(0.0, 0.22, t)
	if visible:
		if mode == &"mouse":
			hover(_paper.get_local_mouse_position())
		_paper.queue_redraw()

func _process(_delta: float) -> void:
	if visible and is_instance_valid(_council) and _council.opening._is_paused():
		hide()

func hit(point: Vector2) -> StringName:
	match target_at(point):
		&"take": return &"join"
		&"back": return &"later"
	return &""

func _paint() -> void:
	if not is_instance_valid(_paper) or not visible:
		return
	if _phase in [&"offer", &"wait"]:
		_leaf(_take.get_global_rect(), "Go with Briar", "E", "A" if _phase == &"offer" else "X", true, _fresh and _over == &"take")
		if _phase == &"offer":
			_leaf(_back.get_global_rect(), "Stay a moment", "Q", "B", false, _fresh and _over == &"back")
		return
	if _line.is_empty() or not is_instance_valid(_council):
		return
	var delay := 0.74 if _phase == &"stand" else 0.14 if _phase == &"know" else 0.28
	var duration: float = _council.RETURN_LENGTH.get(_phase, 0.0)
	if duration <= 0.0:
		duration = _council.DURATIONS[_council._index]
	var alpha := smoothstep(delay, delay + 0.19, _age) * (1.0 - smoothstep(duration - 0.28, duration - 0.03, _age))
	if alpha < 0.01:
		return
	var rows := _line.split("\n")
	var pixels := clampi(roundi(_paper.size.y / 25.0), 23, 32)
	var width := 0.0
	for row in rows:
		width = maxf(width, TYPE.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)
	var limit := _paper.size.x * 0.88
	if width > limit:
		pixels = floori(pixels * limit / width)
		width = limit
	var step := pixels + 7.0
	var name_height := 0 if _speaker.is_empty() else 26
	var centre := _paper.size.x * 0.5
	var bottom := _paper.size.y - 28.0 + (1.0 - alpha) * 5.0
	var top := bottom - rows.size() * step - name_height - 16.0
	var rect := Rect2(centre - width * 0.5 - 31.0, top, width + 62.0, bottom - top)
	_wash.bg_color = Color(Color("281d2c"), 0.77 * alpha)
	_paper.draw_style_box(_wash, rect)
	if name_height > 0:
		var tint: Color = HUES[_speaker]
		var s := TYPE.get_string_size(_speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x * 0.5
		_paper.draw_string(TYPE, Vector2(centre - s, top + 26), _speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(tint, alpha))
		for side: float in [-1.0, 1.0]:
			var pt := Vector2(centre + side * (s + 14), top + 19)
			_paper.draw_circle(pt, 2.4, Color(tint, alpha * 0.9), true, -1, true)
			_paper.draw_line(pt + Vector2(6.0 * side, 0), pt + Vector2(18.0 * side, 0), Color(tint, 0.5 * alpha), 1.3)
	for i in rows.size():
		var length := TYPE.get_string_size(rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		var at := Vector2(centre - length * 0.5, top + name_height + 7 + pixels + step * i)
		_paper.draw_string_outline(TYPE, at, rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, 4, Color(SHADOW, alpha))
		_paper.draw_string(TYPE, at, rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(INK, alpha))
