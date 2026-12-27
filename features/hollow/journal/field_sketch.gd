extends Control
## A transparent pencil study for the unused left leaf of JournalContent.
## Desktop Rect2(201,309,403,164), phone Rect2(145,157,295,120).
## Keep the words in real labels beneath it. All positions are design units.
##
## setup accepts a journey snapshot plus optional observations:
## beads = [[x,y,radius], ...] in the original silk plane, returned_with
## and took_dipper describe the offer. gestures.stood_beside (or stood_beside)
## records Pip's gesture. seams = 0..2, delegated = Briar finished the ties.
## flower_pose = -1 unseen, 0..5 as last observed. flower_id is the sprout's
## original entity id. petal = 0 Rose, 1 Honey, 2 Lilac. pollen = a witnessed
## sip. No polling or implied visits.

const PAPER := Vector2(492, 196)
const INK := Color("693e37")
const BARK := Color("84482f")
const OCHRE := Color("e69938")
const GOLD := Color("ffd776")
const LEAF := Color("526337")
const MOSS := Color("98ad53")
const MILK := Color("fff4d7")
const PEACH := Color("ffc58d")
const ROSE := Color("94384c")
const WATER := Color("356372")
const HUB := Vector2(1.76, 0.63)
# The rim in silk/lace.gd. A skewed scallop is part of this web.
const RIM := [
	Vector2(.99,.98), Vector2(1.33,.94), Vector2(1.67,.92), Vector2(2.04,.96),
	Vector2(2.42,1.02), Vector2(2.38,.78), Vector2(2.39,.49), Vector2(2.44,.18),
	Vector2(2.02,.19), Vector2(1.69,.16), Vector2(1.28,.20), Vector2(1.01,.17),
	Vector2(1.06,.45), Vector2(1.04,.71)
]

