extends Node3D
## A leaf parcel left by the dormouse. The owner controls visibility and
## inventory. All anchors are local to this node and remain valid before setup.

const ART := preload("res://features/hollow/glen/blooms/gift_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const HINGE := Vector3(-0.172, 0.046, -0.010)
const SEED_AT := Vector3(-0.034, 0.049, 0.028)
const PARCEL_AT := Vector3(0.098, 0.046, -0.080)
const MARKER_AT := Vector3(0.211, 0.010, -0.125)
const SHED_TIME := 1.35

var _built := false
var _code := "0000"
var _lines: Array[String] = []
var _show_seed := false
var _show_parcel := false
var _show_marker := true
var _target := 0.0
var _open := 0.0
var _kick := 0.0
var _kick_time := 0.0
var _clock := 0.0
var _shed_age := SHED_TIME
var _flap: Node3D
var _seed: Node3D
var _seed_mesh: MeshInstance3D
var _down: MeshInstance3D
var _parcel: MeshInstance3D
var _marker: MeshInstance3D
var _shed: MeshInstance3D


static func seed_pose() -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, -1.18), SEED_AT)


static func parcel_pose() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -0.23) * Basis(Vector3.BACK, 0.14), PARCEL_AT)


static func marker_pose() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, 0.42), MARKER_AT)


func setup() -> void:
	if _built:
		return
	_built = true
	_piece(self, "CurledLeafCradle", ART.cradle())
	_flap = Node3D.new()
	_flap.name = "LeafFold"
	_flap.position = HINGE
	add_child(_flap)
	_piece(_flap, "FoldedLeaf", ART.flap())
	_seed = Node3D.new()
	_seed.name = "LooseSeed"
	_seed.transform = seed_pose()
	add_child(_seed)
	_seed_mesh = _piece(_seed, "RibbedShell", ART.seed(_code))
	_down = _piece(_seed, "SoftDown", ART.down(_code))
	_down.position = Vector3(0.0, 0.024, 0.0)
	_parcel = _piece(self, "RemovableParcel", ART.parcel(_code, _lines))
	_parcel.transform = parcel_pose()
	_marker = _piece(self, "ChewedAcornCup", ART.marker())
	_marker.transform = marker_pose()
	_shed = _piece(self, "LooseDown", ART.down(_code))
	_refresh()
	advance(0.0, 12.0)


func present(code: String, seed_visible: bool, parcel_visible: bool, marker_visible := true) -> void:
	var line := code if BOOK.valid(code) else "0000"
	var changed := line != _code
	_code = line
	_show_seed = seed_visible
	_show_parcel = parcel_visible
	_show_marker = marker_visible
	if _built:
		if changed:
			_seed_mesh.mesh = ART.seed(_code)
			_down.mesh = ART.down(_code)
			_shed.mesh = _down.mesh
			_parcel.mesh = ART.parcel(_code, _lines)
		_refresh()


func preview_lines(lines: Array) -> void:
	## Optional, up to three known lines colour the parcel's grass threads.
	var valid: Array[String] = []
	for code in lines:
		if BOOK.valid(code):
			valid.append(code)
			if valid.size() == 3:
				break
	if valid == _lines:
		return
	_lines = valid
	if _built:
		_parcel.mesh = ART.parcel(_code, _lines)


func set_open(value: bool) -> void:
	var target := 1.0 if value else 0.0
	if target == _target:
		return
	_target = target
	if value:
		_kick = 1.0
		_kick_time = 0.0
		if _show_seed:
			_shed_age = -0.12


func respond(verb: String) -> void:
	match verb:
		"open":
			set_open(true)
		"close":
			set_open(false)
		"touch", "collect":
			_kick = 1.0 if verb == "touch" else 0.6
			_kick_time = 0.0
			if verb == "collect" and _show_seed:
				_shed_age = 0.0


func advance(delta: float, hour := 12.0) -> void:
	if not _built or not is_finite(delta) or delta < 0.0:
		return
	_clock = fmod(_clock + delta, 3600.0)
	_kick_time += delta
	_kick = move_toward(_kick, 0.0, delta * 1.65)
	_open = move_toward(_open, _target, delta * 2.2)
	_shed_age = minf(SHED_TIME, _shed_age + delta)
	var light_hour := hour if is_finite(hour) else 12.0
	var breeze := sin(_clock * 1.9 + light_hour * 0.15)
	_flap.rotation.z = 2.16 * smoothstep(0.0, 1.0, _open) \
		+ 0.16 * sin(_kick_time * 17.0) * _kick + 0.014 * breeze * _open
	_down.rotation.z = 0.07 * sin(_clock * 4.1) + 0.22 * sin(_kick_time * 14.0) * _kick
	_down.rotation.x = 0.05 * sin(_clock * 3.2 + 0.7)
	var floating := _shed_age >= 0.0 and _shed_age < SHED_TIME
	_shed.visible = floating
	if floating:
		var t := clampf(_shed_age / SHED_TIME, 0.0, 1.0)
		var drift := Vector3(0.058 * t + 0.012 * sin(t * TAU), 0.075 * t - 0.048 * t * t, 0.026 * t)
		var pose := seed_pose()
		_shed.position = pose * Vector3(0.0, 0.031, 0.0) + drift
		_shed.basis = pose.basis * Basis(Vector3.BACK, 1.5 * t)
		_shed.scale = Vector3.ONE * maxf(0.001, 0.35 * (1.0 - smoothstep(0.55, 1.0, t)))


func seed_anchor() -> Transform3D:
	return seed_pose()


func parcel_anchor() -> Transform3D:
	return parcel_pose()


func marker_anchor() -> Transform3D:
	return marker_pose()


func interaction_anchor() -> Vector3:
	return Vector3(0.0, 0.080, 0.025)


func camera_anchor() -> Transform3D:
	var eye := Vector3(0.55, 0.58, 0.73)
	return Transform3D(Basis.looking_at(Vector3(0.0, 0.065, 0.0) - eye, Vector3.UP), eye)


func _refresh() -> void:
	_seed.visible = _show_seed
	_parcel.visible = _show_parcel
	_marker.visible = _show_marker


func _piece(parent: Node3D, title: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	parent.add_child(node)
	return node
