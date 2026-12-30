extends Node3D
## Small dwellings rest on the living boughs. All coordinates are shared with
## heartwood.gd. The bridge and its two landings stay above the council sightline.

const FORM := preload("res://features/hollow/art/forms.gd")
const TILE_FINISH := preload("res://features/hollow/trail/scenery/bough_leaf.gdshader")
const FRAME_FINISH := preload("res://features/hollow/trail/scenery/bough_surface.gdshader")
const BEND := Vector3(-4.10, 6.80, -37.02)
const LOOM := Vector3(-6.88, 6.50, -34.65)
const EAST := Vector3(4.62, 7.68, -37.13)
const HIGH := Vector3(5.20, 10.16, -38.20)
const START := Vector3(-4.39, 6.83, -36.49)
const END := Vector3(-6.36, 6.53, -34.35)
const BARK := "805233"
const HAZEL := "ae7543"
const BIND := "c4a268"
const WALL := "c29a69"
const CREAM := "e4b77c"

var _stone := FORM.new()
var _glow := FORM.new()
var _tiles := FORM.new()
var _frame := Transform3D.IDENTITY
var _clock := 0.0
var _watch := -1.0
var _gaze := 0.0
var _near := false
var _actors: Array[Dictionary] = []
var _reed: Node3D
var _stored: Node3D
var _window_light: StandardMaterial3D
var _courier: Dictionary
var _air_time := 0.0

func grow() -> void:
	_dock(BEND, -0.50, false, 0)
	_dock(LOOM, 1.04, true, 1)
	_dock(EAST, 0.62, false, 2)
	_dock(HIGH, 0.20, false, 3)
	_bridge()
	var direction := START.direction_to(END)
	direction.y = 0.0
	direction = direction.normalized()
	_rack(_rack_center(0.14))
	_rack(_rack_center(0.86))
	_frame = Transform3D.IDENTITY
	var matte := ShaderMaterial.new()
	matte.shader = FRAME_FINISH
	_stone.finish(self, "HazelFramesAndClay", matte)
	var roof_paint := ShaderMaterial.new()
	roof_paint.shader = TILE_FINISH
	_tiles.finish(self, "OverlappingLeafRoofs", roof_paint)
	_window_light = StandardMaterial3D.new()
	_window_light.vertex_color_use_as_albedo = true
	_window_light.roughness = 0.65
	_window_light.emission_enabled = true
	_window_light.emission = Color("e49348")
	_window_light.emission_energy_multiplier = 0.35
	_glow.finish(self, "WindowLight", _window_light, false)
	_actors.append(_carrier("Sage", "728957", "754838", "d59a73"))
	_actors.append(_carrier("Ochre", "b37641", "503f39", "b87958"))
	_courier = _carrier("SpindleRunner", "7d807e", "493d39", "d3a279")
	_spindle(_courier.root)
	_reed = _bundle()
	add_child(_reed)
	_stored = _bundle()
	_stored.name = "ReedOnTheRack"
	add_child(_stored)
	_stored.position = _rack_center(0.86)
	_stored.rotation.y = atan2(direction.x,direction.z)
	advance(0.0)

func set_hour(hour: float) -> void:
	if not _window_light:
		return
	var sun := sin((hour-5.80)*PI/12.65)
	_window_light.emission_energy_multiplier = lerpf(0.40,0.025,smoothstep(-0.15,0.47,sun))

func _rack_center(u: float) -> Vector3:
	var d := START.direction_to(END)
	d.y = 0.0
	d = d.normalized()
	return START.lerp(END,u)-Vector3.UP*(0.065*sin(PI*u)) \
		+ Vector3.UP.cross(d)*0.26 + d*0.15 + Vector3.UP*0.25

func _point(p: Vector3) -> Vector3:
	return _frame * p

func _oval(p: Vector3, r: Vector3, ink: String, axes := Basis.IDENTITY) -> void:
	var dimensions := r
	dimensions.y *= _frame.basis.get_scale().y
	_stone.oval(_point(p), dimensions, Color(ink), _frame.basis.orthonormalized() * axes, 12, 8)

func _line(a: Vector3, m: Vector3, b: Vector3, r: float, q: float, ink: String) -> void:
	_stone.path(_point(a), _point(m), _point(b), r, q, Color(ink), 7, 7, 0.06)

func _ring(c: Vector3, rx: float, ry: float, ink: String, r: float) -> void:
	for i in 12:
		var a := TAU * float(i) / 12.0
		var b := TAU * float(i + 1) / 12.0
		var m := (a+b)*0.5
		_line(c+Vector3(rx*cos(a),ry*sin(a),0), c+Vector3(rx*cos(m),ry*sin(m),0),
			c+Vector3(rx*cos(b),ry*sin(b),0), r, r, ink)

func _lash(at: Vector3, axis: Vector3, radius: float, length: float) -> void:
	# Two turns of cord follow the joint's actual axis. All of the ties are
	# folded into the same static surface as the hazel frames.
	var along := axis.normalized()
	var across := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var around := along.cross(across).normalized()
	var pts := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in 25:
		var t := float(i)/24.0
		var a := TAU*2.25*t
		pts.append(_point(at+along*(t-0.5)*length+(across*cos(a)+around*sin(a))*radius))
		widths.append(0.0065)
	_stone.twig(pts,widths,Color(BIND),5)

