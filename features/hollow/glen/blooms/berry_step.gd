extends Node3D
## A little telescoping seed tin lifts the separately mounted strawberry above
## the rail. The caller owns the plant, the bee, and whether the tin is raised.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const MAX_LIFT := 0.32
const RAIL_X := -0.72
const RAIL_TOP := 0.927

static var _assets: Dictionary = {}
var _built := false
var _target := 0.0
var _raise := 0.0
var _height := 0.0
var _sleeve: MeshInstance3D
var _lid: MeshInstance3D
var _rail: MeshInstance3D
var _base: MeshInstance3D

func setup() -> void:
	if _built:
		return
	_built = true
	if _assets.is_empty():
		_assets = {"base": _base_mesh(), "sleeve": _sleeve_mesh(),
			"lid": _lid_mesh(), "rail": _rail_mesh()}
	_base = _piece("SeedTinFoot", _assets.base)
	_sleeve = _piece("SlidingTinWall", _assets.sleeve)
	_lid = _piece("SeedTinLid", _assets.lid)
	_rail = _piece("BeeApproachRail", _assets.rail)
	_apply()

func present(raised: bool) -> void:
	_target = 1.0 if raised else 0.0

func advance(delta: float, _hour: float) -> void:
	if not _built or delta < 0.0:
		return
	_raise = move_toward(_raise, _target, delta * 1.8)
	_apply()

func lift() -> float:
	# Position the separate strawberry at (0, lift(), 0) in this node's space.
	return _height

func _apply() -> void:
	_height = MAX_LIFT * smoothstep(0.0, 1.0, _raise)
	_lid.position.y = _height
	# The nested wall grows from the foot to meet the lid. It remains hidden
	# while the sections are inside the foot.
	_sleeve.visible = _height > 0.025
	_sleeve.position.y = 0.022
	_sleeve.scale.y = maxf(0.001, (_height - 0.025) / (MAX_LIFT - 0.025))

func _piece(title: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	add_child(node)
	return node

static func _base_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	c.box(Vector3(0, 0.007, 0), Vector3(0.67, 0.042, 0.59), 0.019, Color("466b59"), CRAFT.ENAMEL)
	c.box(Vector3(0, 0.020, 0), Vector3(0.66, 0.014, 0.58), 0.006, Color("ae864c"), CRAFT.BRASS)
	for x: float in [-0.28, 0.28]:
		for z: float in [-0.24, 0.24]:
			c.oval(Vector3(x, 0.027, z), Vector3(0.021, 0.010, 0.021), Color("d8aa5b"), CRAFT.BRASS)
	return c.finish()

static func _sleeve_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	c.box(Vector3(0, 0.1475, 0), Vector3(0.54, 0.295, 0.47), 0.034, Color("598274"), CRAFT.ENAMEL)
	# Rolled seams on the sliding section catch the light as it rises.
	for y: float in [0.055, 0.230]:
		c.box(Vector3(0, y, 0), Vector3(0.547, 0.012, 0.478), 0.005, Color("b08b51"), CRAFT.BRASS)
	var face := Basis(Vector3.BACK, PI * 0.5)
	for z: float in [-0.125, 0.0, 0.125]:
		c.star(Vector3(-0.274, 0.145, z), 0.030 if z == 0.0 else 0.021,
			face, Color("d0aa65"), CRAFT.BRASS)
	return c.finish()

static func _lid_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	c.box(Vector3(0, -0.012, 0), Vector3(0.62, 0.038, 0.55), 0.018, Color("6f9784"), CRAFT.ENAMEL)
	c.box(Vector3(0, -0.026, 0), Vector3(0.62, 0.012, 0.55), 0.005, Color("b58a4d"), CRAFT.BRASS)
	# An inset oval of enamel and small seed impressions, mostly under the plant.
	c.loop(Vector3(0, 0.008, 0), Vector3.RIGHT * 0.247, Vector3.BACK * 0.212,
		0.0035, Color("ccaa65"), CRAFT.BRASS)
	for i in 8:
		var a := TAU * i / 8.0
		var p := Vector3(cos(a) * 0.220, 0.010, sin(a) * 0.187)
		c.oval(p, Vector3(0.013, 0.004, 0.008), Color("a4b66e"), CRAFT.ENAMEL,
			Basis(Vector3.UP, -a))
	return c.finish()

static func _rail_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	var timber := Color("8f623c")
	for z: float in [-0.56, 0.56]:
		c.box(Vector3(RAIL_X, 0.422, z), Vector3(0.091, 0.900, 0.096), 0.020, timber)
		c.box(Vector3(RAIL_X, 0.884, z), Vector3(0.134, 0.086, 0.136), 0.036, Color("a97849"))
		c.oval(Vector3(RAIL_X - 0.054, 0.81, z), Vector3(0.009, 0.019, 0.019),
			Color("c09a5b"), CRAFT.BRASS)
	for y: float in [0.365, 0.828]:
		c.box(Vector3(RAIL_X, y, 0), Vector3(0.068, 0.076, 1.16), 0.024,
			Color("a27345") if y > 0.6 else Color("785135"))
	return c.finish()
