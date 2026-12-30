extends Node3D
## Ferns and flowering shrubs along the wooded rim of Rainwater Hollow.
## All positions are route-local. This is a static, visual-only mount.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const RAIN := preload("res://features/hollow/glen/rain/shape.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const WOOD := preload("res://features/hollow/glen/land/rain_wood_growth.gd")
const S := preload("res://features/hollow/glen/land/sculpt.gd")
const SHADER := preload("res://features/hollow/glen/land/rain_thicket.gdshader")

const FERN := 0
const FIDDLE := 1
const ROSE := 2
const CREAM := 3
const LOW_DETAIL := 4
const MAX_TRIANGLES := 230000
const REACH := [0.95, 0.88, 0.82, 0.82]
const SECTOR := 6.0
const DRAW_RANGE := 20.0
const DETAIL_RANGE := 14.0

const DEEP := Color("49652a")
const LEAF := Color("799337")
const LIME := Color("aebc4b")
const GOLD := Color("d0b951")
const STEM := Color("8c9142")
const WOODY := Color("76523a")
const PINK := Color("c7748f")
const PINK_TIP := Color("f0b5be")
const PEACH := Color("df9e91")
const IVORY := Color("e4c891")
const IVORY_TIP := Color("f6e5bc")
const POLLEN := Color("e7b44f")

## Pockets follow the outside of the walk and the rise. The last coordinate is
## the leading plant. A few adjoining plants make an uneven, open-ended group.
const POCKETS := [
	Vector3(99.2,-45.4,0), Vector3(101.6,-47.8,2), Vector3(104.0,-47.1,1),
	Vector3(108.4,-47.2,3), Vector3(112.4,-46.8,0), Vector3(115.1,-44.0,2),
	Vector3(116.3,-40.7,0), Vector3(116.4,-37.1,3), Vector3(116.0,-33.4,1),
	Vector3(115.1,-29.2,2), Vector3(112.8,-27.4,1), Vector3(109.4,-26.4,2),
	Vector3(105.7,-26.6,0), Vector3(102.2,-27.5,3), Vector3(99.6,-29.4,0),
	Vector3(98.4,-33.0,2), Vector3(98.6,-39.2,0), Vector3(101.0,-42.8,3),
	Vector3(103.6,-45.0,1), Vector3(101.4,-32.3,0), Vector3(104.1,-30.2,2),
	Vector3(104.2,-44.0,0), Vector3(118.5,-48.5,3), Vector3(120.5,-44.7,0),
	Vector3(120.4,-39.5,2), Vector3(120.3,-34.9,0), Vector3(119.2,-29.1,3),
	Vector3(116.5,-24.9,0), Vector3(112.5,-23.8,3), Vector3(108.7,-23.3,0),
	Vector3(104.4,-23.9,2), Vector3(100.5,-25.1,0),
	# Inner shoulders are visible beyond the outside walking loop.
	Vector3(113.7,-37.8,2), Vector3(113.8,-34.5,0), Vector3(113.6,-41.1,1),
	Vector3(109.2,-45.9,3), Vector3(107.2,-45.7,0), Vector3(104.6,-28.7,0),
	Vector3(108.2,-27.9,3),
	# Low pockets around the old maple, outside its exposed buttresses.
	Vector3(100.1,-37.0,2), Vector3(100.6,-38.9,0), Vector3(99.9,-35.8,1),
	Vector3(102.4,-39.4,3),
]

## Kept in sync with the tree centres used by rain_wood.gd. Their exposed roots
## remain visible and the new growth starts outside the root flare.
const TREES := [
	Vector2(106.7,-49.6), Vector2(111.2,-49.4), Vector2(115.6,-45.7),
	Vector2(106.7,-24.1), Vector2(111.4,-24.7), Vector2(118.7,-51.8),
	Vector2(121.6,-44.5), Vector2(119.1,-38.8), Vector2(121.5,-32.1),
	Vector2(118.6,-23.5), Vector2(112.7,-55.6), Vector2(105.7,-55.4),
	Vector2(101.3,-52.5), Vector2(112.3,-18.3), Vector2(105.0,-19.4),
	Vector2(99.8,-21.1), Vector2(103.0,-37.2),
]

