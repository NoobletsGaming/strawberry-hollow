extends Control
## A separate keepsake on the same page as the lesson. The picture and
## caption belong to this fold only. Pip's portrait remains underneath.
const BINDING := preload("res://features/hollow/journal/bridge_leaf.gd")
const STUDY := preload("res://features/hollow/journal/tea_study.gd")
const LINE := "Now their little bags match!"
const SAGE := Color("42634b")
const INK := Color("453629")
const THREAD := Color("ffeb9e")
var ribbon := Button.new()
var paper := Panel.new()
var study := STUDY.new()
var caption := Label.new()
var paired := false


func _init() -> void:
	name = "TeaForTwo"
	mouse_filter = MOUSE_FILTER_IGNORE
	paper.name = "Keepsake"
	paper.mouse_filter = MOUSE_FILTER_IGNORE
	var sheet := BINDING.cloth(BINDING.PAPER,Color("b5754b"),3,13)
	sheet.shadow_size = 4
	sheet.shadow_color = Color("5e241955")
	paper.add_theme_stylebox_override("panel",sheet)
	add_child(paper)
	study.name = "TwoStitches"
	study.accessibility_name = "A postman snail and a bee share two cups of tea. The twig is bare. Each green bag has a gold cross."
	paper.add_child(study)
	caption.name = "ChibiSays"
	caption.mouse_filter = MOUSE_FILTER_IGNORE
	caption.text = LINE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_override("font",BINDING.FONT)
	caption.add_theme_color_override("font_color",BINDING.BERRY)
	paper.add_child(caption)
	ribbon.name = "TeaBookmark"
	ribbon.toggle_mode = true
	ribbon.focus_mode = FOCUS_ALL
	ribbon.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	ribbon.add_theme_font_override("font",BINDING.FONT)
	for key in ["normal","hover","pressed","hover_pressed"]:
		var tint := SAGE if key == "normal" else Color("537858") if key == "hover" else Color("804358")
		ribbon.add_theme_stylebox_override(key,BINDING.cloth(tint,INK,3,11))
		ribbon.add_theme_color_override("font_" + ("" if key == "normal" else key + "_") + "color",BINDING.PAPER)
	var focus := BINDING.cloth(Color.TRANSPARENT,THREAD,4,11)
	focus.draw_center = false
	ribbon.add_theme_stylebox_override("focus",focus)
	ribbon.add_theme_color_override("font_focus_color",BINDING.PAPER)
	ribbon.draw.connect(_stitches)
	ribbon.toggled.connect(_turn)
	add_child(ribbon)
	resized.connect(_layout)
	visibility_changed.connect(_closed)
	_turn(false)


func _stitches() -> void:
	for y: float in [8.0,ribbon.size.y-8.0]:
		ribbon.draw_dashed_line(Vector2(14,y),Vector2(ribbon.size.x-14,y),THREAD,1.8,6.5)
	if not paired:
		for x: float in [18.0,ribbon.size.x-18.0]:
			var at := Vector2(x,ribbon.size.y*0.5)
			for s: float in [-1.0,1.0]:
				var half := Vector2(s*5,5)
				ribbon.draw_line(at-half,at+half,THREAD,2.6,true)


func _turn(open: bool) -> void:
	ribbon.text = "Fold sketch" if open else "Tea for two"
	ribbon.accessibility_name = ribbon.text
	ribbon.accessibility_description = "Fold the tea picture away." if open else "Open the drawing of the snail and the bee."
	paper.visible = open
	if open:
		study.play()
	else:
		study.set_process(false)


func _closed() -> void:
	if not is_visible_in_tree():
		ribbon.set_pressed_no_signal(false)
		_turn(false)


func _layout() -> void:
	var small := size.x < 1000.0
	BINDING.place_ribbon(ribbon,small,paired,true)
	paper.position = Vector2(490,62) if small else Vector2(648,157)
	paper.size = Vector2(354,225) if small else Vector2(446,318)
	study.position = Vector2(8,7) if small else Vector2(10,12)
	study.size = Vector2(338,174) if small else Vector2(426,239)
	caption.add_theme_font_size_override("font_size",21 if small else 28)
	caption.position = Vector2(8,182) if small else Vector2(10,254)
	caption.size = Vector2(paper.size.x-2*caption.position.x,34 if small else 47)