func _footings(number: int) -> void:
	# The platforms are braced back to solid wood on each particular bough.
	# Their feet sit inside the living wood, even where the deck overhangs it.
	var beds := [
		[Vector3(-3.06,6.02,-37.94),Vector3(-3.66,6.38,-37.58)],
		[Vector3(-5.55,5.98,-35.24),Vector3(-6.20,6.04,-34.95)],
		[Vector3(3.82,6.71,-37.72),Vector3(4.24,7.15,-37.48)],
		[Vector3(3.30,9.30,-38.70),Vector3(4.10,9.62,-38.48)],
	]
	var inverse := _frame.affine_inverse()
	var a: Vector3 = inverse*Vector3(beds[number][0])
	var b: Vector3 = inverse*Vector3(beds[number][1])
	for z: float in [-0.37,0.42]:
		_line(Vector3(-0.55,-0.068,z),Vector3(0,-0.081,z),Vector3(0.55,-0.068,z),0.042,0.042,BARK)
		for s: float in [-1.0,1.0]:
			var top := Vector3(s*0.47,-0.07,z)
			var foot := a if top.distance_squared_to(a) < top.distance_squared_to(b) else b
			var mid := top.lerp(foot,0.54)+Vector3.UP*0.038
			_line(top,mid,foot,0.043,0.033,HAZEL)
			_lash(top.lerp(foot,0.13),foot-top,0.050,0.090)
			_lash(foot.lerp(top,0.11),foot-top,0.041,0.084)

func _dock(at: Vector3, yaw: float, workshop: bool, number: int) -> void:
	_frame = Transform3D(Basis(Vector3.UP, yaw), at)
	# A short deck is lashed to the bough, with curved braces below it.
	for i in 7:
		var x := -0.54 + float(i)*0.18
		_slat(Vector3(x,0,-0.48),Vector3(x,0,0.58),0.087,"ad7b4e" if i%2 else "9b6a43")
	_footings(number)
	# Clay-filled hazel wall panels and bent ribs. The opening faces the deck.
	# The doors are taller than a resident standing upright on the deck.
	_frame.basis = _frame.basis.scaled_local(Vector3(1,1.50,1))
	_oval(Vector3(0,0.29,-0.31),Vector3(0.51,0.29,0.07),WALL)
	for s: float in [-1.0, 1.0]:
		_oval(Vector3(s*0.47,0.29,-0.06),Vector3(0.062,0.29,0.36),WALL)
		# Shallow, curved weft follows each clay-filled side panel.
		for j in 7:
			var y := 0.11 + float(j)*0.060
			for k in 3:
				var za := -0.31 + float(k)*0.166
				var zb := za + 0.164
				var zm := (za+zb)*0.5
				var x0 := _panel_edge(y,za)
				var x1 := _panel_edge(y,zm)
				var x2 := _panel_edge(y,zb)
				_line(Vector3(s*x0,y,za),Vector3(s*x1,y+0.002,zm),Vector3(s*x2,y,zb),
					0.004,0.004,"b38759" if j%2 else "cfa877")
		for j in 3:
			var z := -0.31 + float(j)*0.25
			var bottom := Vector3(s*(_panel_edge(0.08,z)+0.006),0.08,z)
			var middle := Vector3(s*(_panel_edge(0.29,z)+0.008),0.29,z-0.012)
			var top := Vector3(s*(_panel_edge(0.50,z)+0.006),0.50,z)
			_line(bottom,middle,top,0.013,0.011,HAZEL)
			_lash(bottom.lerp(middle,0.38),Vector3.UP,0.014,0.044)
			_lash(top.lerp(middle,0.28),Vector3.UP,0.014,0.044)
		_line(Vector3(s*0.46,0.055,-0.40),Vector3(s*0.54,0.045,-0.05),
			Vector3(s*0.46,0.055,0.30),0.019,0.018,HAZEL)
	# The front panels leave a clear doorway or open workshop bay.
	for s: float in [-1.0, 1.0]:
		_oval(Vector3(s*0.35,0.28,0.28),Vector3(0.17,0.27,0.075),CREAM)
		_line(Vector3(s*0.19,0.01,0.36),Vector3(s*0.21,0.32,0.36),
			Vector3(s*0.12,0.54,0.35),0.031,0.025,HAZEL)
	if not workshop:
		_oval(Vector3(0,0.26,0.30),Vector3(0.18,0.26,0.035),"70432d")
		for i in 3:
			var x := float(i-1)*0.085
			_line(Vector3(x,0.06,0.34),Vector3(x,0.26,0.35),Vector3(x*0.85,0.46,0.34),
				0.006,0.005,HAZEL)
		_oval(Vector3(0.11,0.25,0.36),Vector3.ONE*0.023,BIND)
	else:
		# A small loom waits in the open bay, with the reed rack beside it.
		for s: float in [-1.0,1.0]:
			# The tied curtains leave the loom and the light unobstructed.
			_oval(Vector3(s*0.18,0.38,0.33),Vector3(0.044,0.145,0.022),"bb7858")
			for j in 3:
				var x := s*(0.15+float(j)*0.027)
				_line(Vector3(x,0.50,0.352),Vector3(x+s*0.014,0.38,0.358),
					Vector3(s*0.19,0.27,0.350),0.004,0.003,"d29a70")
			_line(Vector3(s*0.15,0.29,0.355),Vector3(s*0.19,0.28,0.36),
				Vector3(s*0.22,0.29,0.355),0.009,0.007,BIND)
			_line(Vector3(s*0.13,0.05,0.19),Vector3(s*0.13,0.22,0.17),
				Vector3(s*0.13,0.41,0.15),0.022,0.022,HAZEL)
		_line(Vector3(-0.15,0.39,0.15),Vector3(0,0.39,0.15),Vector3(0.15,0.39,0.15),0.02,0.02,BIND)
		for i in 6:
			var x := -0.10 + float(i)*0.04
			_line(Vector3(x,0.13,0.18),Vector3(x,0.26,0.18),Vector3(x,0.39,0.15),0.004,0.004,CREAM)
	# Recessed amber portholes, hazel rims and crossed mullions.
	for s: float in [-1.0,1.0]:
		var p := Vector3(s*0.36,0.36,0.355)
		_glow.oval(_point(p),Vector3(0.088,0.1395,0.020),Color("d99550"),
			_frame.basis.orthonormalized(),14,8)
		_ring(p+Vector3(0,0,0.012),0.094,0.10,HAZEL,0.012)
		_line(p+Vector3(-0.07,0,0.02),p+Vector3(0,0,0.023),p+Vector3(0.07,0,0.02),0.009,0.009,BARK)
		_line(p+Vector3(0,-0.08,0.02),p+Vector3(0,0,0.023),p+Vector3(0,0.08,0.02),0.009,0.009,BARK)
	_roof(number)
	_gable(0.49,1.0)
	_gable(-0.48,-1.0)