static var _meshes: Array[ArrayMesh] = []
var _material: ShaderMaterial
var _season := 0
var _batches: Array[MultiMeshInstance3D] = []
var _frames: Array[Dictionary] = []
var _triangles := 0

static func _tone(c: Color, tissue: float) -> Color:
	var linear := c.srgb_to_linear()
	return Color(linear.r, linear.g, linear.b, tissue)

## A tapered, closed sweep. The cross-section follows the stem at every bend.
static func _tube(out: S.Surface, points: PackedVector3Array, radii: PackedFloat32Array,
		tint: Color, sides: int, tissue := 0.25) -> void:
	var previous := -1
	var side := Vector3.ZERO
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		if side.length_squared() < 0.1:
			side = tangent.cross(Vector3.UP).normalized()
			if side.length_squared() < 0.1:
				side = tangent.cross(Vector3.RIGHT).normalized()
		else:
			side = (side-tangent*side.dot(tangent)).normalized()
		var up := tangent.cross(side).normalized()
		var start := out.count
		for j in sides:
			var a := TAU*float(j)/sides
			out.vertex(points[i]+(side*cos(a)+up*sin(a))*radii[i], Vector2(float(j)/sides, float(i)/(points.size()-1)),
				_tone(tint, tissue))
		if previous >= 0:
			for j in sides:
				var n := (j+1)%sides
				out.quad(previous+j, previous+n, start+n, start+j)
		previous = start

## Folded, bowed leaf tissue. Serration changes the actual silhouette of the
## pinnae. The raised midrib and curved tip catch light from either side.
static func _lamina(out: S.Surface, root: Vector3, axis: Vector3, width: float, bow: float,
		tint: Color, tip: Color, rows: int, serrated: bool, turn: float) -> void:
	var side := Vector3.UP.cross(axis).normalized()
	var normal := axis.normalized().cross(side).normalized()
	var previous := -1
	for i in rows:
		var t := float(i)/(rows-1)
		var shape := maxf(0.008, pow(maxf(0.0, sin(PI*t)), 0.68))
		if serrated:
			shape *= 1.0+0.12*sin(PI*t*5.0+turn)
		var centre := root+axis*t+Vector3.UP*bow*sin(PI*t)+side*width*0.12*sin(PI*t)*t
		var start := out.count
		for j in 3:
			var u := float(j)-1.0
			var fold := width*shape*(0.24*(1.0-u*u)-0.05*absf(u))
			var p := centre+side*(u*width*shape)+normal*fold
			var c := tint.lerp(tip, 0.12+0.66*t*t)
			if j == 1:
				c = c.lerp(GOLD, 0.07)
			out.vertex(p, Vector2(u,t), _tone(c, 0.0))
		if previous >= 0:
			for j in 2:
				out.quad(previous+j, start+j, start+j+1, previous+j+1)
		previous = start

static func _frond_point(root: Vector3, d: Vector3, length: float, height: float, t: float, turn: float) -> Vector3:
	var side := Vector3.UP.cross(d)
	return root+d*length*(0.23*t+0.77*t*t)+Vector3.UP*height*sin(PI*0.76*t) + \
		side*length*0.055*sin(PI*t)*sin(turn)

