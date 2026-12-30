extends RefCounted
## The broken edge of the slide, in BankSlope metres. A single shared opaque
## mesh fits the slant. Keep the sliding lane, the root and the sigil clear.
const DOWNHILL := Vector3(0.9486833,-0.3162278,0.)
const UPHILL_NORMAL := Vector3(0.3162278,0.9486833,0.)
const NAP := preload("res://features/hollow/bank/leaf_mould.gdshader")
const POCKETS := [
	Vector2(-5.27,-.69), Vector2(-4.86,-.42), Vector2(-4.57,-.56),
	Vector2(-4.29,.64), Vector2(-4.05,.59), Vector2(-3.87,-.60),
	Vector2(-3.43,-.48), Vector2(-3.32,-.57), Vector2(-3.03,.72),
	Vector2(-2.63,.58), Vector2(-2.26,-.62), Vector2(-2.06,-.48),
	Vector2(-1.80,-.65), Vector2(-1.58,.67), Vector2(-1.37,.57),
]
static var _cache: ArrayMesh
var _random := RandomNumberGenerator.new()
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _shades := PackedColorArray()
var _faces := PackedInt32Array()
var _moss := false

func _site(ground: Callable, x: float, z: float) -> Vector3:
	return Vector3(x, float(ground.call(x,z)), z)

func _vertex(p: Vector3, n: Vector3, tint: Color, nap := .44) -> void:
	_points.append(p)
	_normals.append(n.normalized())
	_shades.append(Color(tint.r,tint.g,tint.b,nap if _moss else 0.))

func _triangle(i: int, j: int, k: int) -> void:
	_faces.append(i)
	_faces.append(j)
	_faces.append(k)

func _dome(at: Vector3, span: float, moss: bool) -> void:
	_moss = moss
	var n := 9 if moss else 6
	var angle := _random.randf()*TAU
	var long := DOWNHILL.rotated(UPHILL_NORMAL, angle)
	var short := long.cross(UPHILL_NORMAL)
	var rise := span * _random.randf_range(.26, .46) * (.75 if moss else 1.)
	var side := span * _random.randf_range(.47,.83)
	var tint := Color(.054,.086,.014).lerp(Color(.213,.241,.046),_random.randf()) if moss \
		else Color(.096,.052,.025).lerp(Color(.347,.223,.124),_random.randf())
	var start := _points.size()
	_vertex(at+UPHILL_NORMAL*rise,UPHILL_NORMAL,tint*1.19,.74)
	var ring := PackedInt32Array()
	for j in n:
		var a := TAU * float(j)/float(n)
		var r := _random.randf_range(.79,1.12)
		var v := (long*span*cos(a)+short*side*sin(a))*r
		var outward := (long*cos(a)*side+short*sin(a)*span).normalized()
		var h := _random.randf_range(.40,.77)
		ring.append(_points.size())
		_vertex(at + v*.72 + UPHILL_NORMAL*rise*h,UPHILL_NORMAL+outward*.59,tint*(.58+h*.49))
		_vertex(at + v - UPHILL_NORMAL*rise*.18,outward+UPHILL_NORMAL*.28,tint*.45,.16)
		if moss:
			# Fan out of the rim in twos and threes. The bases are below
			# the slope even when the painted ground rolls into shadow.
			var count := _random.randi_range(2,4)
			for blade in count:
				var aim := outward.rotated(UPHILL_NORMAL,_random.randf_range(-.86,.86))
				var across := aim.cross(UPHILL_NORMAL)
				var length := span*_random.randf_range(.20,.54)
				var base := at+v*_random.randf_range(.73,1.02)-UPHILL_NORMAL*.002
				var pivot := base+(aim*.26+UPHILL_NORMAL*.71)*length
				var foot := _points.size()
				var half := across*(length*.09)
				var sky := (UPHILL_NORMAL*.64-aim).normalized()
				_vertex(base,sky,tint*.38)
				_vertex(pivot-half,sky-across*.46,tint*.76)
				_vertex(pivot+half,sky+across*.46,tint*1.18)
				_vertex(base+(aim*.69+UPHILL_NORMAL)*length,UPHILL_NORMAL,tint*1.41,1.)
				_triangle(foot,foot+1,foot+2)
				_triangle(foot+1,foot+3,foot+2)
			# One folded tip rooted on each inner rim, with the same
			# vertex as its cushion. Do not resample later plant sites.
			var anchor := ring[j]
			var edge := outward.cross(UPHILL_NORMAL)
			var mid := _points[anchor] + span * (UPHILL_NORMAL * (.08+.15*h) - outward * .044)
			var tip := mid + span * (UPHILL_NORMAL*(.071+.054*r)+edge*.12-outward*.15)
			var k := _points.size()
			_vertex(mid-edge*span*.046,UPHILL_NORMAL+outward*.7-edge*.64,tint*1.08,.64)
			_vertex(mid+edge*span*.052,UPHILL_NORMAL+outward*.7+edge*.64,tint*1.23,.8)
			_vertex(tip,UPHILL_NORMAL+edge*.45,tint*1.4,1.)
			_triangle(anchor,k,k+1)
			_triangle(k,k+2,k+1)
	for j in n:
		var i := ring[j]
		var k := ring[(j+1)%n]
		_triangle(start,i,k)
		_triangle(i,i+1,k)
		_triangle(k,i+1,k+1)

func _build(ground: Callable) -> ArrayMesh:
	_random.seed = 762103
	for pocket: Vector2 in POCKETS:
		for k in _random.randi_range(4,8):
			var x := pocket.x + _random.randf_range(-.146,.146)
			var z := pocket.y + signf(pocket.y)*_random.randf_range(-.045,.081)
			_dome(_site(ground,x,z),_random.randf_range(.032,.095),true)
		# Loose stone fragments sit closer to the worn centre than the moss.
		for k in _random.randi_range(6,13):
			var x := pocket.x + _random.randf_range(-.19,.21)
			var z := signf(pocket.y)*maxf(.226,absf(pocket.y)-_random.randf_range(.064,.31))
			_dome(_site(ground,x,z),_random.randf_range(.006,.027),false)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _shades
	data[Mesh.ARRAY_INDEX] = _faces
	var appearance := ShaderMaterial.new()
	appearance.shader = NAP
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	result.surface_set_material(0,appearance)
	return result

static func dress(garden: Node3D, ground: Callable) -> void:
	if garden.has_node("LeafMould"):
		return
	if not _cache:
		_cache = new()._build(ground)
	var margin := MeshInstance3D.new()
	margin.name = "LeafMould"
	margin.mesh = _cache
	garden.add_child(margin)