func _panel_edge(y: float, z: float) -> float:
	var dy := (y-0.29)/0.29
	var dz := (z+0.06)/0.36
	return 0.47 + 0.063*sqrt(maxf(0.0,1.0-dy*dy-dz*dz))

func _gable(z: float, facing: float) -> void:
	# Close the end of the arched roof with a recessed clay panel. The
	# hazel spokes hold its edge under the overlapping leaf scales.
	var n := (_frame.basis.inverse().transposed()*Vector3(0,0,facing)).normalized()
	var ink := Color(WALL).srgb_to_linear()
	var start := _stone.vertices.size()
	_stone.put(_point(Vector3(0,0.54,z)),n,ink)
	for i in 13:
		var a := PI*float(i)/12.0
		_stone.put(_point(Vector3(0.54*cos(a),0.54+0.37*sin(a),z)),n,ink)
		if i > 0:
			_stone.triangles.append(start)
			_stone.triangles.append(start+i)
			_stone.triangles.append(start+i+1)
	# The clay over the woven backing retains a few short trowel marks. The
	# bent top rail and the sill cover the panel's edges.
	for row in 6:
		var y := 0.559 + row * 0.054
		var h := (y - 0.54) / 0.37
		var reach := 0.522 * sqrt(maxf(0.0, 1.0 - h*h))
		for part in 5:
			var t0 := (float(part) + 0.07 + 0.04*sin(row*2.1+part)) / 5.0
			var t1 := minf(0.99, t0 + 0.13 + 0.045*sin(part*2.3+row))
			var a := Vector3(lerpf(-reach,reach,t0),y,z+facing*0.003)
			var b := Vector3(lerpf(-reach,reach,t1),y+0.003*sin(part+row),z+facing*0.003)
			_line(a,a.lerp(b,0.5)+Vector3.UP*0.002,b,0.0030,0.0014,
				"b48c5f" if (row+part)%2 else "c3a071")
	for i in 18:
		var a := PI*float(i)/18.0
		var b := PI*float(i+1)/18.0
		var m := (a+b)*0.5
		var p0 := Vector3(0.525*cos(a),0.54+0.359*sin(a),z+facing*0.009)
		var pm := Vector3(0.525*cos(m),0.54+0.359*sin(m),z+facing*0.009)
		var p1 := Vector3(0.525*cos(b),0.54+0.359*sin(b),z+facing*0.009)
		_line(p0,pm,p1,0.012,0.012,HAZEL)
	_line(Vector3(-0.53,0.54,z+facing*0.011),Vector3(0,0.538,z+facing*0.011),
		Vector3(0.53,0.54,z+facing*0.011),0.013,0.013,HAZEL)
	for a: float in [PI*0.25, PI*0.50, PI*0.75]:
		var p := Vector3(0.51*cos(a),0.54+0.35*sin(a),z+facing*0.009)
		var base := Vector3(0,0.54,z+facing*0.009)
		_line(base,base.lerp(p,0.55),p,0.014,0.010,HAZEL)
	_oval(Vector3(0,0.551,z+facing*0.025),Vector3(0.024,0.022,0.012),BIND)

