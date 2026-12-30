extends Node3D
## A small, unhurried exchange of ripples with the hollow's one resident frog.
## All coordinates are local to the hollow. The caller owns entry and input.

const R := preload("res://features/hollow/glen/rain/runnels.gd")
const L := preload("res://features/hollow/glen/rain/landings.gd")
const MARKS := [Vector2(-0.88, -5.27), Vector2(-0.73, -5.86), Vector2(-1.02, -6.40)]
const OBSERVER := Vector2(-2.54, -5.95)
const PREP := 0.30
const SETTLE := 1.02
const BOB := 0.90

var _frog: Node3D
var _land: Node3D
var _active := false
var _busy := false
var _same := false
var _level := 0.0
var _season := 0
var _clock := 0.0
var _age := 0.0
var _flight := 0.65
var _invited := false
var _answer := false
var _current := 0
var _selected := 1
var _target := 1
var _face := Basis.IDENTITY
var _launch_face := Basis.IDENTITY
var _travel_face := Basis.IDENTITY
var _saved: Dictionary = {}
var _reaction := ""
var _preview: MeshInstance3D
var _reply: MeshInstance3D
var _places: Array[MeshInstance3D] = []
var _dawns: Array[StandardMaterial3D] = []
var _preview_mat: StandardMaterial3D
var _reply_mat: StandardMaterial3D

static func site(index: int, level: float) -> Vector3:
	var p: Vector2 = MARKS[posmod(index, MARKS.size())]
	return Vector3(p.x, R.water_mark(-1, level).y, p.y)

## The complete resting frog fits inside the pool and clear of the landing.
## The fixed pegs are checked separately from the moving raft.
static func clear_site(p: Vector3, raft: Transform3D) -> bool:
	var q := (Vector2(p.x, p.z) - Vector2(-R.POOL_X, R.POOL_Z)) / R.POOL_RADIUS
	if q.length() > 0.76:
		return false
	var local := raft.affine_inverse() * p
	if absf(local.x) < L.RAFT_HALF.x + 0.16 and absf(local.z) < L.RAFT_HALF.y + 0.16:
		return false
	for j in 2:
		var peg := L.peg_mark(-1, j)
		if Vector2(p.x - peg.x, p.z - peg.z).length() < 0.20:
			return false
	# The left bank tip reaches into the south of the pool.
	for j in 13:
		var t := float(j) / 12.0
		var edge: Vector3 = L._shape_curve(-1, t)
		var gap := Vector2(p.x - edge.x, p.z - edge.z).length()
		if gap < L._shape_width(-1, t) + 0.16:
			return false
	return true

static func _toward(from: Vector3, to: Vector3) -> Basis:
	var d := to - from
	return Basis(Vector3.UP, atan2(d.x, d.z)) if Vector2(d.x, d.z).length_squared() > 0.000001 else Basis.IDENTITY

## Two broken, tapered arcs lie on the water. Vertex alpha softens each end.
static func _ring_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for ring in 2:
		var radius := 1.0 if ring == 0 else 0.72
		for arc in 2:
			var first := count
			for i in 25:
				var t := float(i) / 24.0
				var a := TAU * (float(arc) * 0.5 + float(ring) * 0.09 + t * 0.37)
				var fade := pow(maxf(0.001, sin(PI * t)), 0.65)
				for side: float in [-1.0, 1.0]:
					var r := radius + side * 0.030 * fade
					s.set_color(Color(.94, .99, .92, .84 * fade))
					s.set_normal(Vector3.UP)
					s.add_vertex(Vector3(cos(a) * r, 0.0, sin(a) * r))
					count += 1
			for i in 24:
				var a := first + 2 * i
				for id: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
					s.add_index(id)
	return s.commit()

