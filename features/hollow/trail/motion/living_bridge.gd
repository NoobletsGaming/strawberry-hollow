extends Node3D
## Dress the two real apparatus. Keep the beam's top clear for contact and
## follow the live solver's cable, including the empty swing after release.

const HANDLE := preload("res://features/stations/core/chibi_swing_handle_visual.gd")
const LINKS := 28
const SIDES := 16

var _swing: ParkourRopeSwing
var _coil: Node3D
var _knot: Node3D
var _links: Array[MeshInstance3D] = []
var _buds: Array[Node3D] = []
var _materials := {}


func setup(beam: ParkourBalanceBeam, swing: ParkourRopeSwing) -> void:
	_branch(beam)
	_swing = swing
	# Use the existing cable, knot and true grip transforms when under load.
	var sap := _material("6b883b")
	var bark := _material("90552f")
	var rope := swing.get_node("Rope") as MeshInstance3D
	rope.material_override = sap
	var handle := swing.get_swing_handle_node()
	for child in handle.get_children():
		if child is MeshInstance3D:
			child.material_override = bark
	_decorate(handle)
	_coil = Node3D.new()
	_coil.position = swing.position
	add_child(_coil)
	_knot = Node3D.new()
	_coil.add_child(_knot)
	HANDLE.build(_knot, bark)
	_decorate(_knot)
	var tube := CylinderMesh.new()
	tube.radial_segments = 8
	tube.rings = 1
	tube.height = 1.0
	tube.top_radius = 0.032
	tube.bottom_radius = 0.032
	tube.material = sap
	for i in LINKS:
		var link := MeshInstance3D.new()
		link.mesh = tube
		_coil.add_child(link)
		_links.append(link)
	for i in 3:
		var bud := Node3D.new()
		add_child(bud)
		_pair(bud, 1.35 - 0.23*i)
		_buds.append(bud)
	for i in 5:
		var side := 1.0 if i % 2 else -1.0
		var twig := Node3D.new()
		twig.position = swing.position + Vector3((i-2)*0.139, -0.034, 0.075)
		twig.rotation.z = side * 0.46
		add_child(twig)
		_pair(twig, 1.83)
	unwind(0.0)


func knot_position() -> Vector3:
	return _knot.global_position


func unwind(progress: float) -> void:
	# First a little sideways tug, then gravity pulls the loose loops straight.
	var tug := sin(PI * smoothstep(0.0, 0.47, progress))
	var release := smoothstep(0.10, 0.98, progress * progress)
	var length := lerpf(0.65, _swing.rope_length, release)
	var radius := 0.188 * sqrt(1.0 - release * release)
	var previous := Vector3.ZERO
	for i in LINKS:
		var u := (i+1.0) / LINKS
		var angle := u * TAU * 2.0 + 0.7 * progress
		var point := Vector3(sin(angle), 0, cos(angle)) * radius * sin(PI * u)
		point += Vector3(-0.22 * tug, -length - 0.07 * tug, 0.12 * tug) * u
		var link := _links[i]
		var delta := point - previous
		link.position = previous.lerp(point, 0.5)
		link.quaternion = ShTwoBoneIK.quaternion_from_to(Vector3.UP, delta)
		link.scale.y = delta.length() + 0.012
		previous = point
	_knot.position = previous
	_coil.visible = progress < 1.0
	for i in _buds.size():
		_buds[i].position = _coil.position + _links[5+i*8].position


func _process(_delta: float) -> void:
	if not _swing.enabled or not is_visible_in_tree():
		return
	var points := _swing.get_rope_centerline_world(true)
	for i in _buds.size():
		var index := 2 + 3*i
		_buds[i].global_position = points[index]
		_buds[i].quaternion = ShTwoBoneIK.quaternion_from_to(Vector3.DOWN, points[index+1] - points[index])


func _material(hex: String) -> StandardMaterial3D:
	if not _materials.has(hex):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(hex)
		mat.roughness = 0.89
		_materials[hex] = mat
	return _materials[hex]


func _seed(parent: Node3D, p: Vector3, size: Vector3, color: String, turn := 0.0) -> void:
	var item := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 4
	item.mesh = mesh
	item.position = p
	item.scale = size
	item.rotation.z = turn
	item.material_override = _material(color)
	parent.add_child(item)


func _pair(parent: Node3D, size: float) -> void:
	for sign_x in [-1.0, 1.0]:
		var mid := Vector3(0.077 * sign_x, -0.047, 0.022) * size
		var turn: float = -sign_x * 0.57
		_seed(parent, mid, Vector3(0.196, 0.073, 0.040) * size,
			"9fbd4f" if sign_x > 0 else "67953b", turn)
		_seed(parent, mid + Vector3.BACK * 0.017 * size, Vector3(0.148, 0.008, 0.011) * size,
			"d6d773", turn)


func _decorate(handle: Node3D) -> void:
	_pair(handle, 0.82)
	for sign_x in [-1.0, 1.0]:
		_seed(handle, Vector3(sign_x * 0.15, 0, 0), Vector3(0.028, 0.065, 0.065), "e5a049")
		_seed(handle, Vector3(sign_x * 0.215, -0.17, 0.075), Vector3.ONE * 0.062, "c08a42")
	_seed(handle, Vector3(0, 0.038, 0.083), Vector3(0.072, 0.08, 0.05), "df734a")


func _branch(beam: ParkourBalanceBeam) -> void:
	# Shallow fluting and ochre growth lines taper into a worn strip of moss.
	# At the crown the procedural shell meets the beam's true 14 cm radius.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 64
	for i in rings+1:
		var f := float(i)/rings
		var z := lerpf(0.17, -beam.beam_length-0.17, f)
		var end := pow(absf(2.0*f - 1.0), 12.0)
		for j in SIDES:
			var a := TAU*j/SIDES
			var along := sin(f*17.0 + 6.0*a)
			var grain := cos(a*7.0 + 0.39*along)
			var normal := Vector3(sin(a), cos(a), 0)
			var moss := smoothstep(0.26, 0.84, normal.y + 0.14 * along)
			var radius := beam.beam_radius + (0.012 * grain + 0.025 * end) * (1.0 - moss)
			var dye := Color("673c28").lerp(Color("b47841"), 0.52 + 0.39 * grain + 0.09 * along)
			dye = dye.lerp(Color("758a39").lerp(Color("b8bc57"), 0.5 + 0.45 * along), moss)
			surface.set_normal(normal)
			surface.set_color(dye)
			surface.add_vertex(normal * radius + Vector3(0, 0, z))
			if i > 0:
				var a0 := (i-1)*SIDES + j
				var a1 := (i-1)*SIDES + (j+1)%SIDES
				for index in [a0, a0+SIDES, a1, a1, a0+SIDES, a1+SIDES]:
					surface.add_index(index)
	var wood := MeshInstance3D.new()
	wood.mesh = surface.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wood.material_override = mat
	beam.add_child(wood)
	for i in 8:
		var side := 1.0 if i % 2 else -1.0
		var site := Vector3(0.11*side, 0.012, -0.23 - i*0.72 + 0.102*sin(3.7*i))
		var shoot := Node3D.new()
		shoot.position = site
		shoot.rotation.z = side * 0.97
		beam.add_child(shoot)
		_pair(shoot, 0.61 + 0.2 * cos(1.73*i))
		_seed(beam, site, Vector3(0.105, 0.12, 0.205), "778537")
