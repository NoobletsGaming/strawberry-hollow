extends Control
## A clipped map sheet. Coordinates are east and south in survey metres.
signal selected(id: String)
signal pan_changed

const SURVEY := preload("res://features/hollow/book/atlas/projection.gd")
const ART := preload("res://features/hollow/book/atlas/illustrator.gd")
const FONT: Font = preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("65483d")
const LINE := Color("a57557")
const PAPER := Color("ead2aa")
const GOLD := Color("b28b4c")
const LEAF := Color("84965c")
const WATER := Color("789b9a")

class Ink extends Control:
	var sheet
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if sheet:
			sheet._paint(self)

var _ink: Ink
var _art := ART.new()
var _zone := "town"
var _marks: Array = []
var _player := Vector3.INF
var _facing := Vector3.FORWARD
var _bounds := SURVEY.BOUNDS.duplicate()
var _east_edge := 0.
var _views := {
	"town": {"center": Vector2.ZERO, "zoom": 2.5, "ready": false, "follow": true},
	"hollow": {"center": Vector2.ZERO, "zoom": 2., "ready": false, "follow": true}
}
var chosen := ""
var panning := false
var _held := false
var _button := 0
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _moved := false
var _touches := {}
var _touch_moved := false
var _last_step := 0
var _ribbon_meshes: Array[ArrayMesh] = []

func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	accessibility_name = "Map. Select a drawing or press Select to pan."
	_ink = Ink.new()
	_ink.sheet = self
	add_child(_ink)
	resized.connect(_resize)
	focus_entered.connect(_redraw)
	focus_exited.connect(_redraw)

func _resize() -> void:
	_ink.size = size
	_limit()
	_redraw()

func _redraw() -> void:
	_ink.queue_redraw()

func present(zone: String, marks: Array, player: Vector3, facing: Vector3, bounds: Dictionary, player_zone: String) -> void:
	_zone = zone
	_marks = marks
	_player = player if zone == player_zone else Vector3.INF
	_facing = facing
	_bounds = bounds
	# Recompute on restore. A marker from a later page must not change
	# the size of an earlier page or disclose the walk beyond the tree.
	_east_edge = player.x if player_zone == "hollow" and player.is_finite() else 0.
	for mark: Dictionary in marks:
		var point: Vector3 = mark.point
		if point.is_finite() and str(mark.get("zone", "")) == "hollow" and str(mark.get("stage", "")) == "visited":
			_east_edge = maxf(_east_edge, point.x)
	var view: Dictionary = _views[_zone]
	if bool(view.follow) and _player.is_finite():
		view.center = SURVEY.xz(_player)
		view.ready = true
	if not bool(view.ready):
		var total := Vector2.ZERO
		var count := 0
		for mark: Dictionary in _marks:
			if str(mark.get("zone", "")) == _zone:
				total += SURVEY.xz(mark.point)
				count += 1
		view.center = total / count if count > 0 else _extent().get_center()
		view.ready = true
	_limit()
	_redraw()

func _extent() -> Rect2:
	if _zone == "hollow" and not _bounds.has("hollow"):
		return SURVEY.hollow_sheet(_east_edge)
	return SURVEY.bounds_for(_zone, _bounds)

func _view() -> Dictionary:
	return _views[_zone]

func _scale() -> float:
	return SURVEY.fit_scale(size, _extent()) * float(_view().zoom)

func _project(point: Vector2) -> Vector2:
	return SURVEY.project(point, _view().center, _scale(), size)

func _unproject(point: Vector2) -> Vector2:
	return SURVEY.unproject(point, _view().center, _scale(), size)

func _limit() -> void:
	if size.x > 1. and size.y > 1.:
		_view().center = SURVEY.clamp_center(_view().center, _extent(), size, _scale())

func whole() -> void:
	var view := _view()
	view.center = _extent().get_center()
	view.zoom = 1.
	view.follow = false
	panning = false
	_limit()
	_redraw()
	pan_changed.emit()

func home() -> void:
	if not _player.is_finite():
		return
	var view := _view()
	view.center = SURVEY.xz(_player)
	view.zoom = maxf(1.8, float(view.zoom))
	view.follow = true
	panning = false
	_limit()
	_redraw()
	pan_changed.emit()