static func _fern(out: S.Surface, fiddle: bool, low: bool) -> void:
	var count := 5 if low else (6 if fiddle else 7)
	for j in count:
		var turn := 0.41+float(j)*2.39996
		var d := Vector3(cos(turn),0,sin(turn))
		var side := Vector3.UP.cross(d)
		var length := (0.57 if fiddle else 0.68)*(0.91+0.13*sin(turn*2.1))
		var height := (0.69 if fiddle else 0.78)*(0.91+0.14*cos(turn*1.7))
		var root := d*0.020+Vector3.DOWN*0.045
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		var steps := 7 if low else 10
		for k in steps+1:
			var t := float(k)/steps
			points.append(_frond_point(root,d,length,height,t,turn))
			radii.append(lerpf(0.012,0.0018,t))
		_tube(out,points,radii,STEM.lerp(GOLD,0.22),4 if low else 5)
		var pairs := 4 if low else 6
		for k in pairs:
			var q := float(k)/maxf(1.0,float(pairs-1))
			var t := lerpf(0.23,0.88,q)
			var span := (0.12+0.115*sin(PI*q))*length/0.68
			for hand in [-1,1]:
				var at := _frond_point(root,d,length,height,t+0.009*hand,turn)
				var axis := side*float(hand)*span+d*span*(0.40+0.16*q)+Vector3.UP*span*0.16
				var tint := DEEP.lerp(LEAF,0.44+0.34*q)
				_lamina(out,at,axis,span*0.20,span*0.11,tint,LIME if j%3 else GOLD,
					3 if low else 5,true,turn+q*2.0)
		var tip := _frond_point(root,d,length,height,0.86,turn)
		_lamina(out,tip,d*length*0.17-Vector3.UP*height*0.065,0.029,0.012,LEAF,LIME,
			3 if low else 5,true,turn)
	if fiddle:
		for j in 1 if low else 2:
			var a := 0.75+float(j)*2.75
			var d := Vector3(cos(a),0,sin(a))
			var pts := PackedVector3Array([Vector3.DOWN*0.04, d*0.035+Vector3.UP*0.28])
			var rs := PackedFloat32Array([0.015,0.012])
			var n := 9 if low else 15
			var centre := d*0.12+Vector3.UP*(0.53+0.08*j)
			for k in n+1:
				var t := float(k)/n
				var angle := -PI*0.5+TAU*1.16*t
				var r := lerpf(0.10,0.012,t)
				pts.append(centre+d*cos(angle)*r+Vector3.UP*sin(angle)*r)
				rs.append(lerpf(0.011,0.003,t))
			_tube(out,pts,rs,LIME.lerp(GOLD,0.33),4 if low else 5)

static func _bead(out: S.Surface, p: Vector3, radius: float, tint: Color, tissue: float) -> void:
	var prev := -1
	for i in 4:
		var phi := 0.015+(PI-0.03)*float(i)/3.0
		var start := out.count
		for j in 5:
			var a := TAU*float(j)/5.0
			out.vertex(p+Vector3(cos(a)*sin(phi),cos(phi)*0.80,sin(a)*sin(phi))*radius,
				Vector2(float(j)/5.0,float(i)/3.0),_tone(tint,tissue))
		if prev >= 0:
			for j in 5:
				var n := (j+1)%5
				out.quad(prev+j,prev+n,start+n,start+j)
		prev = start

## Unequal cupped lobes surround a warm throat and fine, raised stamens.
static func _bloom(out: S.Surface, at: Vector3, face: Vector3, radius: float, turn: float,
		base: Color, tip: Color, low: bool, stamens: bool) -> void:
	var u := face.cross(Vector3.RIGHT).normalized()
	if u.length_squared() < 0.1:
		u = face.cross(Vector3.FORWARD).normalized()
	var v := face.cross(u).normalized()
	for j in 5:
		var a := turn+TAU*float(j)/5.0
		var radial := u*cos(a)+v*sin(a)
		var side := face.cross(radial).normalized()
		var prev := -1
		var rows := 3 if low else 5
		for k in rows:
			var t := float(k)/(rows-1)
			var width := radius*(0.39+0.025*cos(a))*maxf(0.015,pow(maxf(0.0,sin(PI*t)),0.59))
			var centre := at+radial*radius*(0.13+(0.85+0.06*cos(a))*t) + \
				face*radius*(0.07+0.47*t*t-0.14*smoothstep(0.74,1.0,t))
			var start := out.count
			for m in 3:
				var cross := float(m)-1.0
				var p := centre+side*width*cross+face*width*0.22*(1.0-cross*cross)
				out.vertex(p,Vector2(cross,t),_tone(base.lerp(tip,0.14+0.79*t),0.52))
			if prev >= 0:
				for m in 2:
					out.quad(prev+m,start+m,start+m+1,prev+m+1)
			prev = start
	_bead(out,at+face*radius*0.14,radius*0.18,POLLEN,0.77)
	if stamens:
		for j in 3:
			var a := turn+TAU*float(j)/3.0
			var radial := u*cos(a)+v*sin(a)
			var tip_p := at+face*radius*(0.66+0.08*j)+radial*radius*0.20
			_tube(out,PackedVector3Array([at+face*radius*0.12,
				at+face*radius*0.43+radial*radius*0.10,tip_p]),
				PackedFloat32Array([radius*0.032,radius*0.023,radius*0.016]),IVORY_TIP,4,0.77)
			_bead(out,tip_p,radius*0.069,POLLEN,0.77)

