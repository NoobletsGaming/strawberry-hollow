extends Node3D
## A floating nursery. Travel belongs to the caller. +Z is the bow, +Y is up.
## All returned frames are local to this node and follow the rocking hull.

const ART := preload("res://features/hollow/glen/blooms/raft_craft.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/raft_surface.gdshader")
const WAKE := preload("res://features/hollow/glen/blooms/raft_wake.gdshader")
const RIPPLE_TIME := 1.8

static var _hulls: Dictionary = {}
static var _pot_mesh: ArrayMesh
static var _wake_mesh: ArrayMesh
static var _ring_mesh: ArrayMesh
static var _surface_mat: ShaderMaterial

var _pots := 1
var _built := false
var _hull: Node3D
var _body: MeshInstance3D
var _pot_nodes: Array[MeshInstance3D] = []
var _wake: MeshInstance3D
var _ring: MeshInstance3D
var _wake_mat: ShaderMaterial
var _ring_mat: ShaderMaterial
var _water := Plane(Vector3.UP, 0.0)
var _sampled := false
var _current := Vector3.ZERO
var _time := 0.0
var _target := Vector3.BACK
var _look := Vector3.BACK
var _angle := Vector3.ZERO
var _angular_velocity := Vector3.ZERO
var _ripple_age := RIPPLE_TIME
var _ripple_strength := 0.0


static func _materials() -> void:
	if _surface_mat == null:
		_surface_mat = ShaderMaterial.new()
		_surface_mat.shader = SURFACE
	if _wake_mesh == null:
		_wake_mesh = ART.wake(false)
		_ring_mesh = ART.wake(true)


func _wake_material(tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WAKE
	mat.set_shader_parameter(&"tint", tint)
	return mat


## One pot uses a cupped leaf. Two pots use a lashed bundle of split reeds.
## Changing the count preserves the current water and motion sample.
func setup(pots: int) -> void:
	_pots = clampi(pots, 1, 2)
	_materials()
	if not _hulls.has(_pots):
		_hulls[_pots] = ART.hull(_pots, false)
	if _pot_mesh == null:
		_pot_mesh = ART.pot_mesh(0)
	if not _built:
		_hull = Node3D.new()
		_hull.name = "RockingHull"
		add_child(_hull)
		_body = MeshInstance3D.new()
		_body.name = "LeafOrReeds"
		_body.material_override = _surface_mat
		_hull.add_child(_body)
		for i in 2:
			var pot := MeshInstance3D.new()
			pot.name = "RemovablePot%d" % i
			pot.mesh = _pot_mesh
			pot.material_override = _surface_mat
			_hull.add_child(pot)
			_pot_nodes.append(pot)
		_wake_mat = _wake_material(Color("9bbfa5"))
		_ring_mat = _wake_material(Color("b6d2aa"))
		_wake = MeshInstance3D.new()
		_wake.name = "DisplacedWater"
		_wake.mesh = _wake_mesh
		_wake.material_override = _wake_mat
		_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_wake)
		_ring = MeshInstance3D.new()
		_ring.name = "ContactRipple"
		_ring.mesh = _ring_mesh
		_ring.material_override = _ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.visible = false
		add_child(_ring)
		_built = true
	_body.mesh = _hulls[_pots]
	for i in 2:
		_pot_nodes[i].visible = i < _pots
		if i < _pots:
			_pot_nodes[i].position = ART.mount(_pots, i).origin - Vector3.UP * 0.165
	if is_inside_tree():
		advance(0.0)


## Water and current are world-space. Target and look are local points, in
## the direction the boat is travelling. Time is the caller's absolute seconds.
func present(water: Plane, current: Vector3, time: float, target: Vector3, look: Vector3) -> void:
	if water.normal.is_finite() and water.normal.length_squared() > 0.0001 and is_finite(water.d):
		_water = Plane(water.normal.normalized(), water.d / water.normal.length())
		_sampled = true
	if current.is_finite():
		_current = current
	if is_finite(time):
		_time = fposmod(time, 4096.0)
	if target.is_finite():
		_target = target
	if look.is_finite():
		_look = look


## Contact and landing send a quiet ring across the surface. They never move
## the nursery or change its contents.
func respond(action: String) -> bool:
	if action != "touch" and action != "land":
		return false
	_ripple_age = 0.0
	_ripple_strength = 0.72 if action == "touch" else 1.0
	return true