func _slat(a: Vector3, b: Vector3, half_width: float, ink: String) -> void:
	# Split hazel boards have flat tops, softened edges and visible cut ends.
	var along := a.direction_to(b)
	var side := Vector3.UP.cross(along).normalized()
	var w := half_width
	var h := 0.023
	var bevel := 0.007
	var outline := [Vector2(-w+bevel,h),Vector2(w-bevel,h),Vector2(w,h-bevel),
		Vector2(w,-h+bevel),Vector2(w-bevel,-h),Vector2(-w+bevel,-h),
		Vector2(-w,-h+bevel),Vector2(-w,h-bevel)]
	var norms := [Vector2(-0.10,1),Vector2(0.10,1),Vector2(1,0.15),Vector2(1,-0.15),
		Vector2(0.10,-1),Vector2(-0.10,-1),Vector2(-1,-0.15),Vector2(-1,0.15)]
	var color := Color(ink).srgb_to_linear()
	for k in 5:
		var u := float(k)/4.0
		var c := a.lerp(b,u)-Vector3.UP*h
		var round_end := 0.95 if k == 0 or k == 4 else 1.0
		for j in 9:
			var index := j%8
			var xy: Vector2 = outline[index]
			var normal: Vector2 = norms[index]
			var p := c+side*xy.x*round_end+Vector3.UP*xy.y
			var n := (side*normal.x+Vector3.UP*normal.y).normalized()
			_stone.put(_point(p),(_frame.basis.inverse().transposed()*n).normalized(),color,Vector2(float(j)/8.0,u))
		if k > 0:
			_stone.connect_strip(_stone.vertices.size()-18,8)
	for end: int in [0,1]:
		var c := (a if end == 0 else b)-Vector3.UP*h
		var n := -along if end == 0 else along
		var norm := (_frame.basis.inverse().transposed()*n).normalized()
		var first := _stone.vertices.size()
		_stone.put(_point(c),norm,color.darkened(0.13))
		for j in 9:
			var xy: Vector2 = outline[j%8]
			_stone.put(_point(c+side*xy.x*0.95+Vector3.UP*xy.y),norm,color.darkened(0.13))
			if j > 0:
				_stone.triangles.append(first)
				_stone.triangles.append(first+j)
				_stone.triangles.append(first+j+1)
	for j in 2:
		var offset := side*(w*(-0.43 if j == 0 else 0.44))
		var p := a.lerp(b,0.12+0.08*j)+offset+Vector3.UP*0.001
		var q := a.lerp(b,0.49)+offset+side*0.008+Vector3.UP*0.002
		var r := a.lerp(b,0.88-0.11*j)+offset+Vector3.UP*0.001
		_line(p,q,r,0.0018,0.0007,"c2915c" if j == 0 else "785135")

func _tile(half: int, layer: int, col: int, u: float, v: float) -> Vector3:
	var sign_dir := 1.0 if half == 0 else -1.0
	var start := float(layer)*PI/8.0 if half == 0 else PI-float(layer)*PI/8.0
	var seed := float(col)*2.71+float(layer)*1.93+float(half)*2.17
	var corner := pow(absf(2.0*v-1.0),2.0)*(0.093+0.019*sin(seed))
	var a := start+sign_dir*(u*PI/8.0*1.17 + (corner+0.016*sin(seed*1.7))*(1.0-u))
	var z := -0.54+(float(col)+v*1.12)*0.214+(0.024 if layer%2 else 0.0) + 0.004*sin(seed)
	var lip := 0.013+0.025*(1.0-u)+0.012*sin(PI*u)*sin(PI*v)
	return Vector3((0.57+lip)*cos(a),0.54+(0.39+lip)*sin(a),z)

func _roof_under() -> void:
	# The reed mat under the shingles closes the gaps between the leaves.
	var nframe := _frame.basis.inverse().transposed()
	var ink := Color("806443").srgb_to_linear()
	for i in 25:
		var a := PI*float(i)/24.0
		var n := Vector3(cos(a)/0.55,sin(a)/0.38,0).normalized()
		for z: float in [-0.555,0.605]:
			var p := Vector3(0.552*cos(a),0.54+0.380*sin(a),z)
			_stone.put(_point(p),(nframe*n).normalized(),ink,Vector2(float(i)/24.0,z))
		if i > 0:
			_stone.connect_strip(_stone.vertices.size()-4,1)
	for side: float in [-1.0,1.0]:
		_line(Vector3(side*0.55,0.535,-0.55),Vector3(side*0.56,0.522,0.02),
			Vector3(side*0.55,0.535,0.61),0.019,0.016,HAZEL)
		for z: float in [-0.38,0.02,0.40]:
			_line(Vector3(side*0.45,0.50,z),Vector3(side*0.51,0.53,z),
				Vector3(side*0.56,0.54,z),0.015,0.011,BARK)

func _tile_lip(half: int, layer: int, col: int, ink: Color) -> void:
	# A leaf's cut edge has a narrow underside. It casts a shadow over the
	# following course instead of reading as one smooth barrel roof.
	var nframe := _frame.basis.inverse().transposed()
	var start := _tiles.vertices.size()
	for i in 7:
		var v := float(i)/6.0
		var p := _tile(half,layer,col,0.0,v)
		var inward := Vector3(p.x/0.57,(p.y-0.54)/0.39,0).normalized()
		var tangent := (_tile(half,layer,col,0.005,v)-p).normalized()
		var normal := (nframe * -tangent).normalized()
		_tiles.put(_point(p),normal,ink.darkened(0.13),Vector2(v,0.0))
		_tiles.put(_point(p-inward*(0.011+0.003*sin(v*PI))),normal,ink.darkened(0.30),Vector2(v,0.0))
		if i > 0:
			_tiles.connect_strip(start+2*(i-1),1)

func _flue(side: float) -> void:
	# A little clay vent rises through the roof and bears on the ridge frame.
	var at := Vector3(side*0.23,0.84,-0.22)
	var top := at+Vector3(0,0.23,-0.018)
	_line(at,at.lerp(top,0.53),top,0.051,0.041,"a16f4d")
	_oval(top-Vector3.UP*0.002,Vector3(0.049,0.016,0.049),"bd9265")
	_oval(top+Vector3.UP*0.010,Vector3(0.033,0.006,0.033),"614832")
	for s: float in [-1.0,1.0]:
		_line(at+Vector3(s*0.039,0.02,0),at+Vector3(s*0.043,0.06,-0.003),
			at+Vector3(s*0.039,0.10,-0.006),0.003,0.002,HAZEL)