static func _azalea(out: S.Surface, cream: bool, low: bool) -> void:
	var base := IVORY if cream else PINK
	var tip := IVORY_TIP if cream else PINK_TIP
	var branches := 4 if low else 5
	for j in branches:
		var a := 0.72+float(j)*2.39996
		var d := Vector3(cos(a),0,sin(a))
		var side := Vector3.UP.cross(d)
		var root := d*0.018+Vector3.DOWN*0.048
		var elbow := d*0.19+Vector3.UP*(0.30+0.035*sin(a))
		var top := d*(0.37+0.065*cos(a*1.7))+Vector3.UP*(0.64+0.13*sin(a*1.4))
		_tube(out,PackedVector3Array([root,root.lerp(elbow,0.55),elbow,elbow.lerp(top,0.55),top]),
			PackedFloat32Array([0.028,0.022,0.015,0.010,0.006]),WOODY,4 if low else 6,0.25)
		var leaves := 4 if low else 7
		for k in leaves:
			var t := lerpf(0.26,0.94,float(k)/maxf(1.0,float(leaves-1)))
			var at := elbow.lerp(top,t) if t > 0.5 else root.lerp(elbow,t*1.7)
			var sign := -1.0 if k%2 else 1.0
			var axis := side*sign*(0.12+0.025*sin(a+k))+d*0.070+Vector3.UP*(0.050+0.010*k)
			_lamina(out,at,axis,0.045+0.004*sin(a+k),0.025,DEEP.lerp(LEAF,0.49+0.045*k),
				LIME,3 if low else 5,false,a)
		var face := (Vector3.UP+d*0.54).normalized()
		_bloom(out,top,face,0.088+0.010*sin(a*2.0),a,base,tip,low,not low and j%2 == 0)
		var branch := top+side*(0.115 if j%2 else -0.115)-Vector3.UP*0.067
		_tube(out,PackedVector3Array([elbow,elbow.lerp(branch,0.61),branch]),
			PackedFloat32Array([0.009,0.006,0.003]),STEM,4 if low else 5)
		_bloom(out,branch,(face+side*0.30).normalized(),0.068,a+0.5,base.lerp(PEACH,0.12),tip,low,false)

## Four high-detail and four distant prototypes share one material.
static func mesh_for(kind: int, low: bool) -> ArrayMesh:
	var out := S.Surface.new()
	# Overlapping basal leaves hide the junction of the fronds or woody stems.
	# Their ends are slightly unequal, like the first leaves of a new shoot.
	for j in 3 if low else 5:
		var a := 0.32+float(j)*2.39996
		var d := Vector3(cos(a),0.0,sin(a))
		var axis := d*(0.17+0.022*sin(a*1.8))+Vector3.UP*(0.080+0.014*j)
		_lamina(out,d*0.012+Vector3.DOWN*0.040,axis,0.047,0.035,
			DEEP.lerp(LEAF,0.25+0.055*j),LIME,3 if low else 5,false,a)
	if kind == FERN or kind == FIDDLE:
		_fern(out,kind == FIDDLE,low)
	else:
		_azalea(out,kind == CREAM,low)
	return out.finish(null)

