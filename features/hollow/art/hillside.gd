extends Node3D
## A small orchard and discontinuous hedges below the north-facing flats.
## Positions are in the opening's world coordinates, on the far side of the
## lane. This node is mounted at the world origin with no scale or rotation.

const COPSE := preload("res://features/hollow/art/coppice.gd")
const FORMS := preload("res://features/hollow/art/forms.gd")
const BARK := preload("res://features/hollow/art/alder.gdshader")
const UP := Vector3.UP

# Spaces between groups keep the roofs, doors and the open lawn visible.
const ORCHARD := [
	Vector2(-34.0, 43.0), Vector2(-29.3, 47.8), Vector2(-24.9, 43.8),
	Vector2(-18.7, 49.3), Vector2(-14.4, 44.6),
	Vector2(-4.3, 46.7), Vector2(0.5, 50.1), Vector2(5.1, 44.4),
	Vector2(14.3, 48.6), Vector2(19.6, 44.1),
	Vector2(29.8, 48.7), Vector2(35.2, 43.6),
]
const HEDGES := [
	Vector2(-37.5, 40.0), Vector2(-26.2, 40.7), Vector2(-15.2, 41.7),
	Vector2(-5.3, 40.2), Vector2(6.4, 40.8), Vector2(17.4, 40.5),
	Vector2(28.2, 40.3),
]

var _built := false
var _rng := RandomNumberGenerator.new()


## Mount once after Terrain has entered the scene. Missing or unready height
## data leaves the node empty, so the caller can retry after terrain loads.
func build(terrain: Node) -> bool:
	if _built:
		return true
	if not is_instance_valid(terrain):
		return false
	var data: Object = terrain.get("data")
	if not is_instance_valid(data) or not data.has_method("get_height"):
		return false

	_rng.seed = 881114
	var slots: Array = []
	for zone in 2:
		var bands: Array = []
		for colour in 4:
			bands.append([])
		slots.append(bands)
	var wood := [FORMS.new(), FORMS.new()]
	var planted := 0

	for site: Vector2 in ORCHARD:
		var p := _ground(data, site)
		if not p.is_finite():
			continue
		var zone := 0 if site.x < 0.0 else 1
		var h := _rng.randf_range(3.7, 4.8)
		var turn := _rng.randf_range(0.0, TAU)
		var side := Vector3.RIGHT.rotated(UP, turn)
		var cross := UP.cross(side)
		var root := p - UP * 0.24
		var bend := p + side * 0.16 + UP * (h * 0.40)
		var fork := p + side * 0.09 + UP * (h * 0.56)
		var top := p - side * 0.13 + UP * (h * 0.84)
		var bark := Color("#906344")
		wood[zone].twig(PackedVector3Array([root, bend, fork, top]),
			PackedFloat32Array([0.24, 0.15, 0.115, 0.045]), bark, 7, 0.12, 0.26)
		# Low root flares enter the soil, rather than ending above the slope.
		for j in 3:
			var dir := side.rotated(UP, TAU * j / 3.0)
			wood[zone].twig(PackedVector3Array([
				p + dir * 0.51 - UP * 0.26,
				p + dir * 0.18 - UP * 0.01,
				p + UP * 0.25,
			]), PackedFloat32Array([0.045, 0.12, 0.12]), bark, 6, 0.09, 0.22)
		for j in 3:
			var end := top
			if j > 0:
				var reach := side * (0.91 if j == 1 else -0.84) + cross * 0.17
				end = p + reach + UP * (h * (0.67 if j == 1 else 0.72))
				var elbow := fork.lerp(end, 0.58) - UP * 0.13
				wood[zone].twig(PackedVector3Array([fork, elbow, end]),
					PackedFloat32Array([0.092, 0.065, 0.024]), bark, 6, 0.08, 0.22)
			var scale_ := _rng.randf_range(1.75, 2.12) if j else _rng.randf_range(1.86, 2.23)
			var tint := 1 if (planted + j) % 3 == 1 else 0
			var axes := Basis(UP, turn + j * 1.91).scaled_local(Vector3(scale_, scale_ * 0.84, scale_))
			slots[zone][tint].append(Transform3D(axes, end))
		planted += 1

	for start: Vector2 in HEDGES:
		for j in 3:
			var site := start + Vector2(j * 1.84, 0.38 * sin(j * 1.9 + start.x))
			var p := _ground(data, site)
			if not p.is_finite():
				continue
			var zone := 0 if site.x < 0.0 else 1
			var tint := 2 + int(posmod(j + roundi(start.x), 3) == 1)
			var height := _rng.randf_range(1.03, 1.42)
			var axes := Basis(UP, _rng.randf_range(-0.28, 0.28)).scaled_local(
				Vector3(_rng.randf_range(2.05, 2.42), height, 1.69))
			# The crown's lower half is partly buried for a continuous contact.
			slots[zone][tint].append(Transform3D(axes, p + UP * (height * 0.23)))
			planted += 1

	if planted == 0:
		return false
	var crown := COPSE.new().crown_mesh(true)
	var colours := [&"Middle", &"Light", &"ShrubDark", &"ShrubLight"]
	var paint: Array = []
	for label: StringName in colours:
		paint.append(COPSE.paint(label))
	var bark_mat := ShaderMaterial.new()
	bark_mat.shader = BARK
	for zone in 2:
		if not wood[zone].vertices.is_empty():
			var stems := MeshInstance3D.new()
			stems.name = "OrchardStems%d" % zone
			stems.mesh = wood[zone].mesh(bark_mat)
			add_child(stems)
		for tint in 4:
			var poses: Array = slots[zone][tint]
			if poses.is_empty():
				continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = crown
			batch.instance_count = poses.size()
			for i in poses.size():
				batch.set_instance_transform(i, poses[i])
			var leaves := MultiMeshInstance3D.new()
			leaves.name = "OrchardLeaves%d_%d" % [zone, tint]
			leaves.multimesh = batch
			leaves.material_override = paint[tint]
			if tint >= 2:
				leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(leaves)
	_built = true
	return true


func _ground(data: Object, site: Vector2) -> Vector3:
	var p := Vector3(site.x, 0.0, site.y)
	p.y = data.call("get_height", p)
	return p if p.is_finite() else Vector3(INF, INF, INF)
