extends Node3D
## Small suspended beads. Place beside the leafbed in the same local space.
## Each site is an underside contact, and gravity remains local -Y.

const OPTICS := preload("res://features/hollow/immersion/lantern/pearl_optics.gdshader")
const COUNT := 3
const SIDES := 16
const STEPS := 6
const BULB_Y := -1.31

# A cap inside the leaf, a narrow wet neck, then the round suspended bulb.
# The adjoining Beziers share their tangent direction at each join.
const PROFILE := [
	[Vector2(0.0, 0.06), Vector2(0.18, 0.06), Vector2(0.34, 0.02), Vector2(0.30, -0.16)],
	[Vector2(0.30, -0.16), Vector2(0.28, -0.33), Vector2(0.60, -0.48), Vector2(0.83, -0.80)],
	[Vector2(0.83, -0.80), Vector2(0.95, -0.97), Vector2(1.0, -1.10), Vector2(1.0, BULB_Y)],
	[Vector2(1.0, BULB_Y), Vector2(1.0, -1.85), Vector2(0.58, -2.31), Vector2(0.0, -2.31)],
]

static var _shape: ArrayMesh
static var _material: ShaderMaterial
var _view: MultiMeshInstance3D
var _seed := 0
var _sizes := PackedFloat32Array()
var _onset := PackedFloat32Array()
var _full := PackedFloat32Array()
var _stretch := PackedVector3Array()
var _centres := PackedVector3Array()

## A seed changes only the stable sizes and wetness thresholds. Geometry and
## the optics material are shared even between separately seeded leafbeds.
func setup(seed: int = 0) -> void:
	if _view != null and seed == _seed:
		return
	if _shape == null:
		_shape = _make_shape()
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = OPTICS
	if _view == null:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = _shape
		batch.instance_count = COUNT
		batch.visible_instance_count = 0
		_view = MultiMeshInstance3D.new()
		_view.name = "DewBeads"
		_view.multimesh = batch
		_view.material_override = _material
		_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_view.visible = false
		add_child(_view)
	_seed = seed
	_sizes = PackedFloat32Array()
	_onset = PackedFloat32Array()
	_full = PackedFloat32Array()
	_stretch = PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in COUNT:
		var low: float = [0.036, 0.029, 0.023][i]
		var high: float = [0.046, 0.038, 0.031][i]
		_sizes.append(lerpf(low, high, rng.randf()))
		_onset.append([0.025, 0.12, 0.23][i] + 0.025*rng.randf())
		_full.append([0.49, 0.71, 0.90][i] + 0.035*rng.randf())
		var broad := lerpf(0.97, 1.035, rng.randf())
		_stretch.append(Vector3(broad, lerpf(0.96, 1.07, rng.randf()), 1.0/broad))
	_centres = PackedVector3Array()
	_view.multimesh.visible_instance_count = 0
	_view.visible = false

## Weather controls growth. The clock is deliberately not an autonomous
## schedule, so a dry leaf stays dry and a bead never pulses or flashes.
func pose(_seconds: float, drops: PackedVector3Array, wet: float, sky: float,
		light_at: Vector3 = Vector3.INF, glow: float = 0.0, swell: float = -1.) -> void:
	if _view == null:
		setup()
	var water := clampf(wet, 0.0, 1.0) if is_finite(wet) else 0.0
	var daylight := clampf(sky, 0.0, 1.0) if is_finite(sky) else 0.0
	var lamp := clampf(glow, 0.0, 1.0) if is_finite(glow) and light_at.is_finite() else 0.0
	_view.set_instance_shader_parameter(&"daylight", daylight)
	_centres = PackedVector3Array()
	var live := 0
	var bounds := AABB()
	for i in mini(COUNT, drops.size()):
		var anchor := drops[i]
		if not anchor.is_finite():
			continue
		var growth := smoothstep(_onset[i], _full[i], water)
		if growth <= 0.0001:
			continue
		var scale := _stretch[i] * (_sizes[i]*sqrt(growth))
		# The front bead gathers a cast-off droplet through its neck. The
		# centre follows its changing weight, but the stem stays attached.
		if i==0 and swell>=0. and swell<2.75:
			var load_in:=smoothstep(.0,.18,swell)*(1.-smoothstep(.42,2.75,swell))
			var bob:=1.+.19*sin(swell*17.)*exp(-swell*3.7)
			var broad:=1./sqrt(bob)
			scale*=Vector3(broad,bob,broad)*(1.+.34*load_in)
		var centre := anchor + Vector3.UP*(BULB_Y*scale.y)
		_centres.append(centre)
		_view.multimesh.set_instance_transform(live, Transform3D(Basis.from_scale(scale), anchor))
		# The shader receives a direction in the bead's unscaled mesh space.
		var dir := Vector3.UP
		var power := 0.0
		if lamp > 0.0:
			var toward := light_at - centre
			var distance2 := toward.length_squared()
			if is_finite(distance2):
				if distance2 > 0.00000001:
					var d := toward.normalized()
					dir = (d / scale).normalized()
				power = lamp*exp(-24.0*distance2)
		var data := Color(0.5 + 0.5*dir.x, 0.5 + 0.5*dir.y, 0.5 + 0.5*dir.z, power)
		_view.multimesh.set_instance_custom_data(live, data)
		# Include the neck, bulb and a small margin in the local culling bounds.
		var extent := maxf(scale.x, maxf(scale.y, scale.z))*2.4
		var box := AABB(anchor - Vector3.ONE*extent, Vector3.ONE*(2.0*extent))
		bounds = box if live == 0 else bounds.merge(box)
		live += 1
	_view.multimesh.visible_instance_count = live
	_view.visible = live > 0
	if live > 0:
		_view.custom_aabb = bounds

## Bulb centres in the same local space as the supplied contact points.
func centers() -> PackedVector3Array:
	return _centres.duplicate()

func _bezier(segment: int, t: float) -> Vector2:
	var p: Array = PROFILE[segment]
	var s := 1.0 - t
	var a: Vector2 = p[0]
	var b: Vector2 = p[1]
	var c: Vector2 = p[2]
	var d: Vector2 = p[3]
	return a*s*s*s + b*3.0*s*s*t + c*3.0*s*t*t + d*t*t*t

func _slope(segment: int, t: float) -> Vector2:
	var p: Array = PROFILE[segment]
	var s := 1.0 - t
	var a: Vector2 = p[0]
	var b: Vector2 = p[1]
	var c: Vector2 = p[2]
	var d: Vector2 = p[3]
	return (b - a)*3.0*s*s + (c - b)*6.0*s*t + (d - c)*3.0*t*t

## The mesh is a closed, smooth surface of revolution. Six samples per curve
## keep the neck round even in a close view, at 768 triangles per bead.
func _make_shape() -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var rings := PROFILE.size()*STEPS
	for row in rings + 1:
		var at := float(row)/float(STEPS)
		var segment := mini(floori(at), PROFILE.size() - 1)
		var t := at - float(segment)
		var p := _bezier(segment, t)
		var d := _slope(segment, t)
		for col in SIDES + 1:
			var a := TAU*float(col)/float(SIDES)
			var radial := Vector3(cos(a), 0.0, sin(a))
			points.append(radial*p.x + Vector3.UP*p.y)
			normals.append((radial*(-d.y) + Vector3.UP*d.x).normalized())
	for row in rings:
		for col in SIDES:
			var a := row*(SIDES + 1) + col
			var b := a + SIDES + 1
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
