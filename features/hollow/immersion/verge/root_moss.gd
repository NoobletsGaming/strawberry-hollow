extends RefCounted
## Short tufts on the existing sloping mesh. All the positions below are
## local to the willow. One small exposed stone belongs to the first clover.
const BANK := preload("res://features/hollow/immersion/rise.gd")
const STONE := Vector2(-1.015,-1.092)
const RADII := Vector3(.078,.062,.063)
const PAD := [
	Vector4(-1.078,-.979,.127,.099),
	Vector4(-1.113,-1.088,.088,.082),
	Vector4(-.025,-.979,.117,.096),
	Vector4(1.319,-.992,.076,.063),
]
const HEIGHT := [.061,.046,.054,.038]
const ROOT := Color("495729")
const GOLD := Color("aabb50")
const MOSS := Color("81923e")


static func bank(spot: Vector2) -> Vector3:
	return BANK.sample_surface(spot.x,spot.y)


# The wind scatters husks into the soft grass alongside the stone. Keep the
# same random sequence and the same landing time for each season.
static func landing(proposed: Vector3) -> Vector3:
	var side := proposed.x - STONE.x
	if absf(side)>=.186 or absf(proposed.z-STONE.y)>=.177:
		return proposed
	return BANK.sample_surface(STONE.x + (-.193 if side<0. else .193),proposed.z)


# Keep each cluster together, spreading its five fronds over the dry
# arc beside the stone. The rooted ribbon is built once, not per frame.
const ROCK_EDGE := .087
const TUFT_BASE := .122


static func spot(point: Vector2) -> Vector2:
	var away := point-STONE
	if away.length_squared()>=TUFT_BASE*TUFT_BASE:
		return point
	return STONE+(Vector2.LEFT if away.is_zero_approx() else away.normalized())*TUFT_BASE


static func beside_stone(source: Vector2, ray: Vector3, reach: float,
		height: float, width: float, curl: float) -> Vector3:
	var away := source-STONE
	if away.length_squared() > .35*.35:
		return ray
	var r := away.length()
	# The two sides of a blade are perpendicular to its normal, so their
	# combined spread is sqrt(1+.30²) times the width. Curl and gust fall
	# off as t², faster than the horizontal reach t*(.46+.54t).
	var gust := .082*(.055+height*1.05)
	var clearance := ROCK_EDGE+1.045*width+absf(curl)+gust
	var minimum := (clearance-r)/reach
	if minimum<=-1.:
		return ray
	var radial := away/r
	var heading := radial.angle_to(Vector2(ray.x,ray.z))
	var turn := acos(clampf(minimum,-1.,1.))
	var angle := radial.angle()+heading*(turn/PI)
	return Vector3(cos(angle),0.,sin(angle))


static func lay(g) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7639163
	for i in PAD.size():
		_cushion(g,i,rng)
	_pebble(g)


static func _cushion(g, i: int, rng: RandomNumberGenerator) -> void:
	const ROWS := 5
	const SIDES := 16
	var size: Vector4 = PAD[i]
	var first: int = g.points.size()
	var step: int = g.indices.size()
	var w := float(i)*1.7
	var height: float = HEIGHT[i]
	var centre := Vector2(size.x,size.y)
	var mid := bank(centre)+Vector3.UP*(height-.015)
	g.vertex(mid,Vector3.UP,Color(MOSS,.0))
	for ring in range(1,ROWS+1):
		var radius := sin(.5*PI*float(ring)/float(ROWS))
		for j in SIDES:
			var a := TAU*float(j)/float(SIDES)
			var radial := Vector2(cos(a),sin(a))
			var offset := Vector2(size.z,size.w)*radial*radius
			offset *= 1.+.083*sin(3.*a+w)+.05*cos(5.*a-w)
			var at := centre+offset
			var dome := pow(maxf(.0,1.-radius*radius),.78)
			var lift := height*dome*(1.+.09*radius*cos(a*3.+w))
			var normal := Vector3(height*radial.x*radius*1.62/size.z,
					maxf(.17,dome),height*radial.y*radius*1.62/size.w).normalized()
			var light := .14+.65*dome+.13*sin(2.*a+w)*radius
			var colour := ROOT.lerp(MOSS,light)
			var stone_shadow := 1.-smoothstep(.054,.126,at.distance_to(STONE))
			colour = colour.darkened(.24*stone_shadow)
			g.vertex(bank(at) + Vector3.UP*(lift-.015),normal,Color(colour,.0))
		_join(g,first,ring,SIDES)
	# A tuft grows from an actual triangle, including the uneven shoulder.
	var end: int = g.indices.size()
	for slot in range(step,end,3):
		if rng.randf()>.46:
			continue
		var m: int = g.indices[slot]
		var n: int = g.indices[slot+1]
		var o: int = g.indices[slot+2]
		var at: Vector3 = g.points[m]*.46+g.points[n]*.32+g.points[o]*.22
		var loc := Vector2(at.x,at.z)
		if at.y<bank(loc).y+.005 or loc.distance_to(STONE)<.093:
			continue
		var face: Vector3 = (g.normals[m]+g.normals[n]+g.normals[o]).normalized()
		var turn := rng.randf_range(0.,TAU)
		var shade := MOSS.lerp(GOLD,rng.randf_range(.23,.72))
		_sprig(g,at,face,shade,turn,rng.randf_range(.011,.022))
		_sprig(g,at,face,shade,turn+2.42,rng.randf_range(.009,.016))


