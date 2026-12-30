extends RefCounted
## Sculpted woodland beyond the Rainwater Hollow walk. All coordinates are in
## route space. The walk, work patch and camera marks are owned by reach_map.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GREEN := Color("668a32")
const GOLD := Color("a9b747")
const DEEP := Color("435f29")

## A broad, rolling rise behind the glade. It stays below the existing floor
## around every approach, then rises behind the far trees.
static func ridge_weight(p: Vector2) -> float:
	var east := smoothstep(116.2, 124.0, p.x)
	var north := 1.0-smoothstep(-57.0, -50.1, p.y)
	var south := smoothstep(-23.0, -16.0, p.y)
	return maxf(east, maxf(north, south))*smoothstep(98.0, 104.0, p.x)

static func ridge_height(p: Vector2) -> float:
	var rise := 3.35 + 0.66*sin(p.x*0.30+p.y*0.19) + 0.47*cos(p.y*0.37-p.x*0.14)
	return MAP.turf_height(p) - 0.22 + ridge_weight(p)*(0.22+rise)

static func floor_at(p: Vector2, inset := 0.0) -> Vector3:
	return Vector3(p.x, maxf(MAP.turf_height(p), ridge_height(p))+inset, p.y)

## The near edge is buried in the old terrain. The wide mesh makes a curved
## hillside, not a vertical boundary behind the trunks.
static func ridge(s: SCULPT) -> void:
	const NX := 32
	const NZ := 43
	var first := s.moss.count
	for i in NX+1:
		for j in NZ+1:
			var p := Vector2(lerpf(98.0, 146.0, float(i)/NX), lerpf(-69.0, -7.0, float(j)/NZ))
			s.moss.vertex(Vector3(p.x, ridge_height(p), p.y), Vector2(p.x, p.y))
	for i in NX:
		for j in NZ:
			var a := first+i*(NZ+1)+j
			s.moss.quad(a, a+NZ+1, a+NZ+2, a+1)

## Ground-following cushions have several shallow lobes and disappear into
## the soil. Their rims remain seated even where the bank changes slope.
static func mound(s: SCULPT, centre: Vector2, size: Vector2, height: float, phase: float) -> void:
	const RINGS := 6
	const SIDES := 16
	var previous := -1
	for i in RINGS+1:
		var r := 0.001+0.999*float(i)/RINGS
		var start := s.moss.count
		for j in SIDES:
			var a := TAU*float(j)/SIDES
			var lobe := 1.0+0.14*sin(3.0*a+phase)+0.07*cos(5.0*a-phase*0.6)
			var q := centre+Vector2(cos(a), sin(a))*size*r*lobe
			var y := -0.065 + height*pow(maxf(0.0, 1.0-r*r), 0.74)*(1.0+0.08*r*sin(3.0*a+phase))
			s.moss.vertex(floor_at(q, y), Vector2(r, float(j)/SIDES))
		if previous >= 0:
			for j in SIDES:
				var n := (j+1)%SIDES
				s.moss.quad(previous+j, start+j, start+n, previous+n)
		previous = start

static func _stem_point(base: Vector3, lean: Vector3, height: float, t: float) -> Vector3:
	return base + lean*(t*t) + Vector3.UP*(height*t)

static func _bole_surface(base: Vector3, lean: Vector3, height: float, radius: float,
		phase: float, t: float, a: float, offset := 0.0) -> Vector3:
	var c := _stem_point(base, lean, height, t)
	c += Vector3(-lean.z, 0.0, lean.x)*0.23*sin(t*PI*1.35)
	var buttress := pow(maxf(0.0, cos(5.0*a+phase+0.40*sin(t*5.0))), 3.0)
	var flute := 1.0+0.065*sin(7.0*a+phase+t*3.0)+0.035*cos(11.0*a-t*2.0)
	var r := radius*(0.14+0.43*pow(1.0-t, 0.80)+exp(-t*9.5)*(0.16+0.70*buttress))*flute + offset
	return c+Vector3(cos(a)*r, 0.0, sin(a)*r)

## The trunk flares into unequal buttresses. Its centre bends with height and
## the flutes turn gently, so the bark stays attached through the bend.
static func _bole(s: SCULPT, base: Vector3, lean: Vector3, height: float, radius: float,
		phase: float, near: bool, distant: bool) -> void:
	var rings := 15 if near else (7 if distant else 10)
	var sides := 22 if near else (10 if distant else 14)
	var previous := -1
	for i in rings+1:
		var t := float(i)/rings
		var start := s.wood.count
		for j in sides+1:
			var a := TAU*float(j)/sides
			s.wood.vertex(_bole_surface(base, lean, height, radius, phase, t, a),
				Vector2(float(j)/sides*1.55, height*t))
		if previous >= 0:
			for j in sides:
				s.wood.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