## Frame a place and its destination together, leaving room for the drawings.
func frame_points(a: Vector2, b: Vector2) -> void:
	if size.x <= 1. or size.y <= 1.: return
	var view := _view()
	var padding := Vector2(14, 9) if _zone == "town" else Vector2(5, 4)
	var minimum := Vector2(28, 17) if _zone == "town" else Vector2(11, 8)
	var span := (b - a).abs() + padding
	span.x = maxf(span.x, minimum.x)
	span.y = maxf(span.y, minimum.y)
	var desired := minf(size.x / span.x, size.y / span.y)
	var base := SURVEY.fit_scale(size, _extent())
	view.zoom = clampf(desired / base, 1., 12.)
	view.center = (a + b) * .5
	view.ready = true
	view.follow = false
	_limit()
	_redraw()

func zoom_by(factor: float, anchor := Vector2.INF) -> void:
	if size.x <= 1.:
		return
	if not anchor.is_finite():
		anchor = size * .5
	var world := _unproject(anchor)
	var view := _view()
	view.zoom = clampf(float(view.zoom) * factor, 1., 12.)
	view.center = world - (anchor - size * .5) / _scale()
	view.follow = false
	_limit()
	_redraw()

func toggle_pan() -> void:
	panning = not panning
	grab_focus()
	_redraw()
	pan_changed.emit()

func _pan(delta: Vector2) -> void:
	var view := _view()
	view.center = Vector2(view.center) - delta / _scale()
	view.follow = false
	_limit()
	_redraw()

func _local_marks() -> Array:
	var found := []
	for mark: Dictionary in _marks:
		if str(mark.get("zone", "")) == _zone:
			found.append(mark)
	return found

func _major(kind: String) -> bool:
	return kind in ["house", "cottage", "tree", "glen", "bridge", "root_bridge", "pitch", "park", "gate", "log", "creek", "pool", "nest", "meadow", "loom"]

## Drawings may sit beside their actual survey point when two observations
## share a place. A fine leader connects each drawing to its exact position.
func _positions(marks: Array) -> Dictionary:
	var result := {}
	var occupied: Array[Dictionary] = []
	if _player.is_finite():
		occupied.append({"at": _project(SURVEY.xz(_player)), "r": 13.})
	for mark: Dictionary in marks:
		var kind := str(mark.get("kind", "leaf"))
		var id := str(mark.get("id", ""))
		if kind == "path" or id.is_empty(): continue
		var world := SURVEY.xz(mark.point)
		var anchor := _project(world)
		if not Rect2(Vector2(-80, -80), size + Vector2(160, 160)).has_point(anchor): continue
		var diameter := 62. if _major(kind) else 43.
		if str(mark.get("stage", "")) == "last_seen": diameter = 44.
		var radius := diameter * .37
		var at := anchor
		for attempt in 32:
			var free := true
			for prior: Dictionary in occupied:
				var other: Vector2 = prior.at
				if at.distance_to(other) < radius + float(prior.r) + 3.:
					free = false
					break
			if free: break
			var angle := -PI * .25 + (attempt % 8) * TAU / 8.
			at = anchor + Vector2(cos(angle), sin(angle)) * (radius + 17. + (attempt / 8) * 12.)
		result[id] = {"at": at, "anchor": anchor, "world": world, "diameter": diameter}
		occupied.append({"at": at, "r": radius})
	return result

func select_id(id: String) -> void:
	chosen = id
	_redraw()

func _pick(at: Vector2) -> void:
	var nearest := 34.
	var id := ""
	var positions := _positions(_local_marks())
	for key: String in positions:
		var d: float = positions[key].at.distance_to(at)
		if d < nearest:
			nearest = d
			id = key
	if not id.is_empty():
		chosen = id
		panning = false
		selected.emit(id)
		pan_changed.emit()
		_redraw()