func _roof(number: int) -> void:
	var inks := ["718e48","a18d4e","a8644b","77934f"]
	var base := Color(inks[number])
	_roof_under()
	for half in 2:
		for layer in 4:
			for col in 5:
				var colour := base.lightened(0.016*float((half*7+layer*3+col*5)%5))
				for j in 6:
					var u := float(j)/5.0
					for i in 6:
						var v := float(i)/5.0
						var p := _tile(half,layer,col,u,v)
						var n := Vector3(p.x/0.57,(p.y-0.54)/0.39,0).normalized()
						var normal := (_frame.basis.inverse().transposed()*n).normalized()
						var tint := colour
						tint = tint.darkened(0.14*(1.0-u)*(1.0-u)).srgb_to_linear()
						_tiles.put(_point(p),normal,tint,Vector2(v,u))
					if j > 0:
						_tiles.connect_strip(_tiles.vertices.size()-12,5)
				_tile_lip(half,layer,col,colour.srgb_to_linear())
	for z: float in [-0.53,0.57]:
		for i in 8:
			var a := float(i)*PI/8.0
			var b := float(i+1)*PI/8.0
			var m := (a+b)*0.5
			_line(Vector3(0.58*cos(a),0.54+0.41*sin(a),z),Vector3(0.58*cos(m),0.54+0.41*sin(m),z),
				Vector3(0.58*cos(b),0.54+0.41*sin(b),z),0.020,0.020,HAZEL)
	_line(Vector3(0,0.965,-0.55),Vector3(0,0.972,0),Vector3(0,0.965,0.60),0.025,0.021,HAZEL)
	if number == 2 or number == 3:
		_flue(-1.0 if number == 2 else 1.0)

func _bridge() -> void:
	_frame = Transform3D.IDENTITY
	var side := Vector3.UP.cross(START.direction_to(END)).normalized()
	for i in 19:
		var u := float(i)/18.0
		var p := START.lerp(END,u) - Vector3.UP*(0.065*sin(PI*u))
		_slat(p-side*0.30,p+side*0.30,0.073,"ad7a49" if i%2 else "91613a")
	for s: float in [-1.0,1.0]:
		var a := START+side*s*0.29
		var b := END+side*s*0.29
		_line(a, (a+b)*0.5-Vector3.UP*0.14,b,0.032,0.032,BARK)
		_line(a+Vector3.UP*0.43,(a+b)*0.5+Vector3.UP*0.31,b+Vector3.UP*0.43,
			0.018,0.018,BIND)
		_line(a+Vector3.UP*0.23,(a+b)*0.5+Vector3.UP*0.12,b+Vector3.UP*0.23,
			0.013,0.013,BIND)
		for u: float in [0.0,0.33,0.67,1.0]:
			var p := a.lerp(b,u) - Vector3.UP*(0.065*sin(PI*u))
			# The post ends on the same Bezier curve as the upper rope.
			var rail := a.lerp(b,u)+Vector3.UP*(0.43-0.24*u*(1.0-u))
			_line(p-Vector3.UP*0.035,p.lerp(rail,0.5),rail+Vector3.UP*0.018,0.023,0.017,HAZEL)
			_lash(rail,Vector3.UP,0.023,0.066)
			_lash(p+Vector3.UP*0.016,Vector3.UP,0.029,0.075)

func _rack(c: Vector3) -> void:
	var d := START.direction_to(END)
	d.y = 0.0
	d = d.normalized()
	for s: float in [-1.0, 1.0]:
		var p := c + d*s*0.36 - Vector3.UP*0.25
		_line(p,p+Vector3.UP*0.19,p+Vector3.UP*0.28,0.026,0.018,HAZEL)
		_line(p+Vector3.UP*0.22,p+Vector3.UP*0.27+d*0.035,
			p+Vector3.UP*0.31+d*0.056,0.015,0.008,BIND)
		_line(p+Vector3.UP*0.05,p+d*s*0.12+Vector3.UP*0.03,
			p+d*s*0.16,0.023,0.018,BARK)