## Moss follows the buttress surface and sinks into the bark at each edge.
static func _mantle(s: SCULPT, base: Vector3, lean: Vector3, height: float, radius: float,
		phase: float, angle: float, top: float) -> void:
	var previous := -1
	for i in 13:
		var t := float(i)/12.0
		var h := 0.025+top*t
		var width := 0.54*(0.04+pow(maxf(0.0, sin(PI*t)), 0.55))
		var centre := angle+0.22*sin(t*4.5+phase)
		var start := s.moss.count
		for j in 9:
			var u := float(j)/4.0-1.0
			var a := centre+u*width*(1.0+0.12*sin(t*16.0+phase))
			var lift := -0.018+0.060*(1.0-u*u)*sin(PI*t)
			s.moss.vertex(_bole_surface(base, lean, height, radius, phase, h, a, lift), Vector2(u, t))
		if previous >= 0:
			for j in 8:
				s.moss.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

## Soft, overlapping canopy layers have a rounded underside. The outermost
## leaflets retain a distinct heart shape instead of ending in flat cards.
static func _mass(s: SCULPT, at: Vector3, size: Vector3, phase: float, tint: Color,
		near: bool, distant := false) -> void:
	var rings := 7 if near else (4 if distant else 5)
	var sides := 13 if near else (8 if distant else 9)
	var previous := -1
	for i in rings+1:
		var t := float(i)/rings
		var phi := 0.006+(PI-0.012)*t
		var start := s.foliage.count
		for j in sides:
			var a := TAU*float(j)/sides
			var lobe := 1.0+0.11*sin(3.0*a+phase+phi)+0.07*cos(5.0*a-phase)
			var p := at+Vector3(cos(a)*sin(phi)*size.x*lobe, cos(phi)*size.y,
				sin(a)*sin(phi)*size.z*lobe)
			var col := tint.lerp(DEEP.srgb_to_linear(), 0.48*pow(t, 1.5))
			# UV.x is away from the leaf midrib on these distant canopy volumes.
			s.foliage.vertex(p, Vector2(0.76, 0.0), Color(col, 0.95))
		if previous >= 0:
			for j in sides:
				var n := (j+1)%sides
				s.foliage.quad(previous+j, previous+n, start+n, start+j)
		previous = start

static func _heart(s: SCULPT, root: Vector3, axis: Vector3, width: float, lift: float,
		tint: Color, sides: int) -> void:
	var side := Vector3.UP.cross(axis).normalized()
	var centre := s.foliage.vertex(root+axis*0.53+Vector3.UP*lift, Vector2(0.0, 0.53), Color(tint, 0.98))
	var previous := -1
	for ring in 2:
		var r := 0.57 if ring == 0 else 1.0
		var start := s.foliage.count
		for j in sides:
			var a := TAU*float(j)/sides
			var sn := sin(a)
			var x := sn*sn*sn*r
			var h := (13.0*cos(a)-5.0*cos(2.0*a)-2.0*cos(3.0*a)-cos(4.0*a)+17.0)/29.0
			var t := lerpf(0.53, h, r)
			var fold := lift*sin(clampf(t, 0.0, 1.0)*PI)-absf(x)*width*0.17
			s.foliage.vertex(root+axis*t+side*x*width+Vector3.UP*fold, Vector2(x, t), Color(tint, 0.82 if ring else 0.98))
		for j in sides:
			var n := (j+1)%sides
			if previous < 0:
				s.foliage.tri(centre, start+j, start+n)
			else:
				s.foliage.quad(previous+j, start+j, start+n, previous+n)
		previous = start
	var below := s.foliage.vertex(root+axis*0.53+Vector3.UP*(lift*0.80-width*0.08),
		Vector2(0.0, 0.53), Color(tint.darkened(0.18), 0.38))
	for j in sides:
		s.foliage.tri(below, previous+(j+1)%sides, previous+j)