func _direction(direction: Vector2) -> bool:
	if panning:
		_pan(-direction * size.y * .22)
		return true
	var positions := _positions(_local_marks())
	var origin: Vector2 = positions[chosen].at if positions.has(chosen) else size * .5
	var best := INF
	var target := ""
	for key: String in positions:
		if key == chosen: continue
		var delta: Vector2 = positions[key].at - origin
		if delta.dot(direction) < 1.:
			continue
		var cost := delta.length() + absf(delta.cross(direction)) * 1.8
		if cost < best:
			best = cost
			target = key
	if target.is_empty():
		return false
	chosen = target
	var point: Vector2 = positions[target].world
	if not Rect2(Vector2(32, 32), size - Vector2(64, 64)).has_point(_project(point)):
		var view := _view()
		view.center = point
		view.follow = false
		_limit()
	selected.emit(chosen)
	_redraw()
	return true

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			var factor := pow(1.18, maxf(1., event.factor))
			zoom_by(factor if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1. / factor, event.position)
			accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT] and _touches.is_empty():
			if event.pressed:
				grab_focus()
				_held = true
				_button = event.button_index
				_start = event.position
				_last = event.position
				_moved = false
			else:
				if _held and not _moved and _button == MOUSE_BUTTON_LEFT:
					_pick(event.position)
				_held = false
			accept_event()
	elif event is InputEventMouseMotion and _held:
		if event.position.distance_to(_start) > 4.: _moved = true
		if _moved: _pan(event.position - _last)
		_last = event.position
		accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed:
			grab_focus()
			_touches[event.index] = event.position
			_touch_moved = _touches.size() > 1
			_start = event.position
		else:
			if _touches.size() == 1 and not _touch_moved: _pick(event.position)
			_touches.erase(event.index)
			_touch_moved = true
		accept_event()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var old: Vector2 = _touches[event.index]
		if _touches.size() == 2:
			var other := Vector2.ZERO
			for index in _touches:
				if index != event.index: other = _touches[index]
			var before := (old + other) * .5
			var after: Vector2 = (event.position + other) * .5
			var distance := old.distance_to(other)
			if distance > 4.: zoom_by(event.position.distance_to(other) / distance, before)
			_pan(after - before)
		else:
			if event.position.distance_to(_start) > 4.: _touch_moved = true
			if _touch_moved: _pan(event.position - old)
		_touches[event.index] = event.position
		accept_event()
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor, event.position)
		accept_event()
	elif event is InputEventPanGesture:
		_pan(-event.delta * 14.)
		accept_event()
	elif has_focus():
		if event.is_action_pressed(&"ui_accept") and not event.is_echo():
			toggle_pan()
			accept_event()
			return
		var direction := Vector2.ZERO
		if event.is_action_pressed(&"ui_left"): direction = Vector2.LEFT
		elif event.is_action_pressed(&"ui_right"): direction = Vector2.RIGHT
		elif event.is_action_pressed(&"ui_up"): direction = Vector2.UP
		elif event.is_action_pressed(&"ui_down"): direction = Vector2.DOWN
		if direction != Vector2.ZERO:
			var now := Time.get_ticks_msec()
			if now - _last_step < 130:
				accept_event()
				return
			_last_step = now
			if _direction(direction): accept_event()