## Distance from the entire water-work footprint, including its bank. Using the
## full boundary also covers the small pools and source at the end of the rill.
static func water_gap(p: Vector2) -> float:
	var ring := RAIN.boundary()
	if Geometry2D.is_point_in_polygon(p,ring):
		return 0.0
	var gap := INF
	for i in ring.size():
		gap = minf(gap,p.distance_to(Geometry2D.get_closest_point_to_segment(p,ring[i-1],ring[i])))
	return gap

static func _line_gap(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

## The full plant radius is included, so the tips also clear water and paths.
static func clear(p: Vector2, radius: float) -> bool:
	if not p.is_finite() or not is_finite(radius) or radius < 0.0:
		return false
	if p.x < 97.3 or p.x > 122.0 or p.y < -54.0 or p.y > -20.0:
		return false
	if water_gap(p) < 1.30+radius or MAP.trail_distance(p) < 1.17+radius:
		return false
	for view: Vector2 in MAP.RAIN_VIEWS:
		if p.distance_to(view) < 1.50+radius or _line_gap(p,view,Vector2(108.0,-37.5)) < 0.72+radius:
			return false
	for tree: Vector2 in TREES:
		if p.distance_to(tree) < 1.35+radius:
			return false
	return true

## The woodland rise and the underlying clearing are triangulated meshes. Sample
## their actual triangles rather than the analytic height between vertices so
## even a plant on a curved rise remains seated on the rendered surface.
static func _triangle_height(a: float, b: float, c: float, d: float, u: float, v: float) -> float:
	if u+v <= 1.0:
		return a+(b-a)*u+(d-a)*v
	return c+(d-c)*(1.0-u)+(b-c)*(1.0-v)

static func ground_y(p: Vector2) -> float:
	var base := -INF
	if p.x <= 118.0:
		# The three clearing tiles and their matching _terrain_tile subdivisions.
		var x0 := 94.0 if p.x < 101.0 else (101.0 if p.x < 110.0 else 110.0)
		var x1 := 101.0 if p.x < 101.0 else (110.0 if p.x < 110.0 else 118.0)
		var z0 := -70.0 if p.y < -48.0 else (-48.0 if p.y < -25.0 else -25.0)
		var z1 := -48.0 if p.y < -48.0 else (-25.0 if p.y < -25.0 else -6.0)
		var step := 0.42 if z0 == -48.0 else 1.0
		var nx := ceili((x1-x0)/step)
		var nz := ceili((z1-z0)/step)
		var gx := clampf((p.x-x0)/(x1-x0)*nx,0.0,float(nx))
		var gz := clampf((p.y-z0)/(z1-z0)*nz,0.0,float(nz))
		var ix := mini(floori(gx),nx-1)
		var iz := mini(floori(gz),nz-1)
		var xa := lerpf(x0,x1,float(ix)/nx)
		var xb := lerpf(x0,x1,float(ix+1)/nx)
		var za := lerpf(z0,z1,float(iz)/nz)
		var zb := lerpf(z0,z1,float(iz+1)/nz)
		base = _triangle_height(MAP.turf_height(Vector2(xa,za)),MAP.turf_height(Vector2(xb,za)),
			MAP.turf_height(Vector2(xb,zb)),MAP.turf_height(Vector2(xa,zb)),gx-ix,gz-iz)
	if p.x >= 98.0:
		# rain_wood_growth.ridge uses a 32 by 43 grid from (98,-69) to (146,-7).
		var gx := clampf((p.x-98.0)/48.0*32.0,0.0,32.0)
		var gz := clampf((p.y+69.0)/62.0*43.0,0.0,43.0)
		var ix := mini(floori(gx),31)
		var iz := mini(floori(gz),42)
		var xa := lerpf(98.0,146.0,float(ix)/32.0)
		var xb := lerpf(98.0,146.0,float(ix+1)/32.0)
		var za := lerpf(-69.0,-7.0,float(iz)/43.0)
		var zb := lerpf(-69.0,-7.0,float(iz+1)/43.0)
		var ridge := _triangle_height(WOOD.ridge_height(Vector2(xa,za)),WOOD.ridge_height(Vector2(xb,za)),
			WOOD.ridge_height(Vector2(xb,zb)),WOOD.ridge_height(Vector2(xa,zb)),gx-ix,gz-iz)
		base = maxf(base,ridge)
	return base

static func frame(p: Vector2, size: float, turn: float) -> Transform3D:
	var e := 0.055
	var dx := (ground_y(p+Vector2(e,0))-ground_y(p-Vector2(e,0)))/(2.0*e)
	var dz := (ground_y(p+Vector2(0,e))-ground_y(p-Vector2(0,e)))/(2.0*e)
	var up := Vector3(-0.14*clampf(dx,-1.0,1.0),1.0,-0.14*clampf(dz,-1.0,1.0)).normalized()
	var basis := Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,turn)
	return Transform3D(basis.scaled_local(Vector3.ONE*size),Vector3(p.x,ground_y(p)-0.035,p.y))

