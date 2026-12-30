extends RefCounted
## Flowering tree on the park bend. Coordinates in metres, relative to the foot.

var rng := RandomNumberGenerator.new()
var bark: SurfaceTool
var botany: SurfaceTool
const UP := Vector3.UP
const HEART := preload("res://tools/hollow/street/heart.gd")
const GRAIN := preload("res://features/hollow/art/cherry_bark.gdshader")
var heart := HEART.new()

func _surface() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	return s

func _vertex(s: SurfaceTool, p: Vector3, n: Vector3, c: Color, uv: Vector2) -> void:
	s.set_normal(n)
	s.set_color(c)
	s.set_uv(uv)
	s.add_vertex(p)

func _tube(points: Array, widths: Array, sides: int = 8) -> void:
	var rings := []
	var side := Vector3.RIGHT
	var length := 0.0
	for i in points.size():
		var tangent: Vector3 = (points[mini(i+1, points.size()-1)] - points[maxi(i-1, 0)]).normalized()
		if absf(side.dot(tangent)) > .96: side = Vector3.FORWARD
		side = side.slide(tangent).normalized()
		var cross := tangent.cross(side).normalized()
		if i: length += points[i].distance_to(points[i-1])
		var ring := []
		for k in sides+1:
			var a := TAU * float(k) / sides
			var n := side * cos(a) + cross * sin(a)
			var flute := 1.0 + .105*sin(a*3.0+.31*i) + .065*sin(a*7.0-.24*i)
			var p: Vector3 = points[i] + n * widths[i] * flute
			var uv := Vector2(float(k)/sides * TAU * widths[0], length)
			ring.append([p, n, uv])
		rings.append(ring)
	for i in rings.size()-1:
		for k in sides:
			for q in [[i,k],[i+1,k],[i,k+1],[i,k+1],[i+1,k],[i+1,k+1]]:
				var v: Array = rings[q[0]][q[1]]
				_vertex(bark, v[0], v[1], Color.WHITE, v[2])

func _triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, flex: float) -> void:
	var n := (b-a).cross(c-a).normalized()
	for row in [[a,ca],[b,cb],[c,cc]]:
		var col: Color = row[1].srgb_to_linear()
		col.a = flex
		_vertex(botany, row[0], n, col, Vector2.ZERO)

func _axes(direction: Vector3) -> Array:
	var n := direction.normalized()
	var u := n.cross(Vector3.RIGHT if absf(n.x)<.85 else Vector3.FORWARD).normalized()
	return [u, n.cross(u).normalized(), n]

func _leaf(base: Vector3, direction: Vector3, size: float) -> void:
	var axes := _axes(direction)
	var u: Vector3 = axes[0]
	var d: Vector3 = axes[2]
	var mid := base + d * size*.50 + UP * size*.12
	var tip := base + d * size
	var l := mid + u*size*.26 - UP*size*.06
	var r := mid - u*size*.26 - UP*size*.06
	var dark := Color("#52752e")
	var light := Color("#a2b84d")
	var edge := Color("#789941")
	_triangle(base,l,mid,dark,edge,light,.8)
	_triangle(l,tip,mid,edge,edge,light,.8)
	_triangle(tip,r,mid,edge,dark,light,.8)
	_triangle(r,base,mid,dark,dark,light,.8)

func _flower(p: Vector3, direction: Vector3, radius: float) -> void:
	var axes := _axes(direction)
	var u: Vector3 = axes[0]
	var v: Vector3 = axes[1]
	var n: Vector3 = axes[2]
	var start := rng.randf_range(0., TAU)
	var blush := Color("#cf507f")
	var pink := Color("#f18aab") if rng.randf()<.62 else Color("#e8779e")
	var rim := Color("#ffc1ce")
	for j in 5:
		var a := start + TAU*j/5.
		var d := u*cos(a)+v*sin(a)
		var s := -u*sin(a)+v*cos(a)
		var root := p+d*radius*.12
		var mid := p+d*radius*.61+n*radius*.10
		var l := p+d*radius*.68+s*radius*.33+n*radius*.14
		var r := p+d*radius*.68-s*radius*.33+n*radius*.14
		var tip := p+d*radius*1.02+n*radius*.29
		_triangle(root,l,mid,blush,pink,pink,1.)
		_triangle(l,tip,mid,pink,rim,pink,1.)
		_triangle(tip,r,mid,rim,pink,pink,1.)
		_triangle(r,root,mid,pink,blush,pink,1.)
	# A small raised, warm centre remains visible from below.
	var gold := Color("#f9c64c")
	for j in 6:
		var a := TAU*j/6.
		var b := TAU*(j+1)/6.
		_triangle(p+n*radius*.25,p+(u*cos(a)+v*sin(a))*radius*.23+n*radius*.10,p+(u*cos(b)+v*sin(b))*radius*.23+n*radius*.10,gold,gold,gold,1.)

