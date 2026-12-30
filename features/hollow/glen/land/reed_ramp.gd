extends Node3D
## A split-reed footway from either shore to the passenger saddle. Mount at
## identity in route space. The caller supplies the current, rocking hip frame.

const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const S := preload("res://features/hollow/glen/land/sculpt.gd")
const SURFACE := preload("res://features/hollow/glen/land/reed_ramp.gdshader")

const SADDLE := preload("res://features/hollow/glen/blooms/reed_saddle.gd")
const HALF_WIDTH := 0.145
const SAMPLES := 48
const BARK := Color("775639")
const CANE := Color("ae8950")
const PITH := Color("d2ad6e")
const MOSS := Color("82924d")
const CORD := Color("bd9757")

static var _mesh: ArrayMesh
var _draw: MeshInstance3D
var _material: ShaderMaterial
var _controls := PackedVector3Array()
var _lengths := PackedFloat32Array()
var _centre := Vector3.ZERO
var _outward := Vector3.BACK
var _index := 0

static func _tone(c: Color) -> Color:
	return c.srgb_to_linear()

## The source mesh has metre-wide cross sections and a unit longitudinal
## coordinate. The material bends it along exactly the same curve as standing().
static func _tube(s: S.Surface, points: PackedVector3Array, radius: float,
		tint: Color, sides: int = 6) -> void:
	var last := -1
	var side := Vector3.RIGHT
	for i in points.size():
		var tangent := (points[mini(i+1, points.size()-1)]-points[maxi(i-1,0)]).normalized()
		side = side.slide(tangent).normalized()
		if side.length_squared() < 0.1:
			side = Vector3.UP.slide(tangent).normalized()
		var up := tangent.cross(side).normalized()
		var start := s.count
		var t := float(i)/float(points.size()-1)
		for j in sides:
			var a := TAU*float(j)/sides
			s.vertex(points[i]+radius*(side*cos(a)+up*sin(a)),Vector2(float(j)/sides,t),_tone(tint))
		if last >= 0:
			for j in sides:
				var n := (j+1)%sides
				s.quad(last+j,last+n,start+n,start+j)
		last = start

static func _art() -> ArrayMesh:
	var s := S.Surface.new()
	# Two split cane ribs and a dark central midrib carry the woven surface.
	for side: float in [-1.0, 0.0, 1.0]:
		var rib := PackedVector3Array()
		for i in 41:
			var t := float(i)/40.0
			var x := side*0.112+0.005*sin(PI*t*2.0+side)
			rib.append(Vector3(x,-0.023-0.008*absf(side)+0.005*sin(PI*t),t))
		_tube(s,rib,0.0085 if side != 0.0 else 0.007,BARK.lerp(CANE,0.45),7)
	# Alternating warp and weft. Their little changes in height make the
	# over-and-under weave visible from the low bank camera.
	for j in 7:
		var warp := PackedVector3Array()
		for i in 73:
			var t := float(i)/72.0
			var x := (float(j)-3.0)*0.036
			var y := -0.003+0.0045*cos(PI*(t*24.0+float(j)))
			warp.append(Vector3(x,y,t))
		_tube(s,warp,0.0038,CANE.lerp(PITH,0.12*float(j%3)),5)
	for i in 25:
		var weft := PackedVector3Array()
		var t := (float(i)+0.5)/25.0
		for j in 19:
			var u := float(j)/18.0
			var x := lerpf(-HALF_WIDTH,HALF_WIDTH,u)
			var y := -0.003-0.0045*cos(PI*(u*8.0+float(i)))
			weft.append(Vector3(x,y,t+0.002*sin(PI*u)))
		_tube(s,weft,0.0036,PITH.lerp(CANE,0.34+0.10*float(i%3)),5)
	# A pair of rolled green edges, bound by two fine twisting flax strands.
	for sign_value: float in [-1.0, 1.0]:
		var edge := PackedVector3Array()
		for i in 65:
			var t := float(i)/64.0
			edge.append(Vector3(sign_value*0.145, -0.009+0.003*sin(PI*t),t))
		_tube(s,edge,0.0070,MOSS.lerp(CANE,0.35),7)
		for strand in 2:
			var twist := PackedVector3Array()
			for i in 145:
				var t := float(i)/144.0
				var a := TAU*18.0*t+PI*float(strand)
				twist.append(Vector3(sign_value*0.145+0.0075*cos(a),-0.009+0.0075*sin(a),t))
			_tube(s,twist,0.0026,CORD.lerp(PITH,0.15*strand),5)
	# Short bindings hold the exposed rib ends together.
	for t: float in [0.035,0.965]:
		var wrap := PackedVector3Array()
		for j in 33:
			var u := float(j)/32.0
			var a := TAU*2.0*u
			wrap.append(Vector3(lerpf(-0.151,0.151,u),-0.012+0.012*cos(a),t+0.009*sin(a)))
		_tube(s,wrap,0.0028,CORD,5)
	return s.finish(null)