var _notes := {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	resized.connect(queue_redraw)

func setup(fields: Dictionary) -> void:
	_notes = fields.duplicate(true)
	queue_redraw()

func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0 or _notes.is_empty():
		return
	draw_set_transform_matrix(_page_transform())
	var drops: Array = _notes.get("beads", [])
	if not drops.is_empty():
		_web(drops)
		_offer()
	var seams := clampi(int(_notes.get("seams", 0)), 0, 2)
	if seams > 0:
		_shelter(seams)
	var pose := clampf(float(_notes.get("flower_pose", -1)), -1.0, 5.0)
	if pose >= 0.0:
		_flower(floori(pose), int(_notes.get("flower_id", 0)))
	draw_set_transform(Vector2.ZERO)

# A run of cubic pencil strokes, each continuing the preceding one.
func _path(c: Array) -> PackedVector2Array:
	var line := PackedVector2Array([Vector2(c[0],c[1])])
	for i in range(2, c.size(), 6):
		var a := line[-1]
		var b := Vector2(c[i],c[i+1])
		var d := Vector2(c[i+2],c[i+3])
		var e := Vector2(c[i+4],c[i+5])
		for j in range(1, 9):
			line.append(a.bezier_interpolate(b,d,e,j * 0.125))
	return line

func _ink(c: Array, hue := INK, width := 1.8) -> void:
	draw_polyline(_path(c), hue, width, true)

func _wash(c: Array, tint: Color, edge := INK, width := 2.1) -> void:
	var pts := _path(c)
	if pts[0] == pts[-1]:
		pts.resize(pts.size() - 1)
	draw_colored_polygon(pts, tint)
	# A second, lighter pass beside the darkest part of the outline.
	var under := PackedVector2Array()
	for i in range(1, mini(pts.size(), 12)):
		under.append(pts[i] + Vector2(-1.4 - 0.55 * sin(i), 1.1))
	draw_polyline(under, Color(edge,0.34), 1.1, true)
	pts.append(pts[0])
	draw_polyline(pts, edge, width, true)

func _dot(p: Vector2, radius: float, hue: Color) -> void:
	draw_circle(p, radius, hue, true, -1.0, true)

func _leaf(a: Vector2, b: Vector2, half: float, tint := MOSS) -> void:
	var axis := b - a
	var side := axis.normalized().orthogonal() * half
	var spine := a.lerp(b, 0.48) + side * 0.14
	var rim := PackedVector2Array()
	for i in 11:
		var t := i * 0.1
		rim.append(a.bezier_interpolate(a + axis * 0.20 + side, spine + side * 1.39, b, t))
	for i in range(1, 10):
		rim.append(b.bezier_interpolate(b - axis * 0.41 - side, spine - side * 1.25, a, i * 0.1))
	draw_colored_polygon(rim, tint)
	rim.append(a)
	draw_polyline(rim, LEAF, 1.65, true)
	draw_polyline(PackedVector2Array([a, spine, a.lerp(b, 0.86)]), LEAF, 1.2, true)
	for i in 4:
		var at := spine + axis * (i * 0.105 - 0.29)
		draw_line(at, at + axis * 0.14 + side * (0.50 + i * 0.05), Color("f2e79cba"), 1.6, true)

func _silk(at: Vector2) -> Vector2:
	return Vector2(88,54) + (at - HUB) * Vector2(94,-94)

func _web(drops: Array) -> void:
	var hub := _silk(HUB)
	for i in RIM.size():
		var a := _silk(RIM[i])
		var b := _silk(RIM[(i + 1) % RIM.size()])
		draw_line(hub, a, Color("686074a6"), 1.16, true)
		for span: float in [0.31, 0.64, 1.0]:
			var start := hub.lerp(a,span)
			var end := hub.lerp(b,span)
			var sag := start.lerp(end,0.5).lerp(hub,0.093) + Vector2.DOWN
			_ink([start.x,start.y,sag.x,sag.y,sag.x,sag.y,end.x,end.y], Color("536681a4"), 1.24)
	# One supple fork left in ink where the page might otherwise look ruled.
	_ink([9,102, 28,74, 19,48, 14,17], BARK, 4.3)
	_ink([11,98, 29,68, 19,34, 14,13], OCHRE, 1.7)
	_leaf(Vector2(18,42), Vector2(6,23), 4.6)
	_ink([127,11, 146,16, 151,13, 164,18], BARK, 3.0)
	_leaf(Vector2(146,14), Vector2(169,8), 4.4)
	for bead in drops:
		var p := _silk(Vector2(bead[0],bead[1]))
		var r := float(bead[2]) * 119.0
		_dot(p, r + 1.16, WATER)
		_dot(p, r, Color("89cecd"))
		_dot(p + Vector2(-0.32,-0.32) * r, r * 0.46, Color("fffdfa"))
		draw_arc(p,r * 0.69,0.13,1.53,6,MILK,1.1,true)

func _offer() -> void:
	var took := bool(_notes.get("took_dipper", false))
	var gestures: Dictionary = _notes.get("gestures", {})
	# Leave a translucent wing-tip in the margin beside the two hands.
	if _notes.get("stood_beside", gestures.get("stood_beside",false)):
		_wash([144,151, 129,137, 143,105, 160,103, 165,120, 152,133, 144,151],
				Color("c8a7df82"), Color("956081"), 1.5)
		_ink([144,146, 144,136, 152,115, 157,108], Color("be8a87"), 1.2)
		_ink([143,139, 150,121, 167,120, 169,124, 170,132, 158,139, 148,142], Color("956081"), 1.5)
	# Pip offers the dipper by its lug. The empty palm remains open.
	_wash([147,168, 138,160, 128,156, 114,154, 103,153, 87,147, 86,141,
			84,134, 100,138, 108,136, 118,134, 123,119, 130,126,
			135,131, 132,137, 146,141, 152,144, 157,148, 164,151], PEACH)
	_ink([98,145, 106,152, 121,146, 128,153, 134,156, 141,158, 147,162], Color("df8454"), 3.1)
	_wash([143,163, 143,156, 148,148, 157,146, 160,152, 170,151, 173,157,
			168,160, 171,172, 162,175, 154,171, 152,166, 143,163], Color("c69acf"))
	_ink([151,161, 157,161, 162,165, 164,169], Color("ffdfdd"), 2.2)
	# Carved alder, three bright wraps and a fluted shell.
	_ink([52,144, 82,137, 96,131, 129,124], BARK, 9.0)
	_ink([52,143, 82,135, 96,129, 129,123], GOLD, 3.3)
	for i in 3:
		var start := Vector2(73 + i * 4, 132 - i)
		draw_line(start,start + Vector2(3,11), LEAF if i == 1 else OCHRE, 3.1, true)
	_wash([85,120, 90,129, 101,139, 112,134, 121,130, 123,120, 124,113], Color("c98142"))
	_ink([92,121, 95,126, 101,131, 106,132], GOLD, 2.0)
	_ink([116,118, 117,124, 114,130, 111,132], BARK, 1.8)
	_wash([84,120, 82,113, 123,106, 125,113, 127,120, 87,126, 84,120], GOLD)
	_ink([89,118, 98,114, 114,113, 120,114], WATER, 3.4)
	_ink([91,117, 94,116, 98,115, 101,115], MILK, 1.8)
	if int(_notes.get("returned_with",0)) > 0:
		_dot(Vector2(111,106),3.0,WATER)
		_dot(Vector2(110,105),1.4,MILK)
	# A thumb through a cream cuff, or a little wave across the gap.
	if took:
		_wash([33,153, 39,149, 39,143, 44,138, 53,127, 63,128, 59,137,
				67,138, 69,148, 65,154, 61,160, 53,159, 45,167], PEACH)
		_ink([59,137, 52,139, 49,143, 51,149], INK, 2.1)
		_ink([58,144, 63,146, 61,152, 59,154], Color("d47a4f"), 1.9)
	else:
		_wash([27,147, 24,135, 12,119, 22,116, 26,115, 31,120, 35,125,
				33,117, 37,114, 41,120, 47,130, 44,141, 41,151], PEACH)
		_ink([28,126, 31,129, 34,130, 35,136], Color("c56c48"), 1.9)
	var cuff := Vector2(35,155) if took else Vector2(30,149)
	draw_set_transform_matrix(_page_transform(cuff, 0.55 if took else 0.05))
	_wash([-13,6, -14,10,-17,20,-14,26, -5,29,5,28,11,25, 15,20,12,12,13,4], Color("8fc2a1"))
	_wash([-14,-5, -7,-7,5,-5,13,-6, 16,-4,15,6,14,9,
			8,10,-4,8,-13,10, -16,8,-15,-2,-14,-5], MILK)
	for i in 5:
		var p := Vector2(5 * i - 10, -3)
		draw_line(p,p + Vector2(-1,10),Color("bf8754"),1.1,true)
	draw_set_transform_matrix(_page_transform())

func _page_transform(at := Vector2.ZERO, angle := 0.0) -> Transform2D:
	var zoom := minf(size.x / PAPER.x, size.y / PAPER.y)
	var page := Transform2D(0.0, Vector2.ONE * zoom, 0.0, (size - PAPER * zoom) * 0.5)
	return page * Transform2D(angle, at)

func _shelter(seams: int) -> void:
	# The willow arch reappears above Chibi's pillow. Leave one twig long.
	_ink([180,158, 206,166, 302,168, 329,158], Color("b07e6155"), 5.0)
	_ink([188,161, 202,174, 274,170, 283,167], Color("a8604169"), 1.4)
	_ink([195,153, 192,102, 212,63, 257,47, 292,57, 309,92, 313,154], INK, 12.0)
	_ink([195,153, 192,102, 212,63, 257,47, 292,57, 309,92, 313,154], Color("cb8347"), 7.6)
	_ink([192,138, 191,94, 214,65, 243,51], GOLD, 2.0)
	_ink([184,123, 189,93, 207,64, 239,51], Color("87482f66"), 1.3)
	_ink([288,61, 311,86, 322,108, 322,127], Color("87482f72"), 1.2)
	_ink([254,48, 246,40, 242,25, 251,19], BARK, 5.0)
	_leaf(Vector2(247,29), Vector2(277,14), 7.4)
	_leaf(Vector2(247,35), Vector2(230,21), 5.6, Color("c6c165"))
	if seams == 2:
		for i in 7:
			var offset := float(i - 3)
			var tip := Vector2(252 + offset * 23, 88 - 3.5 * offset * offset + 4.0 * sin(i * 4.1))
			_leaf(Vector2(254 + offset * 1.8,44), tip, 11.1, MOSS if i % 2 else Color("bac660"))
	# Pipkin's tail curves up behind one warm cinnamon ear.
	_wash([224,146, 224,106, 263,88, 282,104, 309,126, 280,155, 262,155], Color("dc8844"))
	_ink([265,145, 298,141, 298,113, 274,110], Color("af562f"), 5.6)
	_ink([271,142, 298,133, 286,113, 274,114], Color("ffbc68"), 2.3)
	_wash([212,135, 213,115, 226,104, 242,109, 267,116, 263,147, 240,152,
			227,154, 208,145, 212,135], Color("eda151"))
	_wash([235,111, 228,95, 246,89, 253,100, 261,111, 252,120, 244,119], Color("e09247"))
	_dot(Vector2(244,107),6.8,Color("c56d51"))
	_ink([241,104, 245,101, 249,105, 248,110], Color("ffb587"), 2.1)
	_ink([215,140, 222,143, 227,150, 242,141], Color("ffe2aa"), 8.0)
	_ink([223,125, 224,130, 232,132, 235,124], Color("482d36"), 2.8)
	_dot(Vector2(211,136),3.3,Color("53293b"))
	_ink([217,136, 211,132, 205,132, 202,133], INK, 1.0)
	_ink([218,140, 212,139, 205,140, 201,142], INK, 1.0)
	_ink([245,136, 248,131, 254,132, 256,135], Color("c96742"), 2.5)
	for i in 5:
		var tick := Vector2(263 + 3 * i,122 - 1.2 * i)
		draw_line(tick, tick + Vector2(1.5 + 0.5 * i,4.5), Color("ffda8fb8"), 1.5, true)
	_wash([189,149, 201,141, 214,151, 222,151, 231,142, 252,161, 264,150,
			272,143, 283,151, 292,146, 305,141, 329,144, 322,154,
			318,168, 184,170, 189,149], Color("96a550"), LEAF)
	for i in 17:
		var p := Vector2(196 + i * 7.2, 152.0 + 2.6 * cos(7.4 * i))
		draw_line(p,p + Vector2(4.4,5.0), Color("d9d67a") if i % 3 else LEAF, 2.0, true)
	_wash([229,150, 229,142, 237,141, 241,147, 245,153, 234,156, 229,150], Color("f9c086"), INK, 1.6)
	_binding(Vector2(199,104), -1.0)
	if seams == 2:
		_binding(Vector2(307,105), 1.0)
		var tail := [309,111, 341,134, 314,179, 281,182, 261,185, 254,173, 269,173,
				287,173, 313,192, 344,173]
		_ink(tail, BARK, 3.5)
		_ink(tail, GOLD, 1.5)
		# An echo in the colour of the sleeve she saw make the last tuck.
		var trace := Color("a16577a8") if _notes.get("delegated",false) else Color("638867a8")
		_ink([277,177, 298,182, 318,196, 342,178], trace, 1.6)

func _binding(p: Vector2, side: float) -> void:
	# Two wraps around the post, then one bight pulled through both.
	draw_set_transform_matrix(_page_transform(p))
	for i in 2:
		var y := float(i) * 5.3
		var wrap := [-10,y + 2*side, -4,y + 4, 4,y + 4, 10,y - 2*side]
		_ink(wrap, BARK, 6.4)
		_ink(wrap, GOLD if i else OCHRE, 3.5)
	var tuck := [0,5, 3*side,-9, 24*side,-11, 20*side,0,
			16*side,11, 1*side,0, 1*side,8, 1*side,14, -4*side,15, -7*side,19]
	_ink(tuck, BARK, 4.6)
	_ink(tuck, GOLD, 2.2)
	draw_set_transform_matrix(_page_transform())

# One reading for both the words and the picture. Earlier pages were Rose.
static func petal_for(fields: Dictionary) -> int:
	var mark: Variant = fields.get("petal", 0)
	return int(mark) if mark is int and mark in [1, 2] else 0

# Only the two true leaves have the seed's markings. The closed bud and
# its sepals still use the ordinary green leaf throughout the study.
func _blade(a: Vector2, b: Vector2, half: float, kind: int, tint := MOSS) -> void:
	var side := a.direction_to(b).orthogonal() * half
	_leaf(a, b, half, tint.lerp(Color("699782"), 0.47) if kind == 2 else tint)
	if kind == 1:
		# The amber stripe bends towards the point of the leaf.
		var wing := a.lerp(b, 0.46)
		var stripe := PackedVector2Array([wing - side * 0.62, a.lerp(b, 0.68), wing + side * 0.62])
		draw_polyline(stripe, Color("ffe240"), half * 0.55, true)
		draw_polyline(stripe, Color("fc941d"), half * 0.23, true)
	elif kind == 2:
		for signum: float in [-1.0, 1.0]:
			_dot(a.lerp(b, 0.535) + side * (signum * 0.42), half * 0.22, Color("e3f8c5"))
			_dot(a.lerp(b, 0.78) + side * (signum * 0.34), half * 0.14, Color("e3f8c5"))
	else:
		var low := a.lerp(b, 0.524) - side * 0.37
		var high := a.lerp(b, 0.667) + side * 0.19
		_dot(low, half * 0.42, Color("fda88d83"))
		_dot(high, half * 0.46, Color("fda88d99"))
		_dot(low, half * 0.23, Color("aa3138"))
		_dot(high, half * 0.18, Color("aa3138"))

func _flower(pose: int, identity: int) -> void:
	# Same six stages and individual lean as flower_view. Nothing marks the
	# soil on an unvisited page. The state comes from an observation.
	var phase := TAU * fposmod(float(identity % 104729) * 0.61803398875, 1.0)
	var lean := 0.23 * sin(phase)
	var heights := [20,38,69,88,99,108]
	var height := float(heights[pose])
	var base := Vector2(403,173)
	var tip := base + Vector2(10.0 + 45.0 * lean, -height)
	var stem := [base.x,base.y, 403,173 - height * 0.42, tip.x - 19,tip.y + height * 0.27, tip.x,tip.y]
	_ink([361,173, 379,166, 389,176, 408,171, 424,167, 440,179, 465,170], Color("85532b96"), 2.3)
	_ink([384,181, 395,179, 408,184, 425,178], Color("8b5b3297"), 1.4)
	_ink(stem,LEAF,6.3)
	_ink(stem,Color("b4bb57"),3.0)
	var shoot := smoothstep(0.0,2.6,pose)
	var sprig := _path(stem)
	var kind := petal_for(_notes)
	_blade(sprig[2], sprig[2] + Vector2(18 + 45 * shoot,-3 - 19 * shoot),
			6.2 + 6 * shoot, kind, Color("bfca66"))
	_blade(sprig[3], sprig[3] + Vector2(-20 - 30 * shoot,-4 - 28 * shoot),
			6.3 + 6 * shoot, kind)
	if pose < 2.0:
		_leaf(tip + Vector2(-3,6),tip + Vector2(8,-6),4.1)
		return
	var scale_bud := 0.31 if pose == 2 else 1.0
	if pose <= 3.0:
		draw_set_transform_matrix(_page_transform(tip, lean + 0.24).scaled_local(Vector2.ONE * scale_bud))
		_wash([0,3, -24,-5,-19,-31,-4,-37, 12,-38,27,-13,0,3], Color("b7bd58"), LEAF)
		_ink([-2,1, -9,-14,-7,-23,-4,-35], Color("f0dc82"), 2.3)
		_ink([0,2, 9,-9,6,-31,-4,-36], LEAF, 1.6)
		_leaf(Vector2(0,4),Vector2(-17,-18),5.0)
		_leaf(Vector2(0,4),Vector2(17,-15),5.0)
		draw_set_transform_matrix(_page_transform())
		return
	var spread := 0.18 if pose == 4 else 1.0
	var bloom := tip + Vector2(1,-13 * (1.0 - spread))
	# The first curl shows colour. Save the tiny petal marks for the open face.
	for i: int in [2,3,1,4,0]:
		var s := 0.24 + spread * 0.76
		var angle := lean - 0.05 - TAU * i / 5.0 + 0.038 * sin(i * 2.2)
		if pose == 4:
			angle = PI + lean + [0.08,0.52,0.31,-0.36,-0.57][i]
		elif i != 0:
			angle = lerp_angle(PI + lean, angle, 0.36 + 0.64 * spread)
		var reach := 44.0 + 2.5 * sin(i * 2.8 + 1.3)
		var extent := Vector2(0.54 + 0.46 * spread, lerpf(0.59 if i else 0.34,reach / 46.0,s))
		draw_set_transform_matrix(_page_transform(bloom,angle).scaled_local(extent))
		_petal(i == 0, kind, pose == 5)
	draw_set_transform_matrix(_page_transform())
	if pose == 4:
		_leaf(bloom + Vector2(0,10),bloom + Vector2(-22,-11),5.3)
		_leaf(bloom + Vector2(0,9),bloom + Vector2(20,-13),5.6)
		_leaf(bloom + Vector2(0,9),bloom + Vector2(-2,-10),5.0)
		return
	var heart := 4.0 + spread * 6.0
	_dot(bloom,heart + 1.3,BARK)
	_dot(bloom,heart,OCHRE)
	for i in 9:
		var v := Vector2.from_angle(i * TAU / 9.0 + 0.18)
		_dot(bloom + v * (0.79 * heart), heart * 0.23, GOLD if i % 2 else Color("ffe497"))
	_dot(bloom + Vector2(-1,-1),heart * 0.33,MILK)
	if _notes.get("pollen",false) and pose >= 5.0:
		# A few grains left on the rim of the page where she saw the sip.
		for grain: Vector2 in [Vector2(455,100),Vector2(461,106),Vector2(458,111),Vector2(470,106)]:
			_dot(grain,2.2,BARK)
			_dot(grain + Vector2(0,-0.5),1.7,GOLD)

func _petal(front: bool, kind: int, full: bool) -> void:
	# bloom.gdshader's pigments on paper, with a darker pencil for the rim.
	var tint := Color("ffb2b5")
	var edge := ROSE
	var light := Color("ffe5cf")
	if kind == 1:
		tint = Color("ffeb76")
		edge = Color("ac5418")
		light = Color("fff8bd")
	elif kind == 2:
		tint = Color("dfbaff")
		edge = Color("713d96")
		light = Color("f9eaff")
	_wash([0,-1, -9,3,-23,21,-18,35, -15,45,-7,49,0,43,
			7,50,18,44,19,32, 21,17,9,4,0,-1], tint, edge)
	if kind != 0:
		var root := Color("f78f2b75") if kind == 1 else Color("864bc478")
		_wash([0,1, -8,7,-16,17,-15,28, -5,22,5,27,15,30, 16,20,11,8,0,1],
				root, Color(root, 0.16), 1.0)
	_ink([-14,36, -11,41,-7,44,-3,42],MILK,2.0)
	_ink([15,25, 18,32,13,42,7,42],light,2.4)
	for i in 7:
		var x := float(i - 3)
		var end := 29.0 + 6.0 * cos(i * 3.8)
		_ink([0,4, x,10, x*3,14, x*4,end], Color(edge,0.38), 1.2 + 0.4 * sin(i * 4.6))
	if not full:
		return
	if kind == 1:
		_wash([0,3, -8,12,-5,21,0,35, 3,24,8,14,0,3], Color("d16616"), edge, 1.3)
		_ink([-2,9, -4,15,-1,23,0,29], Color("ffb332"), 1.7)
	elif kind == 2:
		_wash([0,20, 1,27,2,28,8,29, 2,30,1,31,0,38,
				-1,31,-2,30,-8,29, -2,28,-1,27,0,20], Color("fffbde"), Color("864bc4"), 1.4)
	elif front:
		_dot(Vector2(-7,31),2.4,Color("983343"))
		_dot(Vector2(-3,36),1.55,Color("983343"))