func _bud(p: Vector3, direction: Vector3) -> void:
	var axes := _axes(direction)
	var u: Vector3 = axes[0]
	var v: Vector3 = axes[1]
	var n: Vector3 = axes[2]
	var low := Color("#936f32")
	var rose := Color("#dc658d")
	var top := Color("#f99cb4")
	for j in 5:
		var a := TAU*j/5.
		var b := TAU*(j+1)/5.
		var l := p+(u*cos(a)+v*sin(a))*.025+n*.034
		var r := p+(u*cos(b)+v*sin(b))*.025+n*.034
		_triangle(p,l,r,low,rose,rose,1.)
		_triangle(l,p+n*.072,r,rose,top,rose,1.)

func _spray(base: Vector3, end: Vector3, radial: Vector3) -> void:
	var bend := base.lerp(end,.54)+UP*.095
	_tube([base,bend,end],[.024,.015,.004],5)
	var side := UP.cross(radial).normalized()
	for j in 3:
		var q := bend.lerp(end,.28+j*.30)
		var d := (side*(1. if j%2==0 else -1.)*.78+radial*.28+UP*.47).normalized()
		_leaf(q,d,rng.randf_range(.16,.24))
	for j in 7:
		var a := TAU*j/7.+rng.randf_range(-.3,.3)
		var off := side*cos(a)*.19 + UP*sin(a)*.16 + radial*rng.randf_range(-.15,.14)
		var d := (UP*.58+radial*.58+side*cos(a)*.5).normalized()
		_tube([end,end+off],[.009,.003],4)
		_flower(end+off,(d+UP*rng.randf_range(-1.85,.31)).normalized(),rng.randf_range(.078,.123))
		_leaf(end+off*.52,(radial*.41+side*cos(a)+UP*sin(a)).normalized(),rng.randf_range(.17,.32))
	_tube([end,end+radial*.11+UP*.14],[.008,.004],4)
	_bud(end+radial*.11+UP*.14,(UP+radial*.6).normalized())