static func _cost(mesh: ArrayMesh) -> int:
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	return int(float(indices.size())/3.0)

func set_season(i: int) -> void:
	_season = clampi(i,0,3)
	if _material != null:
		_material.set_shader_parameter(&"season_tint",GROUND.SEASONS[_season])

## Idempotent. Each sector shares one prototype, allowing frustum and range
## culling without a draw for every stem. No per-frame script work is required.
func setup() -> void:
	if _material != null:
		return
	if _meshes.is_empty():
		for low in [false,true]:
			for kind in 4:
				_meshes.append(mesh_for(kind,low))
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	set_season(_season)
	var costs: Array[int] = []
	for mesh: ArrayMesh in _meshes:
		costs.append(_cost(mesh))
	var groups := {}
	var used: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 240823
	for i in POCKETS.size():
		var site: Vector3 = POCKETS[i]
		var centre := Vector2(site.x,site.y)
		var heading := float(i)*2.39996+0.34
		var along := Vector2(cos(heading),sin(heading))
		var across := Vector2(-along.y,along.x)
		for j in 3:
			var kind := int(site.z) if j == 0 else ((FERN if j == 1 else FIDDLE) if int(site.z) >= ROSE else (ROSE if j == 2 and i%4 == 0 else FERN))
			var offset := Vector2.ZERO if j == 0 else along*(0.83+0.27*j)*(1.0 if j == 1 else -1.0)+across*(0.48 if j == 1 else 0.68)
			var p := centre+offset
			var size := rng.randf_range(0.82,1.12) if j == 0 else rng.randf_range(0.67,0.94)
			var radius := float(REACH[kind])*size
			if not clear(p,radius):
				continue
			var apart := true
			for prior: Vector3 in used:
				if p.distance_to(Vector2(prior.x,prior.y)) < 0.59*(radius+prior.z):
					apart = false
					break
			if not apart:
				continue
			var distant := p.distance_to(Vector2(108.0,-37.5)) > DETAIL_RANGE
			var proto := kind+(LOW_DETAIL if distant else 0)
			if _triangles+costs[proto] > MAX_TRIANGLES:
				continue
			used.append(Vector3(p.x,p.y,radius))
			var key := Vector3i(floori((p.x-97.0)/SECTOR),floori((p.y+54.0)/SECTOR),proto)
			if not groups.has(key):
				groups[key] = []
			var pose := frame(p,size,heading+rng.randf_range(-0.55,0.55)+float(j)*1.1)
			groups[key].append(pose)
			_frames.append({"point":p,"kind":kind,"prototype":proto,"radius":radius,"frame":pose})
			_triangles += costs[proto]
	for key: Vector3i in groups:
		var poses: Array = groups[key]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _meshes[key.z]
		instances.instance_count = poses.size()
		for i in poses.size():
			instances.set_instance_transform(i,poses[i])
		var draw := MultiMeshInstance3D.new()
		draw.name = "Thicket_%d_%d_%d" % [key.x,key.y,key.z]
		draw.multimesh = instances
		draw.material_override = _material
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.visibility_range_end = DRAW_RANGE
		draw.visibility_range_end_margin = 2.0
		add_child(draw)
		_batches.append(draw)

func frames() -> Array[Dictionary]:
	return _frames.duplicate(true)

func triangles() -> int:
	return _triangles