func _ring(mesh: Mesh, mat: StandardMaterial3D, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.hide()
	return node

func _build() -> void:
	if _preview != null:
		return
	var mesh := _ring_mesh()
	_preview_mat = StandardMaterial3D.new()
	_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_preview_mat.vertex_color_use_as_albedo = true
	_preview_mat.vertex_color_is_srgb = true
	_reply_mat = _preview_mat.duplicate() as StandardMaterial3D
	_preview = _ring(mesh, _preview_mat, "SelectedRipple")
	_reply = _ring(mesh, _reply_mat, "TouchRipple")
	for i in MARKS.size():
		var mat := _preview_mat.duplicate() as StandardMaterial3D
		_dawns.append(mat)
		_places.append(_ring(mesh, mat, "Dimple%d" % i))

## Both nodes already belong to the hollow. No new frog is created. Call only
## while the resident is home and the left beach has been shaped.
func setup(frog: Node3D, landings: Node3D) -> void:
	if _active:
		finish()
	_frog = frog
	_land = landings
	_build()
	hide()

func begin(level: float, season: int) -> bool:
	if _active or not is_instance_valid(_frog) or not is_instance_valid(_land) or not is_finite(level):
		return false
	for method: String in ["setup", "pose", "cup_pose", "cup_mount", "ride_pose", "inspect", "landing_mark", "swim_mark"]:
		if not _frog.has_method(method):
			return false
	if not _land.has_method("landing_pose"):
		return false
	_level = clampf(level, 0.0, 1.0)
	_season = clampi(season, 0, 3)
	var raft: Transform3D = _land.call("landing_pose", -1)
	for i in MARKS.size():
		if not clear_site(site(i, _level), raft):
			return false
	_saved = {"transform": _frog.transform, "visible": _frog.visible,
		"cup": _frog.call("cup_mount"), "cup_visible": _frog.get("_cup_visible"),
		"ride": _frog.get("_ride_frame"), "ride_blend": _frog.get("_ride_blend"),
		"inspect": _frog.get("_inspect_frame"), "inspect_amount": _frog.get("_inspect_amount"),
		"landing": _frog.call("landing_mark"), "end": _frog.call("swim_mark")}
	_invited = false
	_answer = false
	_current = 0
	_selected = 1
	_target = 1
	_clock = 0.0
	_age = 0.0
	_busy = false
	_active = true
	_frog.transform = Transform3D.IDENTITY
	_frog.show()
	_frog.call("cup_pose", Transform3D.IDENTITY, false)
	_frog.call("inspect", Transform3D.IDENTITY, 0.0)
	_frog.call("setup", site(0, _level), site(0, _level))
	_face = _toward(site(0, _level), _observer())
	_reaction = "I wonder if those two eyes can see my finger."
	var tint: Color = [Color("a8c397"), Color("9bc4a8"), Color("d0bb86"), Color("a6bfd0")][_season]
	_preview_mat.albedo_color = tint.lerp(Color("fff5c6"), 0.84)
	for i in _dawns.size():
		var sky: Color = [Color("d0f2ed"),Color("efeabf"),Color("ffe0b0")][i]
		_dawns[i].albedo_color = tint.lerp(sky,.74)
	_reply_mat.albedo_color = tint.lerp(Color.WHITE, 0.55)
	_sample()
	show()
	return true

func _observer() -> Vector3:
	return Vector3(OBSERVER.x, R.water_mark(-1, _level).y + 0.68, OBSERVER.y)

func _root_at(i: int) -> Vector3:
	return site(i, _level) - Vector3.UP * 0.020

## The selected water mark is suitable for projection to a finger cursor.
func mark() -> Vector3:
	return site(_selected, _level) if _active else Vector3.INF

func spot(index: int) -> Vector3:
	return site(index,_level) if _active and index in [0,1,2] else Vector3.INF

func invite(wait: bool) -> void:
	_invited = wait
	if _active and not _busy:
		_sample()

func until_splash() -> float:
	return (BOB*.41 if _same else PREP+_flight)-_age

func choice() -> int:
	return _selected

func choose(direction: int) -> void:
	if not _active or _busy or direction == 0:
		return
	_selected = posmod(_selected + (1 if direction > 0 else -1), MARKS.size())
	_sample()

## A tap is accepted only after the previous response settles. Tapping the
## frog's own mark invites a bob, and is always a valid choice.
func tap(answer := false) -> bool:
	if not _active or _busy:
		return false
	var raft: Transform3D = _land.call("landing_pose", -1)
	if not clear_site(mark(), raft):
		return false
	_answer = answer
	_target = _selected
	_same = _target == _current
	_launch_face = _face
	_travel_face = _toward(_root_at(_current), _root_at(_target)) if not _same else _face
	_flight = clampf(_root_at(_current).distance_to(_root_at(_target)) * 0.34 + 0.40, 0.58, 0.85)
	_age = 0.0
	_busy = true
	_frog.call("setup", site(_target, _level), site(_target, _level))
	_sample()
	return true

func quiet() -> bool:
	return _active and not _busy

func reaction() -> String:
	return _reaction

func camera() -> Dictionary:
	var water := R.water_mark(-1, _level).y
	var centre := Vector3(-1.02, water + 0.10, -5.83)
	return {"eye": Vector3(-2.72, water + 0.92, -4.79), "aim": centre, "fov": 42.0}

func _pose(frame: Transform3D, turn: float, leap: float, splash: float, look: Vector3) -> void:
	_frog.call("ride_pose", frame, 1.0)
	_frog.call("pose", _clock, turn, leap, 0.0, splash, look)

func _water_ring(node: MeshInstance3D, mat: StandardMaterial3D, p: Vector3, radius: float, alpha: float) -> void:
	node.position = p + Vector3.UP * 0.0018
	node.scale = Vector3(radius, 1.0, radius)
	var colour := mat.albedo_color
	colour.a = clampf(alpha, 0.0, 1.0)
	mat.albedo_color = colour
	node.visible = alpha > 0.001

func _places_on_water() -> void:
	# Keep the other two contact patches visible on a touch screen.
	# These fragments follow the height of the water, even on a low day.
	for i in _places.size():
		if _busy or _invited or i==_selected:
			_places[i].hide()
			continue
		var phase := _clock*2.4+float(i)*2.1
		var breath := .5+.5*sin(phase)
		var span := .122+.018*breath+.028*float(i==_current)
		_places[i].rotation.y = float(i)*1.3+.21*sin(phase*.47)
		_water_ring(_places[i],_dawns[i],site(i,_level),span,.29+.12*breath)

func _sample() -> void:
	_places_on_water()
	var look := _observer().lerp(site(_selected, _level) + Vector3.UP * 0.04, 0.24)
	if not _busy:
		_pose(Transform3D(_face, _root_at(_current)), 0.0, 0.0, -1.0, look)
		if _invited:
			_preview.hide()
		else:
			_water_ring(_preview, _preview_mat, site(_selected, _level), .157+.009*sin(_clock*2.62), .63)
		_reply.hide()
		return
	_preview.hide()
	var duration := BOB if _same else PREP + _flight + SETTLE
	if _age >= duration:
		_current = _target
		_face = _toward(_root_at(_current), _observer())
		_busy = false
		_reaction = "My turn. Where shall we go?"
		_sample()
		return
	var tap_mark := site(_target, _level)
	# His ring starts at his own contact. A responding splash has a
	# broader edge and can be followed with the music turned off.
	var age_here := -until_splash() if _answer else _age
	var span := (.51 if _same else .88) if _answer else (.80 if _same else 1.05)
	var ripple_age := clampf(age_here/span,.0,1.)
	if age_here<-.00001:
		_reply.hide()
	else:
		_water_ring(_reply, _reply_mat, tap_mark, lerpf(.027,.267 if _answer else .245,pow(ripple_age,.70)),
			(1.0-ripple_age)*(.78 if _answer else .46))
	if _same:
		var bob := sin(PI * clampf(_age / BOB, 0.0, 1.0))
		_pose(Transform3D(_face, _root_at(_current)), 0.5 * bob, 0.0, -1.0, tap_mark + Vector3.UP * 0.04)
		_reaction = "I dipped. He dipped!"
		return
	if _age < PREP:
		var t := clampf(_age / PREP, 0.0, 1.0)
		_face = _launch_face.slerp(_travel_face, smoothstep(0.0, 0.78, t))
		_pose(Transform3D(_face, _root_at(_current)), 0.5 * sin(PI * t), 0.0, -1.0, tap_mark + Vector3.UP * 0.05)
		_reaction = "Ready…"
	elif _age < PREP + _flight:
		var u := smoothstep(PREP, PREP + _flight, _age)
		_pose(Transform3D(_travel_face, _root_at(_current)), 0.0, u, -1.0, tap_mark + Vector3.UP * 0.04)
		_reaction = "Up we go!"
	else:
		var land_age := _age - PREP - _flight
		if land_age < 0.26:
			_pose(Transform3D(_travel_face, _root_at(_current)), 0.0, 1.0, land_age, look)
		else:
			var face := _travel_face.slerp(_toward(_root_at(_target), _observer()), smoothstep(0.26, SETTLE, land_age))
			_pose(Transform3D(face, _root_at(_target)), 0.0, 0.0, land_age, look)
		_reaction = "Plip. Right in the middle of my ring."

## Time is supplied by the caller. There are no autonomous timers or inputs.
func advance(delta: float) -> void:
	if not _active or not is_finite(delta) or delta < 0.0:
		return
	_clock = fposmod(_clock + delta, 4096.0)
	if _busy:
		_age += delta
	_sample()

## Restore the same frog and its original cup, ride and inspection bindings.
func finish() -> void:
	if _active and is_instance_valid(_frog) and not _saved.is_empty():
		_frog.transform = _saved.transform
		_frog.call("setup", _saved.landing, _saved.end)
		_frog.call("cup_pose", _saved.cup, bool(_saved.cup_visible))
		_frog.call("ride_pose", _saved.ride, float(_saved.ride_blend))
		_frog.call("inspect", _saved.inspect, float(_saved.inspect_amount))
		_frog.call("pose", 0.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
		_frog.visible = bool(_saved.visible)
	_active = false
	_busy = false
	_saved.clear()
	_reaction = ""
	if _preview != null:
		_preview.hide()
		_reply.hide()
	hide()