func _botany_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform float phase;
void vertex(){
 float w=sin(phase*1.55+VERTEX.x*1.9+VERTEX.z*.9)+.27*sin(phase*3.4+VERTEX.y*4.);
 VERTEX+=vec3(.011,.003,.005)*w*COLOR.a;
}
void fragment(){
 if(!FRONT_FACING) NORMAL=-NORMAL;
 ALBEDO=COLOR.rgb;
 ROUGHNESS=.68;
 BACKLIGHT=COLOR.rgb*.68;
 EMISSION=COLOR.rgb*.14;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat

func swing(d: Vector3, k: int) -> Vector3:
	return UP.cross(d)*(.48 if k%2==0 else -.48)+UP*.14

func flowering() -> Node3D:
	rng.seed = 809215
	bark = _surface()
	botany = _surface()
	var root := Node3D.new()
	root.name = "FloweringTree"
	# Asymmetric ribbons of root start high on the trunk and spread into
	# the shallow grassy bank. Bury tips below its lowest possible edge.
	for j in 9:
		var a := TAU*j/9.+rng.randf_range(-.15,.15)
		var d := Vector3(cos(a),0.,sin(a))
		var across := UP.cross(d)
		var reach := rng.randf_range(1.15,1.95)
		var tip := d*reach-UP*.203
		var turn := d*reach*.71+UP*.056+across*(.079*sin(j*5.3))
		var rise := d*.605+UP*(.31+.142*sin(2.39*j))
		var hip := UP*(.81+.235*sin(j*1.54))+d*.16
		heart.grow(hip,rise,.22,.197,.204)
		heart.grow(rise,turn,.215,.139,.126)
		heart.grow(turn,tip,.139,.038,.072)
		var fork := turn.lerp(tip,.12)
		heart.grow(fork,fork+across*(.49 if j%2 else -.52)+d*.23-UP*.225,.103,.047,.077)
	var trunk := [Vector3(0,-.21,0),Vector3(-.08,.38,.04),Vector3(-.13,1.15,.08),Vector3(.13,1.95,.04),Vector3(.12,2.58,-.08),Vector3(.32,3.38,-.12)]
	var radii := [.76,.585,.436,.389,.273,.138]
	for i in trunk.size()-1:
		heart.grow(trunk[i],trunk[i+1],radii[i],radii[i+1],.159)
	# The main bough bears the low blossom which reaches towards the visitor.
	var arm := Vector3(-.33,2.22,-.26)
	heart.grow(trunk[3]-UP*.34,arm,.251,.237,.162)
	heart.grow(arm,Vector3(-.83,2.49,-.67),.229,.201,.116)
	for j in 9:
		var a := TAU*j/9.+rng.randf_range(-.18,.18)
		var d := Vector3(cos(a),0.,sin(a))
		var s := UP.cross(d)
		var base: Vector3 = trunk[3 if j%3!=0 else 4] + Vector3.DOWN*.11
		var span := rng.randf_range(3.3,4.52)
		var elbow := base+d*span*.36+UP*rng.randf_range(.65,.96)+s*.13
		var shoulder := d*span*.71+UP*rng.randf_range(2.99,3.83)+s*.19
		var tip := d*span+UP*rng.randf_range(3.16,4.27)
		var start := base - UP*(.43+.18*sin(2.34*j))
		var arch := base.lerp(elbow,.39) + s*.083 - UP*(.085+.15*cos(j*2.13))
		heart.grow(start,arch,.262,.238,.19)
		heart.grow(arch,elbow,.243,.188,.14)
		heart.grow(elbow,elbow.lerp(shoulder,.13),.186,.146,.078)
		_tube([elbow.lerp(arch,.17),elbow,shoulder,tip],[.159,.177,.105,.038],14)
		for k in 7:
			var t := .20+k*.132
			var b := elbow.lerp(shoulder,t*2.) if t<.5 else shoulder.lerp(tip,(t-.5)*2.)
			var handed := 1. if k%2==0 else -1.
			var dir := (d*.52+s*handed*.83).normalized()
			var e := b+dir*rng.randf_range(.62,1.13)+UP*rng.randf_range(.28,.73)
			var m := b.lerp(e,.55)+UP*.12
			_tube([b,m,e],[.075,.042,.014],7)
			for l in 7:
				var q := b.lerp(e,.23+l*.125)
				var f := (dir*rng.randf_range(-.38,.73)+s*(1. if l%2==0 else -1.)*.57+UP*rng.randf_range(-.74,.94)).normalized()
				_spray(q,q+f*rng.randf_range(.32,.66),d)
	# Upright leaders fill the top without making the lower crown a solid wall.
	for j in 6:
		var a := TAU*j/6.+.3
		var d := Vector3(cos(a),0.,sin(a))
		var b: Vector3 = trunk[4]
		var m := d*.65+UP*4.35
		var e := d*rng.randf_range(1.15,1.8)+UP*rng.randf_range(5.15,5.55)
		_tube([b,m,e],[.13,.078,.021],8)
		for k in 4:
			var q := m.lerp(e,.22+k*.24)
			var v := (d*.52+UP*.66+UP.cross(d)*sin(k*2.4)*.66).normalized()
			_spray(q,q+v*.39,d)
			_spray(q,q+v*.45+UP*.34+d*.33,d)
			_spray(q,q+v*.61+swing(d,k),d)
	var mat := ShaderMaterial.new()
	mat.shader=GRAIN
	_add(root, "BarkAndRoots", heart.mesh(), mat)
	bark.index()
	_add(root, "Branches", bark.commit(), mat)
	botany.index()
	_add(root, "FlowersLeavesAndBuds", botany.commit(), _botany_material())
	return root

func _add(root: Node3D, label: String, mesh: ArrayMesh, mat: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = mat
	root.add_child(part)
	part.owner=root
