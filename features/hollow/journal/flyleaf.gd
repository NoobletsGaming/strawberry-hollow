extends "res://features/hollow/journal/field_sketch.gd"
## The first mark in an otherwise empty book. No destination is known yet.
const NOTE := "I brought my pencil.\nI’ll find my way."
const NOTE_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")

var _line := Label.new()
var _nameplate := false


func _ready() -> void:
	_line.name = "BookOwner" if _nameplate else "MapNote"
	_line.text = "Chibi" if _nameplate else NOTE
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.focus_mode = Control.FOCUS_NONE
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.add_theme_font_override("font", NOTE_FONT)
	_line.add_theme_color_override("font_color", ROSE if _nameplate else INK)
	add_child(_line)
	resized.connect(_layout_note)
	_layout_note()


func _layout_note() -> void:
	var compact := size.x < 1100.0
	if _nameplate:
		_line.add_theme_font_size_override("font_size", 36 if compact else 50)
		_line.size = Vector2(133,64) if compact else Vector2(188,87)
		var name_pos := Vector2(291,208) if compact else Vector2(402,390)
		_line.position = name_pos - _line.size*0.5
		return
	_line.add_theme_font_size_override("font_size", 24 if compact else 33)
	_line.size = Vector2(314, 84) if compact else Vector2(412, 112)
	var middle := Vector2(650, 207) if compact else Vector2(862, 350)
	_line.position = middle - _line.size * 0.5


## A pressed sprig around Chibi's name, until she has a page of her own.
func make_inscription() -> Control:
	var paper = get_script().new()
	paper._nameplate = true
	paper.name = "InsideCover"
	paper.accessibility_name = "Chibi’s notebook"
	return paper


func _sprig(compact: bool) -> void:
	var center := Vector2(291, 228) if compact else Vector2(402, 419)
	var unit := Vector2.ONE * (0.72 if compact else 1.0)
	draw_set_transform(center, 0.0, unit)
	_ink([-127,11, -107,7,-86,26,-55,27, -13,29,9,9,20,18,
		35,28,14,36,11,26, 6,14,50,29,89,14, 107,6,110,1,132,3], LEAF, 2.5)
	_leaf(Vector2(-83,21), Vector2(-112,-14), 10.4, Color("b4c873"))
	_leaf(Vector2(-94,18), Vector2(-133,29), 9.4)
	_leaf(Vector2(-58,27), Vector2(-81,41), 6.4)
	_leaf(Vector2(71,19), Vector2(109,34), 9.1, Color("b4c873"))
	_leaf(Vector2(108,7), Vector2(130,-24), 9.9)
	_leaf(Vector2(50,23), Vector2(67,37), 5.9)
	for pos: Vector2 in [Vector2(-133,3), Vector2(104,6)]:
		for i in 5:
			var petal := pos + Vector2.UP.rotated(TAU*i/5.0 + pos.y) * 10.1
			_dot(petal, 9.1, Color("b17653"))
			_dot(petal, 7.4, MILK)
		_dot(pos, 7.8, OCHRE)
		_dot(pos + Vector2(-1,-1), 5.6, GOLD)
		_dot(pos + Vector2(-2,-2), 1.9, MILK)


func _draw() -> void:
	var compact := size.x < 1100.0
	if _nameplate:
		_sprig(compact)
		return
	var middle := Vector2(285, 211) if compact else Vector2(394, 357)
	var scale_ink := Vector2.ONE * (0.87 if compact else 1.2)
	var corner := middle - Vector2(120, 94) * scale_ink
	draw_set_transform(corner, 0.0, scale_ink)
	# A single loose loop runs out of the sketch and into the graphite.
	_ink([40,100, 9,112,21,151,57,151, 100,152,96,118,76,130,
		55,143,87,174,126,148], Color("755045"), 2.9)
	_wash([43,60, 52,41,103,43,111,66, 117,85,95,115,81,117,
		66,120,32,82,43,60], Color("ed7d73"), ROSE, 3.1)
	_ink([49,69, 53,56,62,55,70,55], Color("ffb098"), 4.8)
	for seed in [Vector2(56,74), Vector2(72,67), Vector2(94,72),
			Vector2(68,88), Vector2(86,86), Vector2(81,102)]:
		draw_line(seed, seed + Vector2(1, 5), ROSE, 4.5, true)
		_dot(seed, 2.4, GOLD)
	_ink([76,56, 73,39,81,27,89,24], LEAF, 4.1)
	_leaf(Vector2(76,55), Vector2(39,31), 10.8)
	_leaf(Vector2(76,55), Vector2(114,34), 11.6, Color("bdd06c"))
	_leaf(Vector2(76,54), Vector2(63,65), 5.7)
	_leaf(Vector2(76,54), Vector2(89,63), 5.3)
	# Rotate around the point so it always meets the loop.
	draw_set_transform(corner + Vector2(126,148) * scale_ink, -0.84, scale_ink)
	_wash([0,0, 9,-4,16,-8,25,-11, 40,-9,40,9,25,11, 15,7,7,4,0,0], PEACH, INK, 2.7)
	_ink([1,0, 3,0,6,0,9,0], INK, 6.5)
	_wash([25,-11, 63,-11,97,-12,131,-11, 132,-5,132,6,131,11,
		87,10,58,11,25,11, 29,8,29,5,25,2, 21,0,29,-6,25,-11], GOLD, INK, 2.9)
	_ink([30,5, 62,5,98,4,126,5], OCHRE, 6.0)
	_ink([32,-6, 57,-7,90,-7,115,-6], MILK, 2.4)
	_wash([130,-11, 148,-13,153,-11,153,0, 153,12,148,12,130,11,
		128,4,128,-4,130,-11], Color("f39998"), ROSE, 2.7)
	_wash([123,-12, 126,-13,131,-13,135,-12, 134,-3,134,3,135,12,
		131,13,127,13,123,12, 122,4,122,-4,123,-12], MOSS, INK, 2.5)
	_ink([127,-9, 127,-8,127,-5,127,-1], MILK, 2.4)
