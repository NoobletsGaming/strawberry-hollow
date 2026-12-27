extends Control
## A folded slip over Pip's portrait. The ink below it always belongs
## to the current page. Unfolding or replaying the lesson has no game action.
const STUDY := preload("res://features/hollow/journal/bridge_study.gd")
const FONT := preload("res://ui/menu/berry_journal_font.tres")
const INK := Color("653830")
const BERRY := Color("863847")
const HONEY := Color("ffdf9c")
const PAPER := Color("ffebcd")
const WORDS := ["Briar’s footbridge", "One hazel bundle and two cords.",
	"Four panels. Tie both near pegs.", "Find hazel between nest and Tree."]
var ribbon := Button.new()
var paper := Panel.new()
var study := STUDY.new()
var words: Array[Label] = []
var paired := false


static func cloth(tint: Color, edge: Color, width: int, radius: int) -> StyleBoxFlat:
	var cloth := StyleBoxFlat.new()
	cloth.bg_color = tint
	cloth.border_color = edge
	cloth.set_border_width_all(width)
	cloth.set_corner_radius_all(radius)
	return cloth


func _init() -> void:
	name = "HazelLesson"
	mouse_filter = MOUSE_FILTER_IGNORE
	paper.name = "Plan"
	paper.mouse_filter = MOUSE_FILTER_IGNORE
	var sheet := cloth(PAPER,Color("b5754b"),3,13)
	sheet.shadow_size = 4
	sheet.shadow_color = Color("5e241955")
	paper.add_theme_stylebox_override("panel",sheet)
	add_child(paper)
	study.name = "FourPanels"
	study.accessibility_name = "Four hazel panels, going out from home. Tie both pegs on the bank closest to home. Look for cut hazel halfway between the moss nest and the Tree."
	paper.add_child(study)
	for i in WORDS.size():
		var label := Label.new()
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text = WORDS[i]
		label.add_theme_font_override("font",FONT)
		label.add_theme_color_override("font_color",BERRY if i in [0,3] else INK)
		paper.add_child(label)
		words.append(label)
	ribbon.name = "BriarsPlan"
	ribbon.toggle_mode = true
	ribbon.focus_mode = FOCUS_ALL
	ribbon.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	ribbon.add_theme_font_override("font",FONT)
	for key in ["normal","hover","pressed","hover_pressed"]:
		var tint := BERRY if key == "normal" else Color("a14846") if key == "hover" else Color("496246")
		ribbon.add_theme_stylebox_override(key,cloth(tint,INK,3,11))
		ribbon.add_theme_color_override("font_" + ("" if key == "normal" else key + "_") + "color",PAPER)
	var focus := cloth(Color.TRANSPARENT,HONEY,4,11)
	focus.draw_center = false
	ribbon.add_theme_stylebox_override("focus",focus)
	ribbon.add_theme_color_override("font_focus_color",PAPER)
	ribbon.draw.connect(_stitches)
	ribbon.toggled.connect(_turn)
	add_child(ribbon)
	resized.connect(_layout)
	visibility_changed.connect(_closed)
	_turn(false)


func _closed() -> void:
	if not is_visible_in_tree():
		ribbon.set_pressed_no_signal(false)
		_turn(false)


func _turn(open: bool) -> void:
	ribbon.text = "Fold plan" if open else "Briar’s plan"
	ribbon.accessibility_name = ribbon.text
	paper.visible = open
	if open:
		study.play()
	else:
		study.set_process(false)


func _stitches() -> void:
	for y: float in [8.0,ribbon.size.y-8.0]:
		ribbon.draw_dashed_line(Vector2(14,y),Vector2(ribbon.size.x-14,y),HONEY,1.8,6.5)
	if paired:
		return
	for x: float in [17.0,ribbon.size.x-17.0]:
		ribbon.draw_circle(Vector2(x,ribbon.size.y*0.5),3.6,HONEY,true,-1.0,true)


func _line(index: int, y: float, h: float, points: int) -> void:
	var label := words[index]
	var width := paper.size.x - 18.0
	while points > 13 and (FONT.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x > width or FONT.get_height(points) > h):
		points -= 1
	label.add_theme_font_size_override("font_size",points)
	label.position = Vector2(9,y)
	label.size = Vector2(width,h)


static func place_ribbon(tab: Button, small: bool, together: bool, second := false) -> void:
	if together:
		tab.add_theme_font_size_override("font_size",18 if small else 22)
		tab.position = Vector2(611 if second else 485,347) if small else Vector2(783 if second else 626,589)
		tab.size = Vector2(117,63) if small else Vector2(146,69)
	else:
		tab.add_theme_font_size_override("font_size",22 if small else 27)
		tab.position = Vector2(496,347) if small else Vector2(649,589)
		tab.size = Vector2(210,63) if small else Vector2(259,69)


func _layout() -> void:
	var small := size.x < 1000.0
	place_ribbon(ribbon,small,paired)
	paper.position = Vector2(490,62) if small else Vector2(648,157)
	paper.size = Vector2(354,225) if small else Vector2(446,318)
	if small:
		_line(0,3,29,22)
		_line(1,32,24,18)
		study.position = Vector2(10,57)
		study.size = Vector2(334,112)
		_line(2,170,24,18)
		_line(3,194,24,17)
	else:
		_line(0,9,41,31)
		_line(1,50,34,24)
		study.position = Vector2(10,84)
		study.size = Vector2(426,154)
		_line(2,240,34,24)
		_line(3,274,34,23)