static func tree(s: SCULPT, p: Vector2, index: int, near: bool, distant := false) -> void:
	var phase := float(index)*2.39996+0.42
	var d := Vector3(cos(phase), 0.0, sin(phase))
	var base := floor_at(p, -0.26)
	var height := 8.0+1.55*sin(phase*1.29)+0.70*cos(phase*2.1)
	var radius := 1.20+0.17*sin(phase*1.8)
	var lean := d*(0.65+0.28*sin(phase*0.7))
	_bole(s, base, lean, height*0.84, radius, phase, near, distant)
	# Root fingers disappear below the local ground and do not reach the walk.
	var root_count := 5 if near else (2 if distant else 3)
	for j in root_count:
		var a := phase+TAU*float(j)/float(root_count)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var q := p+Vector2(dir.x, dir.z)*(1.66+0.22*sin(a*2.0))
		var mid := base+dir*radius*0.86+Vector3.UP*0.44
		s.tube(s.wood, [base+Vector3.UP*0.95, mid, floor_at(q, -0.12)],
			[radius*0.32, radius*0.21, 0.018], Color.WHITE, 8 if near else (5 if distant else 6),
			2 if distant else 3, 0.12)
	if near:
		for j in 3:
			_mantle(s, base, lean, height*0.84, radius, phase,
				PI+float(j-1)*1.50+0.22*sin(phase), 0.20+0.06*float(j))
	var dark := GREEN.srgb_to_linear()
	var gold := GOLD.srgb_to_linear()
	var top := _stem_point(base, lean, height*0.84, 1.0)
	top += Vector3(-lean.z, 0.0, lean.x)*0.23*sin(PI*1.35)
	_mass(s, top+Vector3.UP*0.18, Vector3(1.18, 0.56, 1.16), phase, dark.lerp(gold, 0.67), near, distant)
	var branches := 5 if near else (3 if distant else 4)
	for j in branches:
		var a := phase+float(j)*2.39996
		var dir := Vector3(cos(a), 0.0, sin(a))
		var across := Vector3.UP.cross(dir)
		var t := 0.47+(0.11 if distant else 0.085)*j
		var start := _stem_point(base, lean, height*0.84, t)
		start += Vector3(-lean.z, 0.0, lean.x)*0.23*sin(t*PI*1.35)
		var tip := start+dir*(1.55+0.30*sin(a*1.7))+Vector3.UP*(height*(0.20-0.015*j))
		var elbow := start.lerp(tip, 0.55)-Vector3.UP*0.18+across*0.15*sin(a)
		s.tube(s.wood, [start, elbow, tip], [radius*0.27, radius*0.15, 0.045],
			Color.WHITE, 8 if near else (5 if distant else 6), 2 if distant else 3, 0.10)
		var col := dark.lerp(gold, clampf(0.37+0.08*j+0.12*sin(a), 0.0, 1.0))
		_mass(s, tip+Vector3.UP*0.20, Vector3(1.16, 0.53, 1.13)*(0.91+0.08*sin(a)), a, col, near, distant)
		if near:
			_mass(s, tip+across*0.82+Vector3.UP*0.31, Vector3(0.86, 0.41, 0.85),
				a+1.0, col.lerp(gold, 0.15), false)
		var leaf_count := 3 if near else 2
		for k in leaf_count:
			var b := a+TAU*float(k)/float(leaf_count)
			var axis := Vector3(cos(b), -0.10+0.12*sin(b), sin(b))*(0.92+0.10*sin(a))
			_heart(s, tip+Vector3.UP*0.03, axis, 0.48, 0.15, col, 12 if near else 8)

## Low, three-leaf clovers grow in groups beside the moss, with curved stems.
static func clover(s: SCULPT, base: Vector3, size: float, phase: float, tint: Color) -> void:
	var d := Vector3(cos(phase), 0.0, sin(phase))
	var joint := base+d*size*0.10+Vector3.UP*size*0.65
	s.tube(s.herbs, [base, base.lerp(joint, 0.54)-d*size*0.035, joint],
		[size*0.030, size*0.023, size*0.013], tint.darkened(0.25), 5, 2)
	for j in 3:
		var a := phase+TAU*float(j)/3.0
		var axis := Vector3(cos(a), 0.08+0.06*sin(a*1.7), sin(a))*size*0.58
		_heart(s, joint, axis, size*0.31, size*0.11, tint, 12)

## Small cupped blossoms gather at the ends of the moss beds.
static func flower(s: SCULPT, base: Vector3, size: float, phase: float, tint: Color) -> void:
	var green := GREEN.srgb_to_linear()
	var pollen := Color("e5b94f").srgb_to_linear()
	var d := Vector3(cos(phase), 0.0, sin(phase))
	var head := base+Vector3.UP*size+d*size*0.17
	s.tube(s.herbs, [base, base.lerp(head, 0.55)-d*size*0.04, head],
		[size*0.032, size*0.024, size*0.015], green, 5, 2)
	for j in 2:
		var side := Vector3.UP.cross(d)*(1.0 if j == 0 else -1.0)
		s.leaflet(base.lerp(head, 0.29+0.13*j), side*size*0.26+Vector3.UP*size*0.14,
			size*0.08, green)
	for j in 5:
		var a := phase+TAU*float(j)/5.0
		var f := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(f)
		var middle := s.herbs.vertex(head+f*size*0.20+Vector3.UP*size*0.045, Vector2.ZERO, tint)
		var previous := -1
		for ring in 2:
			var r := 0.55 if ring == 0 else 1.0
			var start := s.herbs.count
			for k in 8:
				var b := TAU*float(k)/8.0
				var along := 0.20+cos(b)*r*0.20
				var across := sin(b)*r*0.125
				var lift := 0.045+0.10*along*along+0.025*r*r
				var p := head+f*size*along+side*size*across+Vector3.UP*size*lift
				s.herbs.vertex(p, Vector2.ZERO, tint.lerp(tint.lightened(0.14), along))
			for k in 8:
				var n := (k+1)%8
				if previous < 0:
					s.herbs.tri(middle, start+k, start+n)
				else:
					s.herbs.quad(previous+k, start+k, start+n, previous+n)
			previous = start
	var centre := s.herbs.vertex(head+Vector3.UP*size*0.10, Vector2.ZERO, pollen)
	var rim := s.herbs.count
	for j in 8:
		var a := TAU*float(j)/8.0
		s.herbs.vertex(head+Vector3(cos(a), 0.035, sin(a))*size*0.09, Vector2.ZERO, pollen)
	for j in 8:
		s.herbs.tri(centre, rim+j, rim+(j+1)%8)
