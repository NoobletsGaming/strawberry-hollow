extends MeshInstance3D
## A single draw call along the rolled edge of the bank. Look from the
## other side of the path and the blades have an underside and a fold.
const FORM := preload("res://features/hollow/art/forms.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
const GRASS := preload("res://features/hollow/immersion/tufts.gdshader")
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


func _fold(surface:FORM, at:Vector3, long:Vector3, n:Vector3, width:float, light:Color) -> void:
	var side := long.cross(n).normalized()
	var k := surface.vertices.size()
	var hue := light.srgb_to_linear()
	var ink := Color("354713").srgb_to_linear()
	for i in 5:
		var t := i*.25
		var d := width*(.08+.96*pow(maxf(0.,sin(t*PI)),.47)) * (1.-t*.52)
		var pad := at+long*t+n*width*(1.73*sin(t*PI))
		var pigment := ink.lerp(hue,t)
		for j in [-1,0,1]:
			var q := pad + float(j)*d*side - n*d*absf(j)*.47
			var uv := Vector2(t*t,0.)
			var axis := (n+side*float(j)*.48).normalized()
			surface.put(q,axis,pigment.darkened(float(abs(j))*.14),uv)
		if i>0:
			surface.connect_strip(k+(i-1)*3,2)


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
	for j in rays:
		var ray := base.rotated(facing, j*TAU/rays + a)
		_petal(surface, top + ray*scale*.10, ray, facing,
			scale*_rng.randf_range(.82,1.02), scale*_rng.randf_range(.19,.23), pink)
	start = surface.vertices.size()
	var frame := Basis(Quaternion(UP,facing))
	var center := top + facing*scale*.045
	surface.oval(center, Vector3(scale*.26,scale*.17,scale*.26),
		Color("e5a037"), frame, 10, 6, .08, .23)
	# The disk flowers form a close, warm cluster, with a few lighter tips.
	for j in 9:
		var r := sqrt((float(j)+.5)/9.)*scale*.205
		var phase := float(j)*2.39996
		var ray := base.rotated(facing,phase)
		var p := center + ray*r + facing*(scale*.17*sqrt(maxf(0.,1.-pow(r/(scale*.26),2.))))
		surface.oval(p, Vector3(scale*.035,scale*.052,scale*.035),
			Color("ffd367") if j%3 else Color("bf752a"), frame, 5, 3)
	for i in range(start,surface.vertices.size()):
		surface.coords[i]=Vector2(.65,1.)


func _petal(surface:FORM, at:Vector3, ray:Vector3, facing:Vector3, length:float, width:float, pink:bool) -> void:
	# A closed, softly rounded cross section gives the ray flowers a cupped
	# underside and a lip that catches the light from the reverse view.
	var side := ray.cross(facing).normalized()
	var first := surface.vertices.size()
	const LENGTH := 5
	const SIDES := 8
	var blush := Color("e9a19a") if pink else Color("e8bd79")
	var ivory := Color("ffd2c4") if pink else Color("fff1d7")
	for i in LENGTH+1:
		var t := float(i)/LENGTH
		var shape := maxf(.018,pow(maxf(0.,sin(PI*pow(t,1.65))),.54))
		var bend := length*(.045*t + .12*t*t)
		for j in SIDES+1:
			var phi := TAU*float(j)/SIDES
			var u := cos(phi)
			var v := sin(phi)
			var cup := width*shape*(.29*u*u + .10*(1.-u*u))
			var p := at + ray*(length*t) + side*(width*shape*u)
			p += facing*(bend + cup + width*shape*.16*v)
			var n := (side*(.18*u-.36*u*maxf(0.,v)) + facing*v - ray*(.18*t)).normalized()
			var col := blush.lerp(ivory,smoothstep(.04,.66,t))
			col = col.lerp(Color("ffebbf") if not pink else Color("ffe1cf"),.10*maxf(0.,v))
			if v < 0.:
				col = col.lerp(Color("dca47e") if pink else Color("d8b98b"),.20)
			surface.put(p,n,col.srgb_to_linear(),Vector2(.65,.95))
		if i > 0:
			surface.connect_strip(first+(i-1)*(SIDES+1),SIDES,true)
	# A short raised midrib is just visible at the throat.
	var vein := surface.vertices.size()
	for i in 5:
		var t := .13+float(i)*.15
		var shape := maxf(.018,pow(maxf(0.,sin(PI*pow(t,1.65))),.54))
		var p := at + ray*(length*t) + facing*(length*(.045*t+.12*t*t)+width*shape*.26+.001)
		var w := width*(1.-t)*.036
		var tone := blush.lerp(ivory,smoothstep(.04,.66,t)).darkened(.06).srgb_to_linear()
		surface.put(p-side*w,facing,tone,Vector2(.65,.95))
		surface.put(p+side*w,facing,tone,Vector2(.65,.95))
		if i > 0:
			surface.connect_strip(vein+(i-1)*2,1)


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
		var h := lerpf(.071,.134,1.-clampf(absf(z+1.07)/.48,0.,1.))
		var size := _rng.randf_range(.074,.164)*(.74+.26*cos(4.*x+z*1.4))
		var at:=Vector3(x,h-.054,z)
		for j in 5:
			var a:= j*2.39996 + i
			var ray := Vector3(cos(a),0.,sin(a))
			var tip := (ray*_rng.randf_range(.09,.76)+UP*_rng.randf_range(.82,1.56))*size
			var tone:=Color("91a83e").lerp(Color("d5d650"),_rng.randf())
			_fold(surface,at,tip,(UP*.21+ray).normalized(),size*_rng.randf_range(.055,.137),tone)
	for pair in [[-1.48,-.73,.39],[-1.21,-.87,.27],[-1.09,-.63,.34],[.08,-.775,.24],
			[.38,-.83,.26],[1.36,-.82,.31],[1.58,-.61,.34],[1.79,-.68,.44]]:
		_daisy(surface,Vector3(pair[0],.045,pair[1]),pair[2],_rng.randf()<.45)
	_moss_dabs(surface)
	return surface.mesh()
