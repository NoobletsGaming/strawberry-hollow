extends Node3D
## Two honeysuckle toggles operate one stone. A vine stays tied to each
## side of the tongue, even when the far edge is beyond Chibi's reach.
const S := preload("res://features/hollow/glen/land/sculpt.gd")
const R := preload("res://features/hollow/glen/rain/runnels.gd")
const TWINE := Color("cb9d54")
const BARK := Color("824222")
const HEART := Color("bf733d")
const PEACH := Color("ec9d64")
const LEAF := Color("8d9f49")
const KNOT := Color("98432f")
const STEP := Vector3(1.10,.14,.35)
var _fixed: MeshInstance3D
var _toggles: Array[MeshInstance3D] = []
var _bow: MeshInstance3D
var _thread: MultiMeshInstance3D
var _links: Array[Transform3D] = []
var _angle := INF
var _mat: StandardMaterial3D
var support: MeshInstance3D
const PIECES := 8

func _draw_mesh(part: Mesh,label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = part
	add_child(node)
	return node

static func hinge(side: int) -> Vector3:
	return Vector3(.665*side,.47,-1.761)

static func _orientation(side: int,angle: float) -> Transform3D:
	var tilt := -float(side)*angle*.494
	return Transform3D(Basis(Vector3.RIGHT,tilt),hinge(side))

func grip(side: int) -> Vector3:
	var toggle := _toggles[0 if side<0 else 1]
	return toggle.transform*Vector3(.013*side,.138,.0)

func _post(s: RefCounted,side: int) -> void:
	var a := hinge(side)
	var p := Vector3(a.x+.017*side,-.039,a.z+.045)
	var wood := HEART.srgb_to_linear()
	s.tube(s.herbs,[p,p.lerp(a,.5),a+Vector3.UP*.031],[.072,.057,.039],wood,14,5,.127)
	for i in 4:
		var from := Vector3(.037*side,.008*i-.054,.0)
		var line := []
		var sizes := []
		for j in 17:
			var t := j*TAU/16.0
			line.append(a+Vector3(.046*cos(t),from.y,.046*sin(t)))
			sizes.append(.0058)
		s.tube(s.herbs,line,sizes,KNOT.srgb_to_linear(),7,1,.04)
	var cross := Vector3(.065,0,0)
	s.tube(s.herbs,[a-cross,a,a+cross],[.009,.016,.011],TWINE.srgb_to_linear(),9,3,.02)

func _lever(side: int) -> Mesh:
	var s := S.new()
	var top := Vector3(0,.135,0)
	s.tube(s.herbs,[Vector3.DOWN*.02,Vector3(.004*side,.068,0),top],[.019,.012,.016],
		BARK.srgb_to_linear(),10,5,.14)
	s.tube(s.herbs,[Vector3(.041*side,.127,0),Vector3(.026*side,.136,0),top,top-Vector3(.037*side,-.009,0)],
		[.006,.032,.033,.006],PEACH.srgb_to_linear(),14,4,.035)
	for i in [-1,1]:
		var at := top-Vector3.UP*.045
		var offset := Vector3(.025*i,.01,.067*side)
		s.leaflet(at,offset,.022,LEAF.srgb_to_linear())
	return s.herbs.finish(_mat)

func _step() -> MeshInstance3D:
	# A springy pad by the bowl. It folds back flat into the herb bed.
	var s := S.new()
	var shoe := Color("977045").srgb_to_linear()
	s.tube(s.herbs,[Vector3.DOWN*.047,Vector3.UP*.035,Vector3.UP*.101,Vector3.UP*.131],
		[.222,.203,.224,.203],shoe,40,4,.068)
	for i in 11:
		var a := float(i)*TAU/11
		var ray := Vector3(cos(a),0,sin(a))
		var p := Vector3.UP*.123
		s.leaflet(p+ray*.064,ray*.195+Vector3.UP*.017,.062,LEAF.lerp(Color("d7c868"),.36*sin(a*5)+.42).srgb_to_linear())
	var mat := s.herbs
	for j in 40:
		var a := float(j)*TAU/40
		var b := float(j+1)*TAU/40
		var top := Vector3.UP*.14
		var v := mat.vertex(top,Vector2.ZERO,Color("88963c").srgb_to_linear())
		mat.vertex(top+Vector3(cos(a)*.211,-.013,sin(a)*.211),Vector2.ZERO,Color("95a545").srgb_to_linear())
		mat.vertex(top+Vector3(cos(b)*.211,-.013,sin(b)*.211),Vector2.ZERO,Color("bfbd59").srgb_to_linear())
		mat.tri(v,v+1,v+2)
	var pad := _draw_mesh(mat.finish(_mat),"FoldedFootstool")
	pad.position = STEP-Vector3.UP*STEP.y
	return pad

func setup() -> void:
	if _fixed:
		return
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = .81
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var s := S.new()
	for side in [-1,1]:
		_post(s,side)
		_toggles.append(_draw_mesh(_lever(side),"PullLeft" if side<0 else "PullRight"))
	_fixed = _draw_mesh(s.herbs.finish(_mat),"TwoPegs")
	_bow = _draw_mesh(_loop(),"HoneysuckleBow")
	support = _step()
	step_at(.0)
	var fibre := CylinderMesh.new()
	fibre.height = 1.0
	fibre.top_radius = .007
	fibre.bottom_radius = .007
	fibre.radial_segments = 8
	fibre.rings = 0
	var floss := StandardMaterial3D.new()
	floss.albedo_color = TWINE
	floss.roughness = .85
	fibre.material = floss
	var loops := MultiMesh.new()
	loops.transform_format = MultiMesh.TRANSFORM_3D
	loops.mesh = fibre
	loops.instance_count = PIECES*2
	_links.resize(PIECES*2)
	_thread = MultiMeshInstance3D.new()
	_thread.multimesh = loops
	_thread.name = "TwinedHoneysuckle"
	add_child(_thread)

## A flexible loop keeps the forehead off the leaf. The grip used by both
## hands stays fixed to its near rim as the stalk bends.
func _loop() -> Mesh:
	var s := S.new()
	var path := [Vector3(.0,.055,.006),Vector3(-.089,.052,.070),Vector3(-.142,.015,.161),
		Vector3(-.105,-.019,.210),Vector3(.0,-.026,.218),Vector3(.105,-.019,.210),
		Vector3(.142,.015,.161),Vector3(.089,.052,.070),Vector3(.0,.055,.006)]
	s.tube(s.herbs,path,[.012,.013,.016,.018,.017,.018,.016,.013,.012],HEART.srgb_to_linear(),14,6,.063)
	for i in 5:
		var fibre := []
		var width := []
		for j in 25:
			var t := j*TAU/24.0
			fibre.append(Vector3(.041*cos(t),.037+.008*i,.041*sin(t)))
			width.append(.0051)
		s.tube(s.herbs,fibre,width,TWINE.lerp(KNOT,.23*i).srgb_to_linear(),7,1,.03)
	for i in 3:
		var fibre := []
		var width := []
		for j in 19:
			var t := j*TAU/18.0
			fibre.append(Vector3(-.01+i*.01,-.026+.017*cos(t),.218+.017*sin(t)))
			width.append(.004)
		s.tube(s.herbs,fibre,width,PEACH.srgb_to_linear(),6,1,.03)
	return s.herbs.finish(_mat)

func follow_stem(frame: Transform3D) -> void:
	_bow.transform = frame

func stem_hold() -> Transform3D:
	return _bow.transform.translated_local(Vector3(.0,-.023,.215))

func step_at(amount: float) -> void:
	support.scale.y = lerpf(.059,1.0,amount)
	support.visible = amount>.008

func present(rill: Node3D,angle: float) -> void:
	if is_equal_approx(_angle,angle) and is_finite(_angle):
		return
	_angle = angle
	for i in 2:
		var side := 2*i-1
		var toggle := _toggles[i]
		toggle.transform = _orientation(side,angle)
		var a := toggle.transform*(Vector3.UP*.085)
		var b: Vector3 = rill.stone_grip(side)
		var prev := a
		for j in range(1,PIECES+1):
			var t := float(j)/PIECES
			var p := a.lerp(b,t)
			p.y += .034*sin(PI*t)
			p.z += .028*sin(PI*t)
			# Drape the line over the ridge between toggle and stone. Keep
			# each end bound to its moving grip, even at the two limits.
			if j<PIECES:
				var bark: float = rill.surface_height(Vector2(p.x,p.z))
				p.y = maxf(p.y,bark+.021)
			var y := p-prev
			var z := y.cross(Vector3.UP).normalized()
			var x := y.cross(z).normalized()
			var index := i*PIECES+j-1
			_links[index] = Transform3D(Basis(x,y,z),(prev+p)*.5)
			_thread.multimesh.set_instance_transform(index,_links[index])
			prev = p