func advance(delta: float) -> void:
	if not _built or not is_inside_tree() or not is_finite(delta) or delta < 0.0:
		return
	var current_local := global_basis.inverse() * _current
	var direction := _target.lerp(_look, 0.28)
	direction.y = 0.0
	var yaw := clampf(atan2(direction.x, direction.z), -0.14, 0.14) if direction.length_squared() > 0.0001 else 0.0
	var phase := _time * 1.24 + global_position.x * 0.39 + global_position.z * 0.27
	var wanted := Vector3(
		0.019 * sin(phase) + 0.014 * clampf(current_local.z, -1.0, 1.0),
		yaw,
		0.024 * sin(phase * 1.31 + 0.9) - 0.028 * clampf(current_local.x, -1.0, 1.0))
	# A damped spring follows the water. Small fixed substeps keep a slow frame
	# from throwing the pots sideways.
	var dt := minf(delta, 0.5)
	var steps := maxi(1, ceili(dt / 0.02))
	var h := dt / steps
	for i in steps:
		_angular_velocity += (wanted - _angle) * (22.0 * h)
		_angular_velocity *= exp(-4.8 * h)
		_angle += _angular_velocity * h
	_ripple_age = minf(RIPPLE_TIME, _ripple_age + delta)
	var normal := (global_basis.transposed() * _water.normal).normalized() if _sampled else Vector3.UP
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	var align := Basis(Quaternion(Vector3.UP, normal))
	var height := 0.0
	if _sampled:
		var distance := _water.normal.dot(global_position) - _water.d
		var surface_point := global_position - _water.normal * distance
		height = to_local(surface_point).y
	_hull.transform = Transform3D(align * Basis.from_euler(_angle), Vector3(0, height, 0))
	var water_origin := Vector3(0, height + 0.014, 0)
	_wake.transform = Transform3D(align, water_origin)
	_wake_mat.set_shader_parameter(&"phase", _time)
	_wake_mat.set_shader_parameter(&"opacity", clampf(0.68 + _current.length() * 0.20, 0.0, 1.0))
	var p := clampf(_ripple_age / RIPPLE_TIME, 0.0, 1.0)
	var spread := 1.0 + 0.58 * smoothstep(0.0, 1.0, p)
	_ring.visible = p < 1.0
	_ring.transform = Transform3D(align * Basis.from_scale(Vector3(spread, 1, spread)), water_origin + normal * 0.001)
	_ring_mat.set_shader_parameter(&"phase", _time)
	_ring_mat.set_shader_parameter(&"opacity", _ripple_strength * (1.0 - smoothstep(0.05, 1.0, p)))


func pot_count() -> int:
	return _pots

## Each pottery piece can be hidden during transfer. The raft owns it and
## keeps the same rocking frame as plant_mount().
func pot_node(index: int) -> MeshInstance3D:
	return _pot_nodes[index] if _built and index >= 0 and index < _pots else null


## The basis includes the half-size bed scale. Mount the living bed beneath
## this frame, and use its own setup/present/advance as usual.
func plant_mount(index: int) -> Transform3D:
	if not _built or index < 0 or index >= _pots:
		return Transform3D.IDENTITY
	return _hull.transform * ART.mount(_pots, index)


func rider_perch() -> Transform3D:
	return _hull.transform * ART.perch() if _built else Transform3D.IDENTITY


func finger_point() -> Vector3:
	if not _built:
		return Vector3.ZERO
	var mark := Vector3(0.44, 0.067, 0.48)
	if _pots == 1:
		var t := (0.48 + ART.HALF_LENGTH) / (2.0 * ART.HALF_LENGTH)
		mark = ART._leaf_pos(t, 0.83) + Vector3.UP * 0.006
	return _hull.transform * mark


## Camera coordinates are local to the raft, with a steady eye and a gently
## following aim. The caller can convert these to its own camera space.
func shot() -> Dictionary:
	var aim := _hull.transform * Vector3(0.0, 0.40, -0.08) if _built else Vector3(0, 0.4, 0)
	return {"eye": Vector3(1.62, 1.13, -1.34), "aim": aim, "fov": 43.0}