func _carrier(label: String, cloth: String, hair: String, skin: String) -> Dictionary:
	var root := Node3D.new()
	root.name = label
	add_child(root)
	var body := FORM.new()
	body.oval(Vector3(0,0.36,0),Vector3(0.095,0.14,0.071),Color(cloth),Basis.IDENTITY,16,10,0.18)
	body.oval(Vector3(0,0.265,0),Vector3(0.112,0.055,0.079),Color(cloth),Basis.IDENTITY,16,9,0.27)
	body.oval(Vector3(0,0.292,0),Vector3(0.102,0.014,0.078),Color("a78653"),Basis.IDENTITY,16,7)
	body.oval(Vector3(0,0.465,0),Vector3(0.059,0.025,0.053),Color("c9ad75"),Basis.IDENTITY,14,7)
	body.oval(Vector3(0,0.40,-0.055),Vector3(0.067,0.09,0.053),Color(BARK),Basis.IDENTITY,12,8)
	# A woven belt and little overlapping panels distinguish the carriers from
	# the runner. Each seam wraps around the body rather than floating in front.
	for s: float in [-1.0,1.0]:
		body.path(Vector3(s*0.072,0.43,0.047),Vector3(s*0.088,0.35,0.055),
			Vector3(s*0.089,0.28,0.050),0.004,0.003,Color("bda06b"),5,5)
		body.path(Vector3(s*0.073,0.43,-0.044),Vector3(s*0.082,0.35,-0.048),
			Vector3(s*0.085,0.28,-0.045),0.004,0.003,Color("9b7d4c"),5,5)
	if label == "Ochre":
		body.oval(Vector3(0,0.347,0.060),Vector3(0.067,0.080,0.017),Color("a77245"),Basis.IDENTITY,14,8)
		body.path(Vector3(-0.043,0.43,0.047),Vector3(0,0.449,0.069),
			Vector3(0.043,0.43,0.047),0.010,0.010,Color("d2ae77"),6,6)
	elif label == "SpindleRunner":
		body.path(Vector3(-0.074,0.45,0.038),Vector3(0,0.38,0.076),
			Vector3(0.079,0.30,0.050),0.012,0.010,Color("b69763"),9,6)
	body.finish(root,"Tunic")
	var head := Node3D.new()
	head.position = Vector3(0,0.51,0)
	root.add_child(head)
	var face := FORM.new()
	face.oval(Vector3(0,0.085,0.013),Vector3(0.102,0.114,0.093),Color(skin),Basis.IDENTITY,20,13)
	face.oval(Vector3(0,0.146,-0.023),Vector3(0.107,0.078,0.092),Color(hair),Basis.IDENTITY,18,10)
	face.oval(Vector3(0,0.104,-0.105),Vector3(0.055,0.055,0.050),Color(hair),Basis.IDENTITY,12,8)
	for s: float in [-1.0,1.0]:
		face.oval(Vector3(s*0.101,0.085,0.014),Vector3(0.025,0.039,0.021),Color(skin),
			Basis(Vector3.BACK,-s*0.43),12,8,0.21)
		face.oval(Vector3(s*0.039,0.091,0.105),Vector3(0.020,0.017,0.009),Color("d4b795"),Basis.IDENTITY,14,9)
		face.oval(Vector3(s*0.039,0.091,0.112),Vector3(0.009,0.014,0.005),Color("554e36"),Basis.IDENTITY,12,8)
		face.oval(Vector3(s*0.039-0.003,0.098,0.116),Vector3.ONE*0.0025,Color("f6dbb4"),Basis.IDENTITY,8,5)
		face.path(Vector3(s*0.021,0.122,0.099),Vector3(s*0.043,0.133,0.096),
			Vector3(s*0.060,0.120,0.091),0.0045,0.0025,Color(hair),6,6)
		face.oval(Vector3(s*0.065,0.067,0.088),Vector3(0.024,0.012,0.008),
			Color(skin).lerp(Color("c67660"),0.32),Basis.IDENTITY,12,7)
	face.oval(Vector3(0,0.074,0.108),Vector3(0.013,0.022,0.018),Color(skin),Basis.IDENTITY,14,9)
	face.path(Vector3(-0.018,0.048,0.100),Vector3(0,0.042,0.105),Vector3(0.018,0.049,0.100),
		0.003,0.002,Color("965747"),6,6)
	for j in 5:
		var x := -0.072+float(j)*0.036
		face.oval(Vector3(x,0.153+0.009*sin(j*1.4),0.050),Vector3(0.028,0.051,0.030),
			Color(hair).lightened(0.025*float(j%3)),Basis(Vector3.BACK,-0.38),12,8,0.26)
	if label == "Ochre":
		for j in 3:
			face.oval(Vector3(0.079,0.073-float(j)*0.027,-0.047),Vector3(0.031,0.032,0.030),
				Color(hair).lightened(0.025*float(j%2)),Basis(Vector3.BACK,-0.35),12,8)
		face.oval(Vector3(0.078,-0.001,-0.045),Vector3(0.021,0.012,0.022),Color("c19953"),Basis.IDENTITY,10,6)
	elif label == "Sage":
		face.oval(Vector3(0,0.154,-0.100),Vector3(0.060,0.069,0.057),Color(hair),Basis.IDENTITY,14,9)
		face.path(Vector3(-0.069,0.146,0.070),Vector3(0,0.164,0.077),Vector3(0.080,0.147,0.060),
			0.006,0.006,Color("a9a469"),10,6)
	else:
		# The runner's shallow hood leaves the face open above the eyes.
		face.oval(Vector3(0,0.180,-0.027),Vector3(0.111,0.056,0.091),Color("758268"),Basis.IDENTITY,18,9)
		face.path(Vector3(-0.096,0.159,0.031),Vector3(0,0.172,0.073),Vector3(0.096,0.159,0.031),
			0.009,0.009,Color("a6a46f"),10,6)
	face.finish(head,"FaceAndHair")
	var wings: Array[Node3D] = []
	for s: float in [-1.0,1.0]:
		var hinge := Node3D.new()
		hinge.name = "WingHinge"
		hinge.position = Vector3(s*0.055,0.40,-0.065)
		root.add_child(hinge)
		wings.append(hinge)
		var wing := FORM.new()
		var axes := Basis(Vector3.BACK,-s*0.85)
		var centre := Vector3(s*0.19,0.48,-0.090)-hinge.position
		wing.oval(centre,Vector3(0.063,0.22,0.016),Color("a4ba70"),axes,14,10,0.38)
		wing.oval(Vector3(s*0.15,0.32,-0.090)-hinge.position,Vector3(0.044,0.13,0.015),
			Color("829e57"),Basis(Vector3.BACK,-s*1.12),12,8,0.35)
		wing.path(Vector3.ZERO,centre+Vector3.BACK*0.012,centre+axes*Vector3(0,0.19,0),
			0.004,0.001,Color("bdc982"),7,5)
		for face_side: float in [-1.0,1.0]:
			for row in 3:
				var y := -0.12+float(row)*0.073
				for edge: float in [-1.0,1.0]:
					var a := centre+axes*Vector3(0,y,face_side*0.016)
					var b := centre+axes*Vector3(edge*0.038,y+0.050,face_side*0.010)
					wing.path(a,a.lerp(b,0.56)+axes*Vector3(0,0.008,0),b,0.0018,0.0007,
						Color("aabf74"),4,5)
		wing.finish(hinge,"LeafWing")
	var arms: Array[Node3D] = []
	var hands: Array[Node3D] = []
	var legs: Array[Node3D] = []
	var shins: Array[Node3D] = []
	var feet: Array[Node3D] = []
	for i in 2:
		arms.append(_limb(root,Color(cloth),0.035))
		legs.append(_limb(root,Color("6c5944"),0.035))
		shins.append(_limb(root,Color("6c5944"),0.031))
		hands.append(_bead(root,Color(skin),Vector3(0.030,0.036,0.027)))
		feet.append(_bead(root,Color(BARK),Vector3(0.039,0.033,0.072)))
	return {"root":root,"head":head,"arms":arms,"hands":hands,"legs":legs,"shins":shins,"feet":feet,"wings":wings}

