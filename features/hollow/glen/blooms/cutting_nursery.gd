extends Node3D
## A wet bark nursery at the east landing. +Z is the working side.
## All marks and plant mounts are local to this node. The caller owns plants,
## planting and growth. The low solid follows the dish footprint in the map.

const ART := preload("res://features/hollow/glen/blooms/nursery_craft.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/nursery_surface.gdshader")
const WATER := preload("res://features/hollow/glen/blooms/nursery_water.gdshader")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SHAPE := preload("res://features/hollow/glen/land/nursery_shape.gd")
const RIPPLE_TIME := 1.5

static var _meshes: Dictionary = {}
static var _surface: ShaderMaterial

var _built := false
var _roots: Array[MeshInstance3D] = []
var _occupied: Array[bool] = [false, false, false]
var _growth: Array[float] = [0.0, 0.0, 0.0]
var _water: ShaderMaterial
var _ripple_age := RIPPLE_TIME


## Route-local frame. Use this if the nursery is a child of the route root.
static func route_frame() -> Transform3D:
	var p := SHAPE.centre(MAP.PLOTS[0])
	return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(p.x, MAP.floor_y(p) + 0.006, p.y))


static func _bake() -> void:
	if _surface != null:
		return
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE
	_meshes["body"] = ART.body()
	_meshes["water"] = ART.water()
	for i in 3:
		_meshes["thumb%d" % i] = ART.thumb(i)
		_meshes["roots%d" % i] = ART.roots(i)


func _piece(label: String, mesh: ArrayMesh, material: ShaderMaterial, at := Vector3.ZERO) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = mesh
	piece.material_override = material
	piece.position = at
	add_child(piece)
	return piece

func _solid() -> void:
	var body := StaticBody3D.new()
	body.name = "BarkFoot"
	body.collision_layer = 1
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = SHAPE.collider_points()
	collider.shape = hull
	body.add_child(collider)
	add_child(body)


## Safe before or after mounting, and safe to call more than once.
func setup() -> void:
	if _built:
		return
	_bake()
	_piece("BarkAndHoops", _meshes["body"], _surface)
	_water = ShaderMaterial.new()
	_water.shader = WATER
	_water.set_shader_parameter(&"ripple_age", RIPPLE_TIME)
	var water := _piece("Water", _meshes["water"], _water)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		_piece("Thumb%d" % i, _meshes["thumb%d" % i], _surface)
		var root := _piece("Roots%d" % i, _meshes["roots%d" % i], _surface, ART.centre(i))
		_roots.append(root)
		_pose_root(i)
	_solid()
	_built = true


func _pose_root(index: int) -> void:
	if index >= _roots.size():
		return
	var root := _roots[index]
	var g := _growth[index]
	root.visible = _occupied[index]
	root.scale = Vector3(0.38 + 0.62 * g, 0.36 + 0.64 * g, 0.38 + 0.62 * g)


## The visible roots follow the supplied growth, including on load. Plant
## animation and maturity are supplied separately by the owning simulation.
func present(index: int, occupied: bool, growth: float) -> bool:
	if index < 0 or index >= 3 or not is_finite(growth):
		return false
	_occupied[index] = occupied
	_growth[index] = clampf(growth, 0.0, 1.0)
	_pose_root(index)
	return true


## Touching a thumbprint sends a small ring through the dish.
func ripple(index: int) -> bool:
	if index < 0 or index >= 3:
		return false
	var c := ART.centre(index)
	_ripple_age = 0.0
	if _water != null:
		_water.set_shader_parameter(&"ripple_center", Vector2(c.x, c.z))
		_water.set_shader_parameter(&"ripple_age", 0.0)
	return true


func advance(delta: float, _hour: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	_ripple_age = minf(RIPPLE_TIME, _ripple_age + delta)
	if _water != null:
		_water.set_shader_parameter(&"ripple_age", _ripple_age)


## Mount an existing living bed at this frame, with the included small scale.
func plant_mount(index: int) -> Transform3D:
	if index < 0 or index >= 3:
		return Transform3D.IDENTITY
	return Transform3D(Basis.from_scale(Vector3.ONE * ART.PLANT_SCALE), ART.centre(index))


## A finger target on the soft rim of the thumbprint, in nursery space.
func contact_point(index: int) -> Vector3:
	if index < 0 or index >= 3:
		return Vector3.INF
	return ART.centre(index) + Vector3(0.065, 0.018, 0.018)


## +Z of the returned frame points toward the nursery for a walking actor.
func approach_frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.006, 0.94))


## Local camera marks. Index -1 gives the whole dish, 0..2 a thumbprint.
func shot(index := -1) -> Dictionary:
	if index < 0 or index >= 3:
		return {"eye": Vector3(1.40, 1.06, 1.80), "aim": Vector3(0, 0.25, -0.04), "fov": 42.0}
	var c := ART.centre(index)
	return {"eye": c + Vector3(0.73, 0.58, 0.89), "aim": c + Vector3.UP * 0.09, "fov": 40.0}
