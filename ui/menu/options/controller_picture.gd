extends Control
## A plain controller with one part picked out, to show where a button usually is.

const BODY := Color("#e8d4ed")
const EDGE := Color("#795c9f")
const PART := Color("#b99ac4")
const PICKED := Color("#d9587a")
const DESIGN := Vector2(300, 200)
const ROUND := {
	"lefty": [Vector2(75, 85), 19.0], "righty": [Vector2(188, 128), 19.0],
	"a": [Vector2(226, 104), 9.0], "b": [Vector2(245, 85), 9.0],
	"x": [Vector2(207, 85), 9.0], "y": [Vector2(226, 66), 9.0],
	"back": [Vector2(131, 82), 5.5], "start": [Vector2(169, 82), 5.5],
}
const SQUARE := {
	"dpup": Rect2(105, 107, 14, 14), "dpdown": Rect2(105, 135, 14, 14),
	"dpleft": Rect2(91, 121, 14, 14), "dpright": Rect2(119, 121, 14, 14),
	"leftshoulder": Rect2(45, 34, 62, 13), "rightshoulder": Rect2(193, 34, 62, 13),
	"lefttrigger": Rect2(51, 12, 50, 17), "righttrigger": Rect2(199, 12, 50, 17),
}
const SAME_PART := {"leftx": "lefty", "leftstick": "lefty", "rightx": "righty", "rightstick": "righty"}

var _picked := ""


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func highlight(output: String) -> void:
	_picked = SAME_PART.get(output, output)
	queue_redraw()


func _draw() -> void:
	var fit := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	draw_set_transform((size - DESIGN * fit) * 0.5, 0.0, Vector2.ONE * fit)
	for part: String in SQUARE:
		if not part.begins_with("dp"):
			_draw_box(SQUARE[part], _color(part), 5)
	var outline := PackedVector2Array([
		Vector2(62, 46), Vector2(238, 46), Vector2(264, 62), Vector2(280, 120), Vector2(284, 168),
		Vector2(268, 188), Vector2(246, 182), Vector2(218, 156), Vector2(82, 156), Vector2(54, 182),
		Vector2(32, 188), Vector2(16, 168), Vector2(20, 120), Vector2(36, 62)])
	# Shrinking and growing again rounds the corners.
	outline = Geometry2D.offset_polygon(outline, -14.0)[0]
	outline = Geometry2D.offset_polygon(outline, 14.0, Geometry2D.JOIN_ROUND)[0]
	draw_colored_polygon(outline, BODY)
	outline.append(outline[0])
	draw_polyline(outline, EDGE, 2.5, true)
	for part: String in ROUND:
		draw_circle(ROUND[part][0], ROUND[part][1], _color(part), true, -1.0, true)
	for part: String in SQUARE:
		if part.begins_with("dp"):
			_draw_box(SQUARE[part], _color(part), 2)
	if ROUND.has(_picked):
		draw_arc(ROUND[_picked][0], ROUND[_picked][1] + 6.0, 0.0, TAU, 40, PICKED, 2.5, true)


func _color(part: String) -> Color:
	return PICKED if part == _picked else PART


func _draw_box(area: Rect2, color: Color, radius: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	draw_style_box(box, area)