func _spindle(parent: Node3D) -> void:
	var thread := FORM.new()
	thread.capsule(Vector3(-0.045,0.43,-0.105),Vector3(0.045,0.43,-0.105),0.027,Color(CREAM))
	for s: float in [-1.0,1.0]:
		thread.oval(Vector3(s*0.05,0.43,-0.105),Vector3(0.013,0.04,0.04),Color(HAZEL),Basis.IDENTITY,12,8)
	thread.finish(parent,"SpoolOfThread")

func _limb(parent: Node3D, ink: Color, radius: float) -> MeshInstance3D:
	var shape := FORM.new()
	shape.capsule(Vector3.ZERO,Vector3.UP,radius,ink,0.4,0.0,12)
	return shape.finish(parent,"Limb")

func _bead(parent: Node3D, ink: Color, radii: Vector3) -> MeshInstance3D:
	var shape := FORM.new()
	shape.oval(Vector3.ZERO,radii,ink,Basis.IDENTITY,12,8)
	if radii.x < 0.035:
		for j in 3:
			var x := (float(j)-1.0)*0.014
			shape.capsule(Vector3(x,0.009,0.011),Vector3(x,0.010,0.032),0.008,ink,0.6,0.0,8)
	return shape.finish(parent,"HandOrFoot")

func _bundle() -> Node3D:
	var reed := Node3D.new()
	reed.name = "PreparedReeds"
	var straw := FORM.new()
	straw.path(Vector3(0,0,-0.58),Vector3(0.012,0.025,0),Vector3(0,0,0.58),
		0.018,0.013,Color("b99a58"),14,8,0.09)
	for i in 5:
		var z := 0.37 + float(i)*0.038
		var side := -1.0 if i%2 else 1.0
		straw.path(Vector3(0,0,z),Vector3(side*0.035,0.015,z+0.03),
			Vector3(side*0.058,0.01,z+0.07),0.009,0.003,Color("d6b46c"),5,6)
	straw.finish(reed,"DryReedHeads")
	return reed

