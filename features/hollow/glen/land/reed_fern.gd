extends Node3D
## Low fern fans and berry buds on the two banks of the nursery reach.
## All positions are route-local. No collision or interaction is added.

const S := preload("res://features/hollow/glen/land/sculpt.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const STREAM := preload("res://features/hollow/glen/land/stream_dressing.gd")
const REEDS := preload("res://features/hollow/glen/land/reed_bank.gd")
const SURFACE := preload("res://features/hollow/glen/land/shore_blossoms.gdshader")

const LIMIT := 78000
const FERN := 0
const FIDDLE := 1
const BERRIES := 2
const DEEP := Color("526832")
const LEAF := Color("859b41")
const SUN := Color("bbc154")
const STEM := Color("829143")
const GOLD := Color("c4a34a")
const BLUSH := Color("c77464")
const RIPE := Color("e4a477")

## Each pocket is a z coordinate, distance behind the actual water edge and
## leading habit. Negative pockets are on the west bank, seen from the dock.
## The eastern pockets sit behind the existing line of small flowers.
const WEST := [
	Vector3(-35.15,0.63,1), Vector3(-34.44,0.27,0),
	Vector3(-33.83,0.54,2), Vector3(-33.23,0.24,1),
	Vector3(-32.63,0.69,0), Vector3(-31.73,0.29,2),
	Vector3(-31.10,0.52,0),
]
const EAST := [
	Vector3(-34.83,1.28,1), Vector3(-34.05,1.40,2), Vector3(-33.34,1.32,0),
]

static var _meshes: Array[ArrayMesh] = []
var _material: ShaderMaterial
var _season := 0
var _frames: Array[Dictionary] = []
var _triangles := 0

## Alpha identifies leaf, stem and berry to the existing shore material.
static func _tone(c: Color, tissue: float) -> Color:
	var l := c.srgb_to_linear()
	return Color(l.r,l.g,l.b,tissue)

static func _stem(out: S.Surface, points: PackedVector3Array, radii: PackedFloat32Array,
		tint: Color, tissue: float, sides := 5) -> void:
	var last := -1
	var side := Vector3.RIGHT
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		side = side.slide(tangent).normalized()
		if side.length_squared() < 0.1:
			side = Vector3.UP.slide(tangent).normalized()
		var up := tangent.cross(side).normalized()
		var row := out.count
		for j in sides:
			var a := TAU*float(j)/sides
			out.vertex(points[i]+(side*cos(a)+up*sin(a))*radii[i],
				Vector2(float(j)/sides,float(i)/float(points.size()-1)),_tone(tint,tissue))
		if last >= 0:
			for j in sides:
				var k := (j+1)%sides
				out.quad(last+j,last+k,row+k,row+j)
		last = row

## A pinna has a raised midrib, shallow scallops and a turned tip. The two
## surfaces meet at the margin so the frond holds its shape from below too.
static func _pinna(out: S.Surface, root: Vector3, reach: Vector3,
		width: float, tint: Color) -> void:
	var across := Vector3.UP.cross(reach).normalized()
	var normal := reach.normalized().cross(across).normalized()
	var last := -1
	for i in 6:
		var t := float(i)/5.0
		var w := width*maxf(0.012,pow(maxf(0.0,sin(PI*t)),0.62))
		w *= 1.0+0.10*sin(t*PI*4.0)
		var centre := root+reach*t+Vector3.UP*width*(0.56*sin(PI*t)-0.38*t*t*t)
		var row := out.count
		for j in 3:
			var u := float(j)-1.0
			var p := centre+across*(u*w)+normal*(w*(0.23-0.29*u*u))
			var c := tint.lerp(SUN,0.12+0.53*t*t+0.035*(1.0-absf(u)))
			out.vertex(p,Vector2(u,t),_tone(c,0.0))
		# A shallow underside meets the same rolled edge. It remains visible
		# from the water-level camera without becoming a flat leaf card.
		for j in 3:
			var u := float(j)-1.0
			var p := centre+across*(u*w)+normal*(w*(-0.12+0.06*u*u))
			var c := tint.lerp(SUN,0.10+0.40*t*t).darkened(0.09)
			out.vertex(p,Vector2(u,t),_tone(c,0.0))
		if last >= 0:
			for j in 2:
				out.quad(last+j,row+j,row+j+1,last+j+1)
				out.quad(last+3+j,last+4+j,row+4+j,row+3+j)
		last = row

static func _frond(t: float, spread: float, length: float, height: float) -> Vector3:
	return Vector3(spread*t*t, -0.030+height*sin(PI*0.77*t),
		length*(0.18*t+0.82*t*t))

static func _fan(out: S.Surface, curled: bool) -> void:
	var count := 5 if curled else 6
	for j in count:
		var u := (float(j)/float(count-1))*2.0-1.0
		var spread := 0.25*u
		var length := 0.28*(1.0-0.27*absf(u))
		var height := 0.34*(1.0-0.24*absf(u))+0.020*sin(float(j)*2.4)
		var pts := PackedVector3Array()
		var rs := PackedFloat32Array()
		for k in 11:
			var t := float(k)/10.0
			pts.append(_frond(t,spread,length,height))
			rs.append(lerpf(0.008,0.0015,t))
		_stem(out,pts,rs,STEM.lerp(GOLD,0.25),0.22)
		for k in 6:
			var t := lerpf(0.23,0.86,float(k)/5.0)
			var reach := (0.038+0.033*sin(PI*float(k)/5.0))*(1.0-0.20*absf(u))
			for hand: float in [-1.0,1.0]:
				var p := _frond(t+hand*0.008,spread,length,height)
				var axis := Vector3(hand*reach,reach*0.14,reach*(0.50+0.13*t))
				_pinna(out,p,axis,reach*0.26,DEEP.lerp(LEAF,0.48+0.38*t))
		_pinna(out,_frond(0.86,spread,length,height),
			Vector3(spread*0.16,-0.012,length*0.18),0.015,LEAF)
	if curled:
		for hand: float in [-1.0,1.0]:
			var pts := PackedVector3Array([Vector3(hand*0.018,-0.032,0),
				Vector3(hand*0.034,0.115,0.034)])
			var rs := PackedFloat32Array([0.008,0.006])
			for k in 23:
				var t := float(k)/22.0
				var a := -PI*0.5+TAU*1.12*t
				var r := lerpf(0.050,0.005,t)
				pts.append(Vector3(hand*0.039+r*cos(a),0.206+r*sin(a),0.070))
				rs.append(lerpf(0.006,0.002,t))
			_stem(out,pts,rs,SUN.lerp(GOLD,0.22),0.22,6)

static func _berry(out: S.Surface, at: Vector3, radius: float, tint: Color) -> void:
	var last := -1
	for i in 7:
		var t := float(i)/6.0
		var phi := 0.008+(PI-0.016)*t
		var row := out.count
		for j in 9:
			var a := TAU*float(j)/9.0
			var lobe := 1.0+0.035*cos(5.0*a)
			var p := at+Vector3(cos(a)*sin(phi)*lobe,0.94*cos(phi),sin(a)*sin(phi)*lobe)*radius
			out.vertex(p,Vector2(float(j)/9.0,t),
				_tone(tint.lerp(RIPE,0.18*(1.0-t)),0.77))
		if last >= 0:
			for j in 9:
				var k := (j+1)%9
				out.quad(last+j,last+k,row+k,row+j)
		last = row
	# A few shallow seed marks catch the light on each unopened berry.
	for j in 5:
		var a := TAU*(float(j)+0.17)/5.0
		var n := Vector3(cos(a),0.14*sin(a*2.0)-0.12,sin(a)).normalized()
		var u := Vector3.UP.cross(n).normalized()
		var v := n.cross(u).normalized()
		var centre := at+n*radius*0.984
		var prev := -1
		for row in 4:
			var phi := 0.01+(PI-0.02)*float(row)/3.0
			var start := out.count
			for k in 5:
				var b := TAU*float(k)/5.0
				var p := centre+n*cos(phi)*radius*0.055
				p += (u*cos(b)*0.09+v*sin(b)*0.16)*sin(phi)*radius
				out.vertex(p,Vector2(float(k)/5.0,float(row)/3.0),_tone(GOLD.lerp(tint,0.34),0.77))
			if prev >= 0:
				for k in 5:
					var m := (k+1)%5
					out.quad(prev+k,prev+m,start+m,start+k)
			prev = start
	# Five little sepals turn up around the berry's shoulder.
	for j in 5:
		var a := TAU*float(j)/5.0
		var d := Vector3(cos(a),0,sin(a))
		_pinna(out,at+Vector3.UP*radius*0.71,d*radius*0.95+Vector3.UP*radius*0.26,
			radius*0.24,LEAF)

static func _berries(out: S.Surface) -> void:
	for j in 4:
		var a := float(j)*2.39996+0.4
		var d := Vector3(cos(a),0,sin(a))
		_pinna(out,Vector3.DOWN*0.03,d*0.10+Vector3.UP*0.077,0.036,DEEP.lerp(LEAF,0.56))
		var at := Vector3(d.x*0.085,0.13+0.032*float(j),0.09+d.z*0.045)
		var pts := PackedVector3Array([Vector3.DOWN*0.027,d*0.028+Vector3.UP*0.075,at])
		_stem(out,pts,PackedFloat32Array([0.006,0.004,0.0025]),STEM,0.22)
		_berry(out,at,0.021+0.003*float(j%2),BLUSH.lerp(GOLD,0.18*float(j%3)))

static func mesh_for(kind: int) -> ArrayMesh:
	var out := S.Surface.new()
	if kind == BERRIES:
		_berries(out)
	else:
		_fan(out,kind == FIDDLE)
	return out.finish(null)

static func ground_y(p: Vector2) -> float:
	return maxf(STREAM._ground_y(p),maxf(REEDS._hero_y(p,0),REEDS._hero_y(p,1)))

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func _gap(p: Vector2, a: Vector2, b: Vector2) -> float:
	if a.distance_squared_to(b) < 0.000001:
		return p.distance_to(a)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

## Includes the whole plant, not just its root. The footways, boat, tied reeds,
## bridge approaches and close camera rays remain clear.
static func clear(p: Vector2, radius: float, height: float) -> bool:
	if not p.is_finite() or radius < 0.0 or height < 0.0:
		return false
	if p.y-radius < -36.4 or p.y+radius > -30.6 or REEDS._near_tie(p,radius+0.08):
		return false
	for z: float in MAP.BRIDGE_Z:
		if absf(p.y-z) < 1.15+radius:
			return false
	for i in 2:
		var path := LANE.approach(i)
		for j in path.size()-1:
			if _gap(p,_xz(path[j]),_xz(path[j+1])) < 0.42+radius:
				return false
	if p.y >= LANE.END_Z-LANE.HALF_LENGTH-radius and p.y <= LANE.START_Z+LANE.HALF_LENGTH+radius:
		if absf(p.x-MAP.stream_x(p.y)) < LANE.HALF_WIDTH+0.20*MAP.stream_width(p.y)+radius+0.05:
			return false
	var floor_y := ground_y(p)-0.012
	for i in 17:
		var view := LANE.camera_mark(float(i)/16.0)
		var a: Vector3 = view.eye
		var b: Vector3 = view.aim
		var ax := _xz(a)
		var delta := _xz(b)-ax
		var t := clampf((p-ax).dot(delta)/maxf(delta.length_squared(),0.00001),0.0,1.0)
		var ray := a.lerp(b,t)
		if p.distance_to(_xz(ray)) < radius+0.06 and \
				ray.y > floor_y-0.04 and ray.y < floor_y+height+0.06:
			return false
	return true

func set_season(i: int) -> void:
	_season = clampi(i,0,3)
	if _material != null:
		_material.set_shader_parameter(&"season",_season)

func setup() -> void:
	if _material != null:
		return
	if _meshes.is_empty():
		for kind in 3:
			_meshes.append(mesh_for(kind))
	_material = ShaderMaterial.new()
	_material.shader = SURFACE
	set_season(_season)
	var costs: Array[int] = []
	for mesh: ArrayMesh in _meshes:
		var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		costs.append(int(float(indices.size())/3.0))
	var groups: Array = [[],[],[]]
	var accepted: Array[Vector3] = []
	for side: float in [-1.0,1.0]:
		var pockets: Array = WEST if side < 0.0 else EAST
		for i in pockets.size():
			var pocket: Vector3 = pockets[i]
			for j in 3:
				var z := pocket.x+float([0.0,-0.18,0.21][j])
				var inset := pocket.y+float([0.0,0.08,-0.05][j])
				var x := STREAM._edge_x(z,side)+side*inset
				var p := Vector2(x,z)
				var kind := int(pocket.z) if j == 0 else (
					BERRIES if j == 2 and i%3 == 0 else (FIDDLE if j == 1 and i%2 == 0 else FERN))
				var scale_value := 0.78+0.20*(0.5+0.5*sin(float(i)*2.4+float(j)*1.8+side))
				var radius := 0.41*scale_value
				if not clear(p,radius,0.38*scale_value) or _triangles+costs[kind] > LIMIT:
					continue
				var separate := true
				for q: Vector3 in accepted:
					if p.distance_to(Vector2(q.x,q.y)) < 0.12:
						separate = false
						break
				if not separate:
					continue
				accepted.append(Vector3(p.x,p.y,radius))
				var turn := atan2(-side,0.0)+0.28*sin(float(i)*2.1+float(j)*2.4)
				var frame := Transform3D(Basis(Vector3.UP,turn).scaled_local(Vector3.ONE*scale_value),
					Vector3(p.x,ground_y(p)-0.012,p.y))
				groups[kind].append(frame)
				_frames.append({"point":p,"radius":radius,"height":0.38*scale_value,
					"kind":kind,"frame":frame,"side":side})
				_triangles += costs[kind]
	for kind in 3:
		var poses: Array = groups[kind]
		if poses.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _meshes[kind]
		batch.instance_count = poses.size()
		for i in poses.size():
			batch.set_instance_transform(i,poses[i])
		var draw := MultiMeshInstance3D.new()
		draw.name = "BankFern%d" % kind
		draw.multimesh = batch
		draw.material_override = _material
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.visibility_range_end = 15.0
		draw.visibility_range_end_margin = 1.0
		add_child(draw)

func frames() -> Array[Dictionary]:
	return _frames.duplicate(true)

func triangles() -> int:
	return _triangles
