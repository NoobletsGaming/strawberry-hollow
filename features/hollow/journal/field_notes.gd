extends Control
## The shared book already draws the paper, tabs, heading, area and Pip.
## This layer never captures a tap or advances a thought when opened.
const SKETCH := preload("res://features/hollow/journal/field_sketch.gd")

const PLAN := preload("res://features/hollow/journal/bridge_leaf.gd")
const TEA := preload("res://features/hollow/journal/tea_leaf.gd")
var _materials_at_station := false
var _plan: PLAN
var _tea: TEA
var _folds := ButtonGroup.new()
var _sketch := SKETCH.new()
var _entry: Label
var _knot: Label
var _observation: Label
var _opening: Label
var _ending: Label


func _init() -> void:
	name = "FieldNotes"
	_folds.allow_unpress = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_sketch.name = "FieldSketch"
	_sketch.accessibility_name = "Chibi’s field sketch"
	add_child(_sketch)
	_observation = _caption("SketchCaption")
	_opening = _caption("ThoughtOpening")
	_ending = _caption("ThoughtEnding")
	_ending.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_entry = _caption("ChibiEntry")
	_knot = _caption("KnotTechnique")
	_knot.add_theme_color_override("font_color", Color("81452e"))
	resized.connect(_layout)


func _caption(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	return label


func _write(label: Label, words: String) -> void:
	label.text = words
	label.visible = not words.is_empty()


func keep_plans_at_station() -> void:
	# The story book has a live list of materials on Today. Keep Briar’s
	# construction drawing on the planning bench, including after rebinding.
	_materials_at_station = true
	if is_instance_valid(_plan):
		_plan.free()
		_plan = null
		if is_instance_valid(_tea) and _tea.paired:
			_tea.paired = false
			_tea._layout()
		_layout()


func show_notes(fields: Dictionary) -> void:
	var dew: Array = fields.get("beads", [])
	var pose := int(fields.get("flower_pose", -1))
	var first: String = fields.get("first", "")
	var knot := bool(fields.get("knot", false))
	var memory := ""
	var detail := ""
	var sketch := PackedStringArray()
	if not dew.is_empty():
		sketch.append("Dew on the spider’s web. Pip offers her dipper.")
		if fields.get("took_dipper", false):
			memory = "I gave the web a drink." if int(fields.get("returned_with", 0)) > 0 else "I held Pip’s dipper."
		else:
			memory = "I watched Pip pour."
	if fields.get("stood_beside", false) and not fields.get("took_dipper", false):
		memory = "Pip stood beside me."
	if int(fields.get("seams", 0)) > 0:
		sketch.append("A dormouse curled up beneath a willow arch.")
		detail = "I drew a little bed for a mouse."
	if knot:
		memory = "I watched Briar tie it." if fields.get("delegated", false) else "I know that knot!"
	if pose >= 0:
		var kind := SKETCH.petal_for(fields)
		var subject := "A sprout."
		if pose == 3:
			subject = "A green bud."
		elif pose == 4:
			subject = ["A curl of pink.", "A curl of gold.", "A curl of lilac."][kind]
		elif pose == 5:
			subject = ["A pink flower with two freckles.",
					"A honey-yellow flower with an amber ray on each petal.",
					"A lilac flower with a cream star on each petal."][kind]
		sketch.append(subject)
		if pose < 5:
			sketch.append(["Each leaf has two freckles.", "Each leaf has a gold stripe.",
					"Each leaf has pale spots."][kind])
		if pose == 5 and fields.get("pollen", false):
			detail = "I watched a bee take a sip."
			sketch.append("Specks of pollen beside the flower.")
		elif pose == 5:
			detail = ["I found two freckles.", "I found five sunbeams.", "I counted five little stars."][kind]
		elif pose == 4:
			detail = ["I saw a curl of pink.", "I saw a curl of gold.", "I saw a curl of lilac."][kind]
		elif pose == 3:
			detail = "I found a little bud."
		else:
			detail = ["I saw two little leaves.", "I saw a stripe of gold.", "I saw tiny pale spots."][kind]
	_sketch.setup(fields)
	_sketch.visible = not sketch.is_empty()
	_sketch.accessibility_description = " ".join(sketch)
	_write(_entry, memory)
	_write(_knot, "Two loops and a tuck." if knot else "")
	_write(_observation, detail if first.is_empty() else "")
	_write(_opening, first)
	_write(_ending, fields.get("last", ""))
	if not _materials_at_station and fields.get("briar_plan") == true:
		if not is_instance_valid(_plan):
			_plan = PLAN.new()
			_plan.ribbon.button_group = _folds
			add_child(_plan)
			_plan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elif is_instance_valid(_plan):
		_plan.free()
		_plan = null
	if fields.get("tea_for_two") == true:
		if not is_instance_valid(_tea):
			_tea = TEA.new()
			_tea.ribbon.button_group = _folds
			add_child(_tea)
			_tea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elif is_instance_valid(_tea):
		_tea.free()
		_tea = null
	var paired := is_instance_valid(_plan) and is_instance_valid(_tea)
	if is_instance_valid(_plan) and _plan.paired != paired:
		_plan.paired = paired
		_plan._layout()
	if is_instance_valid(_tea) and _tea.paired != paired:
		_tea.paired = paired
		_tea._layout()
	_layout()


## Down from Journal or Tab reaches earned bookmarks. Leave the row of
## page tabs alone when the player is moving horizontally across the book.
func wire_bookmarks(tab: Button, options: Button, resume: Button) -> void:
	var marks: Array[Button] = []
	if is_instance_valid(_plan):
		marks.append(_plan.ribbon)
	if is_instance_valid(_tea):
		marks.append(_tea.ribbon)
	if marks.is_empty():
		return
	tab.focus_neighbor_bottom = tab.get_path_to(marks[0])
	tab.focus_next = tab.focus_neighbor_bottom
	options.focus_previous = options.get_path_to(marks[-1])
	for i in marks.size():
		var mark := marks[i]
		mark.focus_neighbor_top = mark.get_path_to(tab)
		mark.focus_neighbor_bottom = mark.get_path_to(resume)
		mark.focus_neighbor_left = mark.get_path_to(tab if i == 0 else marks[i-1])
		mark.focus_neighbor_right = mark.get_path_to(resume if i == marks.size()-1 else marks[i+1])
		mark.focus_previous = mark.focus_neighbor_left
		mark.focus_next = mark.get_path_to(options if i == marks.size()-1 else marks[i+1])


func _place(label: Label, bounds: Rect2, point_size: int) -> void:
	label.add_theme_font_size_override("font_size", point_size)
	label.position = bounds.position
	label.size = bounds.size


func _layout() -> void:
	# JournalContent is always in book coordinates, inside its safe-area
	# transform. Keep the right caption clear of the pressed clover.
	if size.x < 1000.0:
		_sketch.position = Vector2(145,157)
		_sketch.size = Vector2(295,120)
		_place(_observation, Rect2(132,292,317,50), 19)
		_place(_opening, Rect2(132,281,317,31), 21)
		_place(_ending, Rect2(132,312,317,58), 19)
		_place(_entry, Rect2(507,289 if _knot.visible else 299,292,28), 20)
		_place(_knot, Rect2(507,317,292,26), 18)
	else:
		_sketch.position = Vector2(201,309)
		_sketch.size = Vector2(403,164)
		_place(_observation, Rect2(183,484,438,60), 22)
		_place(_opening, Rect2(183,474,438,36), 24)
		_place(_ending, Rect2(208,510,388,68), 22)
		_place(_entry, Rect2(654,477 if _knot.visible else 485,431,32), 23)
		_place(_knot, Rect2(654,509,431,28), 19)