func _paint(d: CanvasItem) -> void:
	if size.x < 1. or size.y < 1.: return
	_ribbon_meshes.clear()
	d.draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	_paper(d)
	var marks := _local_marks()
	for mark: Dictionary in marks:
		if str(mark.get("stage", "")) == "visited" and str(mark.get("kind", "")) != "path":
			_land(d, mark)
	if not _walked(d, marks): _trail(d)
	for mark: Dictionary in marks:
		if str(mark.get("stage", "")) == "search":
			_ring(d, _project(SURVEY.xz(mark.point)), maxf(10., float(mark.get("radius", 3.)) * _scale()), GOLD)
	var positions := _positions(marks)
	for mark: Dictionary in marks:
		var id := str(mark.get("id", ""))
		if not positions.has(id): continue
		var p: Vector2 = positions[id].at
		var anchor: Vector2 = positions[id].anchor
		var stage := str(mark.get("stage", ""))
		var kind := str(mark.get("kind", "leaf"))
		var diameter: float = positions[id].diameter
		if p.distance_to(anchor) > 2.:
			d.draw_line(anchor, p, Color(INK, .55), 1.2, true)
			d.draw_circle(anchor, 2.4, INK, true, -1, true)
		if kind == "friend":
			kind = {"glen_bee": "bee", "glen_snail": "snail", "glen_moth": "moth", "glen_butterfly": "butterfly"}.get(id, kind)
		if str(mark.get("id", "")) == chosen:
			_ring(d, p, diameter * .53, GOLD)
		if stage == "last_seen":
			_ring(d, p, diameter * .58, LINE)
		if stage == "rumour":
			_ring(d, p, 15., LINE)
			d.draw_string(FONT, p + Vector2(-6, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
		else:
			_art.paint(d, kind, p, diameter, "outline" if stage == "outline" else "visited")
	_labels(d, marks, positions)
	_player_mark(d)
	_compass(d)

func _paper(d: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 92214
	# Uneven paper sizing and short fibres keep the sheet tactile at every zoom.
	for i in int(size.x * size.y / 11000.):
		var p := Vector2(rng.randf_range(0., size.x), rng.randf_range(0., size.y))
		var r := rng.randf_range(14., 46.)
		var wash := PackedVector2Array()
		for j in 12:
			var a := TAU * j / 12.
			wash.append(p + Vector2(cos(a) * r, sin(a) * r * .43) * rng.randf_range(.83, 1.1))
		d.draw_colored_polygon(wash, Color("b88855", .035))
	for i in int(size.x * size.y / 190.):
		var p := Vector2(rng.randf_range(0., size.x), rng.randf_range(0., size.y))
		d.draw_line(p, p + Vector2(rng.randf_range(1., 5.), rng.randf_range(-1., 1.)), Color(LINE, .14), .75, true)
	for i in 5:
		var inset := 1. + i * 1.5
		d.draw_rect(Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.), Color(LINE, .26 - i * .045), false, 1., true)
	var corner := Vector2(size.x - 1, 1)
	d.draw_colored_polygon(PackedVector2Array([corner + Vector2(-17, 0), corner + Vector2(0, 17), corner]), Color("cfa778", .65))
	d.draw_line(corner + Vector2(-17, 0), corner + Vector2(0, 17), Color(LINE, .7), 1., true)

func _land(d: CanvasItem, mark: Dictionary) -> void:
	var p := _project(SURVEY.xz(mark.point))
	var radius := SURVEY.reveal_radius(mark, _zone) * _scale()
	if radius < 1.: return
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(str(mark.get("id", "")).hash()) + 1
	var hue := Color("a6a565") if _zone == "town" else LEAF
	for layer in 2:
		var points := PackedVector2Array()
		var factor := 1. if layer == 0 else .73
		var phase := rng.randf_range(0., TAU)
		var offset := Vector2.ZERO if layer == 0 else Vector2(.13, -.10) * radius
		for i in 48:
			var a := TAU * i / 48.
			var r := radius * factor * (1. + .13 * sin(a * 3. + phase) + .08 * sin(a * 7. - phase))
			points.append(p + offset + Vector2(cos(a), sin(a)) * r * Vector2(1., .78))
		d.draw_colored_polygon(points, Color(hue, .16 if layer == 0 else .10))
		if layer == 0:
			for start in [3, 20, 34]:
				var edge := PackedVector2Array()
				for j in 7: edge.append(points[(start + j) % points.size()])
				d.draw_polyline(edge, Color(INK, .19), 1., true)
	for i in 32:
		var angle := rng.randf_range(0., TAU)
		var r := sqrt(rng.randf()) * radius * .82
		var q := p + Vector2(cos(angle), sin(angle) * .76) * r
		if q.distance_to(p) < 29.: continue
		var shade := Color(INK, .27)
		if i % 4 == 0:
			d.draw_arc(q, 3., PI, TAU, 8, shade, .9, true)
			d.draw_line(q - Vector2(3, 0), q + Vector2(4, 0), shade, .8, true)
		else:
			d.draw_line(q, q + Vector2(-3., -3.5), shade, .9, true)
			d.draw_line(q, q + Vector2(.5, -5.), shade, .9, true)
			d.draw_line(q, q + Vector2(3., -2.), shade, .9, true)

## Ordered path samples are supplied by the journal. Disjoint runs have
## different path IDs, and large gaps are never joined across blank paper.
func _walked(d: CanvasItem, marks: Array) -> bool:
	var runs := {}
	var any := false
	for mark: Dictionary in marks:
		if str(mark.get("kind", "")) != "path" or str(mark.get("stage", "")) != "visited": continue
		any = true
		var id := str(mark.get("path_id", "walk"))
		if not runs.has(id): runs[id] = []
		runs[id].append(mark)
	for id: String in runs:
		var run: Array = runs[id]
		var points := PackedVector2Array()
		var radius := 2.
		var last := Vector2.INF
		for mark: Dictionary in run:
			var world := SURVEY.xz(mark.point)
			if last.is_finite() and last.distance_to(world) > (22. if _zone == "town" else 8.):
				_ribbon(d, points, radius, id.hash())
				points.clear()
			var p := _project(world)
			if points.is_empty() or points[-1].distance_to(p) > .5: points.append(p)
			radius = clampf(SURVEY.reveal_radius(mark, _zone) * _scale() * .58, 2., 26.)
			last = world
		_ribbon(d, points, radius, id.hash())
	return any

## A single softly curved wash avoids dark joins where separate translucent
## strokes overlap. Its two pencil edges follow the same centre line.
func _ribbon(d: CanvasItem, points: PackedVector2Array, radius: float, seed_: int) -> void:
	if points.is_empty(): return
	if points.size() == 1:
		d.draw_circle(points[0], radius, Color(LEAF, .12), true, -1, true)
		return
	var curve := PackedVector2Array([points[0]])
	for i in points.size() - 1:
		var a := points[maxi(0, i - 1)]
		var b := points[i]
		var c := points[i + 1]
		var e := points[mini(points.size() - 1, i + 2)]
		var steps := clampi(ceili(b.distance_to(c) / 6.), 3, 24)
		for j in range(1, steps + 1):
			var t := j / float(steps)
			var q := .5 * (2. * b + (-a + c) * t + (2.*a - 5.*b + 4.*c - e) * t*t + (-a + 3.*b - 3.*c + e) * t*t*t)
			if curve[-1].distance_to(q) > .05: curve.append(q)
	if curve.size() < 2: return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in curve.size():
		var tangent := (curve[mini(curve.size() - 1, i + 1)] - curve[maxi(0, i - 1)]).normalized()
		var normal := tangent.orthogonal()
		var width := radius * (1. + .035 * sin(i * .62))
		if i > 0 and i < curve.size() - 1:
			var before := curve[i] - curve[i - 1]
			var after := curve[i + 1] - curve[i]
			var bend := absf(before.angle_to(after))
			var bend_radius := (before.length() + after.length()) * .25 / maxf(.001, sin(bend * .5))
			width = minf(width, bend_radius * .70)
		left.append(curve[i] + normal * width)
		right.append(curve[i] - normal * width)
	# A triangle strip works for paths that turn back on themselves. Polygon
	# triangulation cannot represent a tight inner bend reliably.
	var strip := PackedVector2Array()
	var start_dir := (curve[1] - curve[0]).normalized()
	var start_normal := (left[0] - curve[0]).normalized()
	var start_width := left[0].distance_to(curve[0])
	for j in 4:
		var a := PI * .5 * (1. - j / 4.)
		var centre := curve[0] - start_dir * start_width * sin(a)
		var offset := start_normal * start_width * cos(a)
		strip.append(centre + offset)
		strip.append(centre - offset)
	for i in curve.size():
		strip.append(left[i])
		strip.append(right[i])
	var end_dir := (curve[-1] - curve[-2]).normalized()
	var end_normal := (left[-1] - curve[-1]).normalized()
	var end_width := left[-1].distance_to(curve[-1])
	for j in range(1, 5):
		var a := PI * .5 * j / 4.
		var centre := curve[-1] + end_dir * end_width * sin(a)
		var offset := end_normal * end_width * cos(a)
		strip.append(centre + offset)
		strip.append(centre - offset)
	var vertices := PackedVector3Array()
	for p in strip: vertices.append(Vector3(p.x, p.y, 0.))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	_ribbon_meshes.append(mesh)
	d.draw_mesh(mesh, null, Transform2D.IDENTITY, Color(LEAF, .12))
	d.draw_polyline(left, Color(LINE, .22), .9, true)
	d.draw_polyline(right, Color(LINE, .17), .9, true)
	d.draw_polyline(curve, Color(GOLD, .40), 2., true)
	d.draw_polyline(curve, Color(PAPER, .73), .85, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(seed_) + 1
	for i in range(2, curve.size(), 4):
		var normal := (left[i] - curve[i]).normalized()
		var p := curve[i] + normal * radius * rng.randf_range(-.9, .9)
		d.draw_line(p, p + Vector2(2., -2.5), Color(INK, .20), .75, true)

func _trail(d: CanvasItem) -> void:
	var points: Array = SURVEY.TRAILS.get(_zone, [])
	for i in maxi(0, points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / (1.5 if _zone == "town" else .4)))
		for j in n:
			var from := a.lerp(b, j / float(n))
			var to := a.lerp(b, (j + 1.) / n)
			if SURVEY.visible_land((from + to) * .5, _marks, _zone):
				var width := clampf(_scale() * (.72 if _zone == "town" else .35), 1.5, 6.)
				d.draw_line(_project(from), _project(to), Color(LINE, .55), width + 1., true)
				d.draw_line(_project(from), _project(to), Color(PAPER, .95), width, true)

func _ring(d: CanvasItem, p: Vector2, radius: float, color: Color) -> void:
	for i in 24:
		var a := TAU * i / 24.
		d.draw_arc(p, radius, a, a + TAU / 24. * .49, 4, Color(color, .82), 1.3, true)

func _labels(d: CanvasItem, marks: Array, positions: Dictionary) -> void:
	var used: Array[Rect2] = []
	var ordered := []
	var viewport := Rect2(Vector2.ZERO, size)
	for id: String in positions:
		var p: Vector2 = positions[id].at
		var radius: float = positions[id].diameter * .40
		used.append(Rect2(p - Vector2.ONE * radius, Vector2.ONE * radius * 2.))
	if _player.is_finite():
		used.append(Rect2(_project(SURVEY.xz(_player)) - Vector2.ONE * 11., Vector2.ONE * 22.))
	for mark: Dictionary in marks:
		var id := str(mark.get("id", ""))
		if not positions.has(id): continue
		if id == chosen: ordered.push_front(mark)
		else: ordered.append(mark)
	for mark: Dictionary in ordered:
		var id := str(mark.get("id", ""))
		var stage := str(mark.get("stage", ""))
		if stage not in ["last_seen", "outline", "rumour", "search"] and id != chosen: continue
		var p: Vector2 = positions[id].at
		var diameter: float = positions[id].diameter
		if not viewport.has_point(p): continue
		var title := str(mark.get("title", ""))
		if title.length() > 24: title = title.left(22) + "…"
		var font_size := 16 if id == chosen else 15
		var width := FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 10.
		var margin := diameter * .43
		var extent := Vector2(width, 21.)
		var candidates := [Rect2(p + Vector2(margin, -10.), extent), Rect2(p + Vector2(-width * .5, margin), extent), Rect2(p + Vector2(-width - margin, -10.), extent), Rect2(p + Vector2(-width * .5, -margin - 21.), extent)]
		for r: Rect2 in candidates:
			if not viewport.encloses(r): continue
			var free := true
			for u in used:
				if u.intersects(r): free = false
			if not free: continue
			used.append(r)
			d.draw_rect(r, Color(PAPER, .93))
			d.draw_line(Vector2(r.position.x + 2., r.end.y - 1.), r.end - Vector2(2., 1.), Color(LINE, .54), .8, true)
			d.draw_string(FONT, r.position + Vector2(5., 16.), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
			break

func _player_mark(d: CanvasItem) -> void:
	if not _player.is_finite(): return
	var p := _project(SURVEY.xz(_player))
	var forward := SURVEY.xz(_facing).normalized()
	if forward.length_squared() < .1: forward = Vector2.UP
	var side := forward.orthogonal()
	d.draw_circle(p, 9., Color(PAPER, .94), true, -1, true)
	d.draw_arc(p, 9., 0., TAU, 24, GOLD, 1.5, true)
	var arrow := PackedVector2Array([p + forward * 10., p - forward * 6. + side * 5., p - forward * 3., p - forward * 6. - side * 5.])
	d.draw_colored_polygon(arrow, INK)

func _compass(d: CanvasItem) -> void:
	var p := Vector2(20, 27)
	d.draw_circle(p, 14., Color(PAPER, .95), true, -1, true)
	d.draw_arc(p, 12., 0., TAU, 32, LINE, 1., true)
	d.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -11), p + Vector2(4, 2), p, p + Vector2(-4, 2)]), INK)
	d.draw_line(p, p + Vector2(0, 10), LINE, 1.2, true)
	d.draw_string(FONT, p + Vector2(-5, -16), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	var metres := 1.
	while metres * _scale() < 32.: metres *= 2.
	var length := metres * _scale()
	var a := Vector2(12, size.y - 11)
	d.draw_line(a, a + Vector2(length, 0), INK, 1.2, true)
	d.draw_line(a - Vector2(0, 4), a + Vector2(0, 3), INK, 1., true)
	d.draw_line(a + Vector2(length, -4), a + Vector2(length, 3), INK, 1., true)
	d.draw_string(FONT, a + Vector2(length + 5, 3), str(int(metres)) + " m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