func _bone(item: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b-a
	var length := maxf(0.001,d.length())
	item.transform = Transform3D(Basis(Quaternion(Vector3.UP,d/length)).scaled_local(Vector3(1,length,1)),a)

func advance(delta: float) -> void:
	if _actors.size() != 2 or not is_instance_valid(_reed):
		return
	_air_time += delta
	_fly()
	# Stop when the person below looks up. The rear carrier keeps the load
	# steady while the lead turns. Looking away lets their work continue.
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var watched := false
	var eye := Vector3.ZERO
	if camera:
		eye = to_local(camera.global_position)
		var sight := camera.to_local(to_global((START+END)*0.5))
		watched = eye.distance_to((START+END)*0.5) < 11.0 and sight.z < 0.0 \
			and Vector2(sight.x,sight.y).length() < absf(sight.z)*1.10
	if not watched:
		_near = false
	var phase := fposmod(_clock,22.0)
	if watched and not _near and phase > 2.0 and phase < 9.0:
		_near = true
		_watch = 0.0
	if _watch >= 0.0:
		_watch += delta
		_gaze = smoothstep(0.0,0.32,_watch)*(1.0-smoothstep(1.15,1.65,_watch))
		if _watch >= 1.65:
			_watch = -1.0
			_gaze = 0.0
	else:
		_clock += delta
		_gaze = 0.0
	phase = fposmod(_clock,22.0)
	var outbound := smoothstep(1.5,9.5,phase)
	var back := smoothstep(12.5,20.5,phase)
	var u := outbound if phase < 12.5 else 1.0-back
	var turn := smoothstep(11.0,12.5,phase) if phase < 20.5 else 1.0-smoothstep(20.5,22.0,phase)
	var carry := 1.0-smoothstep(9.5,11.0,phase)
	if phase < 1.5:
		carry = smoothstep(0.0,1.5,phase)
	elif phase > 11.0:
		carry = 0.0
	var dir := START.direction_to(END)
	dir.y = 0.0
	dir = dir.normalized()
	var yaw := atan2(dir.x,dir.z)
	var grip_side := Vector3.UP.cross(dir).normalized()*0.13
	var grip_points: Array[Vector3] = []
	var walking := (sin(PI*outbound) if phase < 11.0 else sin(PI*back))
	for i in 2:
		var actor := _actors[i]
		var root: Node3D = actor.root
		var along := lerpf(0.28 if i == 0 else 0.0,1.0 if i == 0 else 0.72,u)
		var p := START.lerp(END,along)-Vector3.UP*(0.065*sin(PI*along))
		root.position = p
		root.rotation.y = yaw+PI*turn
		var head: Node3D = actor.head
		var eye_dir := eye - (p+Vector3.UP*0.60)
		var glance := wrapf(atan2(eye_dir.x,eye_dir.z)-root.rotation.y,-PI,PI)
		# The lead spots the visitor first. The other carrier checks the
		# lead's face, then follows her gaze without letting go of the reed.
		var attention := _gaze
		if i == 1 and _watch >= 0.0:
			attention = smoothstep(0.55,0.95,_watch)*(1.0-smoothstep(1.30,1.65,_watch))
		var follow := 0.0
		if i == 1 and _watch >= 0.0:
			follow = smoothstep(0.08,0.40,_watch)*(1.0-smoothstep(0.55,0.95,_watch))
		head.rotation.y = clampf(glance,-0.88,0.88)*attention + 0.40*follow
		head.rotation.x = clampf(atan2(-eye_dir.y,Vector2(eye_dir.x,eye_dir.z).length()),-0.15,0.65)*attention
		for k in 2:
			var wing: Node3D = actor.wings[k]
			wing.rotation.z = (1.0 if k == 0 else -1.0)*0.07*sin(_air_time*8.0+float(i))
			var s := -1.0 if k == 0 else 1.0
			var beat := _clock*7.0 + float(i)*0.6 + float(k)*PI
			var foot := Vector3(s*0.052,0.034+maxf(0.0,sin(beat))*0.035*walking,
				cos(beat)*0.071*walking)
			var leg: Node3D = actor.legs[k]
			var hip := Vector3(s*0.05,0.245,0)
			var knee := hip.lerp(foot,0.50)+Vector3(0,0,0.030+0.018*maxf(0.0,sin(beat))*walking)
			_bone(leg,hip,knee)
			_bone(actor.shins[k],knee,foot)
			var shoe: Node3D = actor.feet[k]
			shoe.position = foot+Vector3(0,0,0.027)
			var shoulder := Vector3(s*0.085,0.435,0)
			var rest := Vector3(s*0.115,0.26,cos(beat)*0.075*walking)
			var held := Vector3(s*0.12,0.36,0.15)
			if k == 1:
				held.x += (1.0-carry)*0.13
				held.y -= (1.0-carry)*0.11
			var grip := 1.0
			if phase < 1.5:
				grip = smoothstep(0.0,0.7,phase)
			elif phase > 10.4:
				grip = 1.0-smoothstep(10.4,11.6,phase)
				if phase > 11.6:
					grip = 0.0
			var hand := rest.lerp(held,grip if k == 1 else 0.12*carry)
			var arm: Node3D = actor.arms[k]
			_bone(arm,shoulder,hand)
			var palm: Node3D = actor.hands[k]
			palm.position = hand
		if phase < 11.0 or phase > 20.5:
			grip_points.append(p+grip_side*(2.0-carry)+dir*0.15
				+Vector3.UP*(0.36*carry+0.25*(1.0-carry)))
	_reed.visible = phase < 11.0 or phase > 20.5
	_stored.visible = phase >= 11.0 and phase <= 20.5
	if grip_points.size() == 2:
		var centre := (grip_points[0]+grip_points[1])*0.5
		_reed.position = centre
		# The reed follows the two grips up the sloping bridge. It settles
		# horizontally onto the forked rack as the hands lower it.
		var slope := (grip_points[0].y-grip_points[1].y) / maxf(0.001, Vector2(
			grip_points[0].x-grip_points[1].x,grip_points[0].z-grip_points[1].z).length())
		var reed_dir := Vector3(dir.x,slope*carry,dir.z).normalized()
		_reed.basis = Basis.looking_at(-reed_dir,Vector3.UP)

func _fly() -> void:
	if _courier.is_empty():
		return
	var low := EAST + Basis(Vector3.UP,0.62)*Vector3(0,0,0.48)
	var high := HIGH + Basis(Vector3.UP,0.20)*Vector3(0,0,0.48)
	var phase := fposmod(_air_time,18.0)
	var up := smoothstep(2.0,7.0,phase)
	var down := smoothstep(10.0,15.0,phase)
	var u := up if phase < 10.0 else 1.0-down
	var turn := smoothstep(7.0,10.0,phase) if phase < 15.0 else 1.0-smoothstep(15.0,18.0,phase)
	var air := sin(PI*u)
	var heading := low.direction_to(high)
	var root: Node3D = _courier.root
	root.position = low.lerp(high,u) + Vector3(0.30,0.46,0.12)*air
	root.rotation.y = atan2(heading.x,heading.z)+PI*turn
	root.rotation.x = 0.70*air
	root.rotation.z = 0.10*air*sin(_air_time*3.0)
	var head: Node3D = _courier.head
	head.rotation.x = -0.38*air
	for k in 2:
		var s := -1.0 if k == 0 else 1.0
		var wing: Node3D = _courier.wings[k]
		wing.rotation.z = -s*(0.18 + 0.52*air + (0.06+0.43*air)*sin(_air_time*15.0))
		var foot := Vector3(s*0.05,0.034+0.055*air,-0.085*air)
		var leg: Node3D = _courier.legs[k]
		var hip := Vector3(s*0.05,0.245,0)
		var knee := hip.lerp(foot,0.50)+Vector3(0,0,0.030+0.038*air)
		_bone(leg,hip,knee)
		_bone(_courier.shins[k],knee,foot)
		var shoe: Node3D = _courier.feet[k]
		shoe.position = foot+Vector3(0,0,0.027)
		var hand := Vector3(s*(0.115+0.095*air),0.26+0.11*air,0.07*air)
		var arm: Node3D = _courier.arms[k]
		_bone(arm,Vector3(s*0.085,0.435,0),hand)
		var palm: Node3D = _courier.hands[k]
		palm.position = hand