func setup() -> void:
	if _draw != null:
		return
	if _mesh == null:
		_mesh = _art()
	_material = ShaderMaterial.new()
	_material.shader = SURFACE
	_draw = MeshInstance3D.new()
	_draw.name = "WovenReedWalk"
	_draw.mesh = _mesh
	_draw.material_override = _material
	_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_draw)
	_draw.hide()

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0.0,v.z)

static func _water_mark(p: Vector3) -> Vector3:
	return Vector3(p.x,LANE.MAP.water_y(p.z)+0.055,p.z)

## Controls describe either a direct crossing or three tangent-connected
## curves around the stern. The latter never crosses the cargo or guide.
func _make_curve(index: int, seat: Transform3D) -> void:
	var bank := LANE.shore_pose(index).origin
	var lane: Transform3D = LANE.pose(float(index))
	var forward := _flat(lane.basis.z).normalized()
	var right := Vector3.UP.cross(forward).normalized()
	_centre = lane.origin
	var side := 1.0 if seat.basis.x.dot(forward) < 0.0 else -1.0
	var bank_side := 1.0 if (bank-_centre).dot(right) >= 0.0 else -1.0
	_outward = _flat(seat.basis.z).normalized()
	if _outward.length_squared() < 0.5:
		_outward = right*side
	var foot := seat*SADDLE.step_at_hip()
	if side == bank_side:
		_controls = PackedVector3Array([bank,bank.lerp(foot,0.32)+Vector3.UP*0.035,
			foot+_outward*0.20+Vector3.UP*0.008,foot])
	else:
		var a := _water_mark(_centre+right*bank_side*0.82-forward*1.24)
		var b := _water_mark(_centre+right*side*0.82-forward*1.24)
		var first := bank.lerp(a,0.36)+Vector3.UP*0.025
		_controls = PackedVector3Array([bank,first,a+forward*0.43,a,
			a-forward*0.44,b-forward*0.44,b,b+forward*0.48,
			foot+_outward*0.24+Vector3.UP*0.008,foot])

func _at(t: float) -> Vector3:
	var segments := int((_controls.size()-1)/3)
	var u := clampf(t,0.0,1.0)*segments
	var i := mini(floori(u),segments-1)
	var f := u-i
	var k := i*3
	return _controls[k].bezier_interpolate(_controls[k+1],_controls[k+2],_controls[k+3],f)

## open is the growing reveal, independent of the actual saddle's pose.
## Invalid inputs leave the previous curve in place.
func present(index: int, open: float, seat: Transform3D) -> void:
	if not is_finite(open) or not seat.is_finite() or seat.basis.determinant() < 0.5:
		return
	setup()
	_index = clampi(index,0,1)
	_make_curve(_index,seat.orthonormalized())
	_lengths = PackedFloat32Array([0.0])
	var previous := _at(0.0)
	var distance := 0.0
	for i in range(1,SAMPLES+1):
		var p := _at(float(i)/SAMPLES)
		distance += previous.distance_to(p)
		_lengths.append(distance)
		previous = p
	_material.set_shader_parameter(&"segments",int((_controls.size()-1)/3))
	_material.set_shader_parameter(&"opening",clampf(open,0.0,1.0))
	var box := AABB(_controls[0],Vector3.ZERO)
	for i in 10:
		var p: Vector3 = _controls[mini(i,_controls.size()-1)]
		_material.set_shader_parameter("p%d" % i,p)
		box = box.expand(p)
	_draw.custom_aabb = box.grow(0.30)
	_draw.visible = open > 0.0001

## A foot-root frame, not a hip frame. Its +Z faces out from the hull and its
## +Y stays vertical. Arc-length sampling keeps the return equally paced.
func standing(t: float) -> Transform3D:
	if _controls.is_empty() or _lengths.is_empty():
		return LANE.shore_pose(_index)
	var u := clampf(t,0.0,1.0) if is_finite(t) else 0.0
	var goal := u*_lengths[_lengths.size()-1]
	var lo := 0
	var hi := SAMPLES
	while hi-lo > 1:
		var mid := int((lo+hi)/2)
		if _lengths[mid] < goal:
			lo = mid
		else:
			hi = mid
	var f := inverse_lerp(_lengths[lo],_lengths[hi],goal) if _lengths[hi] > _lengths[lo] else 0.0
	var p := _at((float(lo)+f)/SAMPLES)
	var out := _flat(p-_centre).normalized()
	if out.length_squared() < 0.1:
		out = _outward
	out = out.slerp(_outward,smoothstep(0.75,1.0,u)).normalized()
	return Transform3D(Basis(Vector3.UP,atan2(out.x,out.z)),p)
