extends Node3D
## A soft, repaired toy. The stitched patch echoes a small marking on the
## living dormouse without identifying the two as the same creature.

const SHAPES := preload("res://features/act_opening/ride_shapes.gd")
const FUR := Color("b97449")
const CREAM := Color("e6bd88")
const PATCH := Color("bd8057")
const THREAD := Color("f1d5a4")
const NOSE := Color("654536")

const VELVET := """shader_type spatial;
varying vec3 cloth;
uniform vec3 dye : source_color;
void vertex() { cloth = VERTEX; }
void fragment() {
	vec3 q = cloth * vec3(173.0, 211.0, 187.0);
	float nap = sin(q.x + sin(q.z)) * cos(q.y + q.z * 0.37);
	float fine = 1.0 - smoothstep(0.015, 0.075, length(fwidth(cloth)));
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = dye * (0.97 + nap * 0.026 * fine) + dye * rim * 0.045;
	ROUGHNESS = 0.94;
	SPECULAR = 0.18;
}"""
static var _velvet: Shader
static var _fabrics: Dictionary = {}
static var _round: SphereMesh

static func _fabric(dye: Color) -> ShaderMaterial:
	if not _velvet:
		_velvet = Shader.new()
		_velvet.code = VELVET
	if not _fabrics.has(dye):
		var material := ShaderMaterial.new()
		material.shader = _velvet
		material.set_shader_parameter("dye", dye)
		_fabrics[dye] = material
	return _fabrics[dye]

func _oval(at: Vector3, size: Vector3, dye: Color) -> void:
	if not _round:
		_round = SphereMesh.new()
		_round.radial_segments = 28
		_round.rings = 14
	var part := MeshInstance3D.new()
	part.mesh = _round
	part.material_override = _fabric(dye)
	add_child(part)
	part.position = at
	part.scale = size

func _ready() -> void:
	_oval(Vector3(0, 0.095, 0), Vector3(0.25, 0.17, 0.32), FUR)
	_oval(Vector3(0, 0.12, -0.105), Vector3(0.20, 0.15, 0.19), FUR)
	_oval(Vector3(0, 0.083, -0.185), Vector3(0.12, 0.075, 0.09), CREAM)
	_oval(Vector3(0, 0.09, -0.224), Vector3(0.044, 0.035, 0.035), NOSE)
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(side * 0.077, 0.19, -0.096), Vector3(0.087, 0.095, 0.041), FUR)
		_oval(Vector3(side * 0.078, 0.19, -0.12), Vector3(0.056, 0.065, 0.016), PATCH)
		_oval(Vector3(side * 0.068, 0.137, -0.17), Vector3(0.025, 0.031, 0.021), Color("39271e"))
		_oval(Vector3(side * 0.098, 0.044, -0.04), Vector3(0.058, 0.045, 0.10), CREAM)
		# A thread highlight on each embroidered eye, and the little front paws.
		_oval(Vector3(side * 0.071, 0.145, -0.178), Vector3(0.008, 0.008, 0.008), THREAD)
		_oval(Vector3(side * 0.061, 0.049, -0.149), Vector3(0.043, 0.038, 0.062), CREAM)
		for toe in 2:
			var x := side * (0.085 + toe * 0.011)
			SHAPES.rod(self, Vector3(x, 0.052, -0.083), Vector3(x, 0.052, -0.093), 0.0016, PATCH)
		# Sew the cream muzzle to the body.
		for stitch in 3:
			var x := side * (0.016 + stitch * 0.012)
			SHAPES.rod(self, Vector3(x, 0.070 - stitch * 0.001, -0.219 + stitch * 0.004),
				Vector3(x + side * 0.004, 0.075 - stitch * 0.001, -0.217 + stitch * 0.004), 0.0015, PATCH)
	# Curled cloth tail and the one patch Mum repaired.
	for i in 12:
		var a := float(i) / 12.0 * PI * 1.45
		var b := float(i + 1) / 12.0 * PI * 1.45
		var p := Vector3(0.07 + 0.10 * sin(a), 0.054, 0.12 + 0.10 * (1.0 - cos(a)))
		var q := Vector3(0.07 + 0.10 * sin(b), 0.054, 0.12 + 0.10 * (1.0 - cos(b)))
		SHAPES.rod(self, p, q, 0.023 - 0.010 * float(i) / 12.0, FUR)
	_oval(Vector3(0.115, 0.137, 0.025), Vector3(0.025, 0.065, 0.079), PATCH)
	for i in 5:
		var z := -0.005 + i * 0.015
		SHAPES.rod(self, Vector3(0.128, 0.139, z), Vector3(0.128, 0.151, z + 0.006),
			0.0025, THREAD)
