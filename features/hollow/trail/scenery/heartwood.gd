extends Node3D
## The original Life Oak assembly, with a low fan of roots growing out to
## meet this particular bank. The gathering place in front stays open.

const TREE := preload("res://features/world_editor/placement_assets/life_oak_tree/life_oak_tree.tscn")
const BARK := preload("res://assets/environment/woodland/life_oak/textures/T_LifeOakBarkNear_BaseColor.png")
const NORMAL := preload("res://assets/environment/woodland/life_oak/textures/T_LifeOakBarkNear_NormalGL.png")
const RIBS := 12
const SEEDS := 44
var _wood := SurfaceTool.new()
var _vertices := 0
var _pollen := MultiMesh.new()
var _time := 0.0

func grow() -> void:
	var tree := TREE.instantiate() as Node3D
	tree.name = "TreeOfLife"
	tree.position = Vector3(0, 2.20, -41.23)
	tree.scale = Vector3.ONE * 1.40
	add_child(tree)
	# The giant trunk reads from a distance. At boot height a tighter bark
	# repeat gives its grooves the scale of the roots and hanging pods.
	for item in tree.find_children("*", "MeshInstance3D", true, false):
		var trunk := item as MeshInstance3D
		var old := trunk.mesh.surface_get_material(0) as StandardMaterial3D
		if old and "Bark" in old.resource_name:
			var near_bark := old.duplicate() as StandardMaterial3D
			near_bark.uv1_scale = Vector3(2.71, 2.23, 1)
			near_bark.albedo_color = Color("d3b296")
			trunk.set_surface_override_material(0, near_bark)
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		_root([Vector3(side * 1.48, 6.34, -39.36), Vector3(side * 2.6, 4.62, -37.96),
			Vector3(side * 3.38, 3.32, -37.45), Vector3(side * 4.88, 2.62, -36.93),
			Vector3(side * 5.59, 2.05, -36.48)], 1.11)
		_root([Vector3(side * 2.70, 4.30, -38.38), Vector3(side * 2.33, 3.58, -37.33),
			Vector3(side * 1.51, 2.92, -36.88), Vector3(side * 0.34, 2.14, -36.57)], 0.54)
		_root([Vector3(side * 4.9, 2.42, -37.52), Vector3(side * 5.38, 2.39, -36.52),
			Vector3(side * 5.67, 2.16, -34.50), Vector3(side * 6.04, 0.21, -32.54)], 0.78)
		_root([Vector3(side * 2.11, 6.14, -38.62), Vector3(side * 3.66, 5.93, -36.82),
			Vector3(side * 4.62, 6.50, -35.22), Vector3(side * 6.40, 7.50, -34.2)], 0.58)
		_honey(side)
	var coat := StandardMaterial3D.new()
	coat.albedo_texture = BARK
	coat.normal_enabled = true
	coat.normal_texture = NORMAL
	coat.normal_scale = 0.69
	coat.cull_mode = BaseMaterial3D.CULL_DISABLED
	coat.roughness = 0.92
	_wood.set_material(coat)
	_wood.generate_normals()
	_wood.generate_tangents()
	var flare := MeshInstance3D.new()
	flare.name = "RootFan"
	flare.mesh = _wood.commit()
	add_child(flare)
	_wood.clear()
	_seeds()
	_lamp(Vector3(-1.48, 4.71, -33.78), Color("ffd793"), 2.62, 6.80)
	_lamp(Vector3(2.90, 4.82, -35.56), Color("ffb35f"), 2.04, 4.23)
	_lamp(Vector3(0.76, 4.09, -27.77), Color("ffecbc"), 1.02, 4.26)
	_lamp(Vector3(-1.28, 3.52, -17.68), Color("c8eefc"), 0.84, 3.73)
	_lamp(Vector3(-0.52, 3.76, -6.33), Color("ffe7ad"), 1.04, 4.63)

func _root(points: Array[Vector3], thick: float) -> void:
	# Carry the previous cross-section around the bend to avoid a twist.
	var crosswise := Vector3.RIGHT
	var steps := 6 * (points.size() - 1)
	var start := _vertices
	for i in steps + 1:
		var index := mini(floori(i / 6.0), points.size() - 2)
		var t := i / 6.0 - index
		var a := points[index]
		var b := points[index + 1]
		var before := points[maxi(0, index - 1)]
		var after := points[mini(points.size() - 1, index + 2)]
		var p := a.cubic_interpolate(b, before, after, t)
		var tangent := (a.cubic_interpolate(b, before, after, t + 0.001) - p).normalized()
		var up := tangent.cross(crosswise).normalized()
		crosswise = up.cross(tangent)
		var fraction := float(i) / float(steps)
		for j in RIBS + 1:
			var u := float(j) / float(RIBS)
			var angle := u * TAU
			var section := 1.0 + 0.12 * cos(angle * 5.0 + fraction * 3.4)
			var axis := crosswise * cos(angle) + up * sin(angle)
			_wood.set_uv(Vector2(u * 2.0, fraction * 3.0))
			_wood.add_vertex(p + axis * thick * section * (1.0 - 0.88 * fraction))
			_vertices += 1
			if i > 0 and j > 0:
				var k := start + i * (RIBS + 1) + j
				var prev := k - RIBS - 1
				for v: int in [prev - 1, k - 1, prev, prev, k - 1, k]:
					_wood.add_index(v)

func _honey(side: float) -> void:
	# The little pricks of light under the limbs are visible through the
	# arch before the player can see the entire trunk.
	var seed := SphereMesh.new()
	seed.radial_segments = 12
	seed.rings = 7
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ffe09a")
	glow.emission_enabled = true
	glow.emission = Color("ffbb43")
	glow.emission_energy_multiplier = 1.35
	seed.material = glow
	for i in 5:
		var t := i * 0.25
		var at := Vector3(side * (3.31 + 1.62 * t), 5.94 + 0.65 * t, -37.23 + 2.19 * t)
		var drop := at - Vector3.UP * (0.74 + 0.33 * sin(i * 2.41 + side))
		_root([at, at.lerp(drop, 0.73) + Vector3.RIGHT * 0.034, drop], 0.018)
		var bead := MeshInstance3D.new()
		bead.mesh = seed
		bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bead.position = drop - Vector3.UP * 0.09
		bead.scale = Vector3(0.153, 0.247, 0.153) * (0.9 + 0.16 * cos(i))
		add_child(bead)

func _lamp(at: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.light_specular = 0.22
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.61
	add_child(lamp)

func _seeds() -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 3
	var honey := StandardMaterial3D.new()
	honey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	honey.albedo_color = Color("ffeaa1")
	mesh.material = honey
	_pollen.transform_format = MultiMesh.TRANSFORM_3D
	_pollen.mesh = mesh
	_pollen.instance_count = SEEDS
	var motes := MultiMeshInstance3D.new()
	motes.name = "DriftingPollen"
	motes.multimesh = _pollen
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)

func advance(delta: float) -> void:
	_time += delta
	for i in SEEDS:
		var phase := i * 7.16 + _time * 0.64
		var p := Vector3(3.47 * sin(i * 2.41), 4.46 + 1.52 * sin(i * 4.2), -35.43 + 2.15 * cos(i * 2.3))
		p += Vector3(0.48 * cos(phase), 0.56 * sin(phase * 1.37), 0.25 * cos(phase * 0.47))
		var size := Vector3.ONE * (0.017 + 0.012 * sin(phase * 2.37))
		_pollen.set_instance_transform(i, Transform3D(Basis.from_scale(size), p))