static func _join(g, first: int, ring: int, sides: int) -> void:
	var start := first+1+(ring-1)*sides
	for j in sides:
		var a := start+j
		var b := start+(j+1)%sides
		if ring==1:
			g.triangle(first,a,b)
		else:
			g.quad(a-sides,a,b,b-sides)


static func _sprig(g, anchor: Vector3, face: Vector3, colour: Color, angle: float, h: float) -> void:
	var axis := Vector3(cos(angle),0.,sin(angle))
	var along := (Vector3.UP*.71+face*.49+axis*.62).normalized()
	var across := Vector3.UP.cross(axis).normalized()
	var shade := (face*.82-axis*.31+Vector3.UP*.46).normalized()
	var first: int = g.points.size()
	var base := anchor-face*.002
	var knee := anchor+along*(h*.67)
	var tip := anchor+along*h+axis*h*.21
	var span := across*(.29*h)
	g.vertex(base-span*.36,shade,Color(ROOT,.0))
	g.vertex(base+span*.36,shade,Color(ROOT,.0))
	g.vertex(knee-span,shade,Color(colour,.0))
	g.vertex(knee+span,shade,Color(colour,.0))
	g.vertex(tip,shade,Color(colour.lightened(.11),.0))
	g.quad(first,first+1,first+3,first+2)
	g.triangle(first+2,first+3,first+4)


static func _pebble(g) -> void:
	const ROWS := 10
	const SIDES := 20
	var first: int = g.points.size()
	var p := bank(STONE)+Vector3.UP*.006
	var honey := Color("af9876")
	var earth := Color("635439")
	g.vertex(p+Vector3.UP*RADII.y,Vector3.UP,honey)
	for row in range(1,ROWS+1):
		var h := 2.5*float(row)/float(ROWS)
		var r := sin(h)
		for j in SIDES:
			var a := TAU*float(j)/float(SIDES)
			var d := Vector3(cos(a)*r,cos(h),sin(a)*r)
			var soften := 1.+r*r*(.054*sin(3.*a+.7)+.021*cos(2.*a-.3))
			var axis := RADII*soften
			var pos := p+d*axis
			pos.y -= d.x*.009 + d.z*.005
			var n := (d/axis + Vector3(.112,0.,.074)*d.y/RADII.y).normalized()
			var band := 1.-smoothstep(.012,.19,absf(d.y+.27*d.x-.24*d.z-.36))
			var c := earth.lerp(honey,smoothstep(-.37,1.,d.y))
			# The damp soil darkens the foot even on the side facing the sun.
			var moist := 1.-smoothstep(.002,.023,pos.y-bank(Vector2(pos.x,pos.z)).y)
			c = c.darkened(.20*moist)
			c = c.lerp(Color("c3a779"),.055*band)
			# The final colour channel marks an inflexible stone on the
			# foliage pass. Its warm tone stays through the changing leaves.
			g.vertex(pos,n,c)
		_join(g,first,row,SIDES)
