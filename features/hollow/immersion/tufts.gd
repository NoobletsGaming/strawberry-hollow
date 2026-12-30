extends MeshInstance3D
## A single draw call along the rolled edge of the bank. Look from the
## other side of the path and the blades have an underside and a fold.
const FORM := preload("res://features/hollow/art/forms.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
const GRASS := preload("res://features/hollow/immersion/tufts.gdshader")
const ROOT_PATCH := preload("res://features/hollow/immersion/verge/root_moss.gd")
const UP := Vector3.UP
var _mat: ShaderMaterial
static var _sprigs: ArrayMesh
var _rng := RandomNumberGenerator.new()


func setup() -> void:
	name = "ToTheTips"
	position = BANK.MARK
	if not _sprigs:
		_sprigs = _ribbon()
	_mat = ShaderMaterial.new()
	_mat.shader = GRASS
	mesh = _sprigs
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = .085


func tone(leaves:Color, flowers:Color, chill:float) -> void:
	_mat.set_shader_parameter("season",Vector3(leaves.r,leaves.g,leaves.b))
	_mat.set_shader_parameter("bloom",Vector3(flowers.r,flowers.g,flowers.b))
	_mat.set_shader_parameter("rime",chill)


func advance(t: float, wind: float) -> void:
	_mat.set_shader_parameter(&"wind",wind)
	_mat.set_shader_parameter(&"elapsed",t)


# The moss spreads over the soil before turning toward the light. Broad
# shoulders, a downturned lip, and individual angles break up upright tufts.
func _frond(surface:FORM, at:Vector3, ray:Vector3, reach:float, height:float,
		width:float, curl:float, light:Color) -> void:
	var side := ray.cross(UP).normalized()
	var start := surface.vertices.size()
	var hue := light.srgb_to_linear()
	var ink := Color("384c22").srgb_to_linear()
	const STOPS := [.0,.30,.63,.875,1.]
	const WIDTHS := [.09,.65,1.,.72,.08]
	for i in STOPS.size():
		var t:float = STOPS[i]
		var d:float = width*WIDTHS[i]
		var run := reach*t*(.46+.54*t)
		var curve := height*(t*(1.56-.56*t)-.105*t*t*t*t*t)
		var pad := at + ray*run + UP*curve + side*(curl*t*t)
		var along := ray*(reach*(.46+1.08*t)) \
				+ UP*(height*(1.56-1.12*t-.525*t*t*t*t)) + side*(curl*2.*t)
		var n := side.cross(along).normalized()
		var across := along.normalized().cross(n)
		var pigment := ink.lerp(hue,smoothstep(.02,1.03,t))
		for j in [-1.,0.,1.]:
			var u:float=j
			var q := pad + u*d*across - n*d*u*u*.30
			var axis := (n+across*u*.49).normalized()
			# Short shoots flex only at their tips, well below the sail of
			# a whole daisy. The root remains under the real ground.
			var flex := (.055+height*1.05)*t*t
			surface.put(q,axis,pigment.darkened(.12*absf(u)),Vector2(flex,0.))
		if i>0:
			surface.connect_strip(start+(i-1)*3,2)


func _daisy(surface:FORM, foot:Vector3, height:float, pink:bool) -> void:
	var a := _rng.randf_range(-.63,.6)
	var top := foot+Vector3(sin(a)*.15,height,-.03)
	var start := surface.vertices.size()
	surface.path(foot,(foot+top)*.5+Vector3(.03,.01,.04),top,.011,.008,Color("88a737"),4,5)
	for i in range(start,surface.vertices.size()):
		surface.coords[i]=Vector2(.65*smoothstep(foot.y,top.y,surface.vertices[i].y),0.)
	var facing := Vector3(.32*sin(a*9.),_rng.randf_range(.68,.98),_rng.randf_range(-1.02,-.62)).normalized()
	var base := Vector3.RIGHT.slide(facing).normalized()
	var scale := height*.36
	var rays := _rng.randi_range(9, 11)
	# Keep the original random sequence and each stem's lean. A blade fits
	# within its own wedge, even between the narrowest two rays.
	var inset := scale*.105
	var spread := tan(PI/float(rays))*.96
	for j in rays:
		var ray := base.rotated(facing, j*TAU/rays + a)
		_petal(surface, top + ray*inset, ray, facing,
			scale*_rng.randf_range(.82,1.02), scale*_rng.randf_range(.215,.255), pink, inset, spread)
	var center := top + facing*scale*.045
	_heart(surface,center,facing,base,scale)


# Closed rings with one shared point at either end. Both the rim and the
# UVs remain welded as the whole head rocks in tufts.gdshader.
func _close(surface:FORM, start:int, rings:int, sides:int) -> void:
	var end := start + 1 + rings*sides
	for j in sides:
		var a := start + 1 + j
		var b := start + 1 + (j+1)%sides
		surface.triangles.append_array(PackedInt32Array([start,b,a]))
		for row in rings-1:
			surface.triangles.append_array(PackedInt32Array([a,b,a+sides,a+sides,b,b+sides]))
			a += sides
			b += sides
		surface.triangles.append_array(PackedInt32Array([a,b,end]))


func _button(surface:FORM, p:Vector3, axis:Vector3, side:Vector3, radius:float,
		height:float, hue:Color, rings:int, sides:int) -> void:
	var first := surface.vertices.size()
	var across := side.cross(axis)
	var ink := hue.srgb_to_linear()
	const UV_HEAD := Vector2(.65,1.)
	surface.put(p-axis*height,-axis,ink.darkened(.35),UV_HEAD)
	for row in range(1,rings+1):
		var arc := PI*float(row)/float(rings+1)
		var h := -cos(arc)
		var tint := ink.lerp(Color("ffcc61").srgb_to_linear(),.23*maxf(h,0.)).darkened(.34*maxf(-h,0.))
		for j in sides:
			var a := TAU*float(j)/sides
			var ray := (side*cos(a)+across*sin(a))*sin(arc)
			var n := (ray*height+axis*h*radius).normalized()
			surface.put(p + ray*radius + axis*h*height,n,tint,UV_HEAD)
	surface.put(p+axis*height,axis,ink.lerp(Color("ffcc61").srgb_to_linear(),.23),UV_HEAD)
	_close(surface,first,rings,sides)


func _heart(surface:FORM, center:Vector3, facing:Vector3, base:Vector3, size:float) -> void:
	_button(surface,center,facing,base,size*.265,size*.173,Color("da9132"),7,18)
	# Seat each floret in the dome along its local normal. The small ones
	# break up the outline without making a second ring of petals.
	for j in 8:
		var r := sqrt((float(j)+.45)/8.)*.208
		var ray := base.rotated(facing,float(j)*2.39996)
		var h := .173*sqrt(1.-pow(r/.265,2.))
		var n := (ray*(r/(.265*.265)) + facing*(h/(.173*.173))).normalized()
		var p := center + size*(ray*r + facing*h - n*.003)
		var tint := Color("db9139").lerp(Color("ffca52"),.5+.43*cos(2.5*j))
		_button(surface,p,n,ray.cross(facing).normalized(),size*(.041+.005*sin(1.6*j)),size*.047,tint,2,7)


# A shallow spoon with the broadest section just before the turned tip.
# The cup fades faster than its lip so the final fan rounds off cleanly.
func _petal(surface:FORM, at:Vector3, ray:Vector3, facing:Vector3, length:float, width:float,
		pink:bool, inset:float=.014, spread:float=.34) -> void:
	var side := ray.cross(facing).normalized()
	var first := surface.vertices.size()
	const STOPS := [.045,.245,.465,.675,.846,.963]
	const SIDES := 8
	const UV_PETAL := Vector2(.65,.95)
	var blush := Color("d88f77") if pink else Color("dba868")
	var ivory := Color("efb8ac") if pink else Color("f3debd")
	var rim := Color("ffd8c6") if pink else Color("fff1dc")
	var roll := .073 + .105*sin(ray.z*3.6+ray.x*6.2)
	surface.put(at,-ray,blush.srgb_to_linear(),UV_PETAL)
	for t:float in STOPS:
		var arc := sqrt(1.-t*t)
		var shape := .09 + 1.74*t
		var reach := length*t
		var w := minf(width*arc*shape,(inset+reach)*spread)
		var dw := length*spread if w < width*arc*shape else width*(1.74*arc-t*shape/arc)
		var bend := length*(.052*t + roll*t*t - .044*pow(t,6.))
		var rise := length*(.052 + 2.*roll*t - .264*pow(t,5.))
		var cup := .21*arc
		for j in SIDES:
			var phi := TAU*float(j)/SIDES
			var u := cos(phi)
			var v := sin(phi)
			var arc_point := side*u + facing*(cup*u*u + .21*v)
			var p := at + ray*reach + facing*bend + arc_point*w
			var sweep := -v*side + facing*(.21*u-2.*cup*u*v)
			var along := ray*length + facing*(rise-.21*t/arc*w*u*u) + arc_point*dw
			var n := along.cross(sweep).normalized()
			var col := blush.lerp(ivory,smoothstep(.05,.70,t))
			col = col.lerp(rim,.27*absf(u)*t+.12*maxf(v,0.))
			col = col.darkened((1.-smoothstep(.04,.54,t))*.14 + maxf(0.,-v)*.12)
			surface.put(p,n,col.srgb_to_linear(),UV_PETAL)
	surface.put(at+length*(ray+facing*(.008+roll)),ray,ivory.lerp(rim,.32).srgb_to_linear(),UV_PETAL)
	_close(surface,first,STOPS.size(),SIDES)


## Sample the triangulated surface in rise.gd, in bank-local coordinates.
func _ground(x:float, z:float) -> Vector3:
	return BANK.sample_surface(x,z)


func _moss_lobe(surface:FORM, root:Vector3, angle:float, length:float, width:float, tone:Color) -> void:
	var axis := Vector3(cos(angle),0.,sin(angle))
	var side := Vector3(-sin(angle),0.,cos(angle))
	var tip := _ground(root.x+axis.x*length,root.z+axis.z*length)
	var first := surface.vertices.size()
	var dark := Color("536b2d").srgb_to_linear()
	var light := tone.srgb_to_linear()
	for i in 5:
		var t := float(i)/4.
		var shape := maxf(.025,pow(maxf(0.,sin(PI*pow(t,.82))),.55))
		var center := root.lerp(tip,t)
		center.y += .008 + .033*sin(PI*t) + .018*t
		for j in 3:
			var u := float(j)-1.
			var p := center+side*(u*width*shape)+UP*(.008*shape*(1.-absf(u)))
			var n := (UP-side*(u*.48)-axis*.15).normalized()
			var col := dark.lerp(light,.22+.78*t).darkened(.08*absf(u))
			surface.put(p,n,col,Vector2(.22*t*t,0.))
		if i > 0:
			surface.connect_strip(first+(i-1)*3,2)


func _moss_dabs(surface:FORM) -> void:
	# Three soft lobes grow from each low tuft on the outer lip. The centre of
	# the bank is reserved for the seasonal underfoot plants.
	for patch_x:float in [-2.43,-2.10,-1.72,-.99,-.30,.45,1.21,1.89,2.30,2.53]:
		for dab in 3:
			var x := patch_x+_rng.randf_range(-.07,.07)
			var z := _rng.randf_range(-1.57,-1.47)
			var root := _ground(x,z)
			root.y -= .008
			var heading := _rng.randf_range(-.35,.35)+(PI if dab%2 else 0.)
			var hue := Color("8fa044").lerp(Color("b3ae4b"),_rng.randf())
			for lobe in 3:
				var a := heading+(float(lobe)-1.)*.64
				_moss_lobe(surface,root,a,_rng.randf_range(.055,.095),_rng.randf_range(.014,.021),hue)


func _ribbon() -> ArrayMesh:
	var surface:=FORM.new()
	_rng.seed=115163
	for i in 135:
		var x := _rng.randf_range(-2.12,2.12)
		var z := _rng.randf_range(-1.38,-.53)
		var size := _rng.randf_range(.074,.164)*(.74+.26*cos(4.*x+z*1.4))
		var cluster:=ROOT_PATCH.spot(Vector2(x,z))
		var at:=_ground(cluster.x,cluster.y) - UP*.020
		for j in 5:
			var a:= j*2.39996 + i
			var ray := Vector3(cos(a),0.,sin(a))
			var reach := size*_rng.randf_range(.31,.93)
			var h := size*_rng.randf_range(.64,1.04)
			var tone:=Color("708237").lerp(Color("b5ba54"),_rng.randf())
			var w := size*_rng.randf_range(.09,.179)
			var curl := .65*w*sin(i*2.8+j*1.91)
			# Fewer upright shoots close to the summer berry stems.
			var low := smoothstep(.06,.24,minf(absf(x+1.24),absf(x-1.13)))
			var patch := .5+.5*cos(5.13*x+4.93*z)
			h *= (.61+.39*low)*(.86+.14*patch)
			reach *= 1.13-.19*patch
			tone=tone.lerp(Color("a4ad46"),.24*patch)
			# A few forward tips used to notch the lowest two daisies.
			# Shorten the whole shoot, preserving its buried root and curl.
			var tip := at+ray*reach
			var pocket := minf(Vector2(tip.x+1.21,tip.z+.94).length(),
				Vector2(tip.x-.08,tip.z+.84).length())
			h = lerpf(minf(h,maxf(.043,.174-at.y)),h,smoothstep(.16,.26,pocket))
			ray=ROOT_PATCH.beside_stone(cluster,ray,reach,h,w,curl)
			_frond(surface,at,ray,reach,h,w,curl,tone)
	for pair in [[-1.48,-.73,.39],[-1.21,-.87,.27],[-1.09,-.63,.34],[.08,-.775,.24],
			[.38,-.83,.26],[1.36,-.82,.31],[1.58,-.61,.34],[1.79,-.68,.44]]:
		_daisy(surface,Vector3(pair[0],.045,pair[1]),pair[2],_rng.randf()<.45)
	_moss_dabs(surface)
	return surface.mesh()
