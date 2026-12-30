extends Node3D
## The eastward turn through the moss, low enough to leave every hand
## action and all the sightlines from the pillow untouched.
const FORM:=preload("res://features/hollow/art/forms.gd")
const SOFT:=preload("res://features/hollow/trail/scenery/moss_walk.gdshader")
const GROUND:=2.20
const CLEAR:=[Vector3(29.46,36.14,.60),Vector3(30.02,33.97,.60),Vector3(28.67,32.08,.63),
	Vector3(30.22,38.22,.67),Vector3(25.04,36.62,.57),Vector3(25.78,31.88,.90),
	Vector3(11.85,35.03,1.31),Vector3(25.24,38.66,.44)]
const UP:=Vector3.UP
static var _types:Array[ArrayMesh]=[]
var _skin:ShaderMaterial
var _sprays:Dictionary={}
var _seeds:=RandomNumberGenerator.new()

static func _blade(m:FORM,base:Vector3,a:float,l:float,h:float,w:float,colour:Color,segments:int) -> void:
	var d:=Vector3(cos(a),0.,sin(a))
	var side:=d.cross(UP)
	var mid:=colour.srgb_to_linear()
	var shade:=mid*Color(.24,.35,.37)
	var lemon:=mid.lerp(Color("f8dc76").srgb_to_linear(),.26)
	for k in segments+1:
		var t:=float(k)/segments
		var span:=w*(.06+.96*pow(maxf(0.,sin(PI*t)),.68))
		var ht:=h*(1.9*t-1.16*t*t)
		var length:=l*t*(.19+.81*t)
		var pivot:=base+UP*ht+d*length
		var face:=(UP*l*(.19+1.62*t)-d*h*(1.9-2.32*t)).normalized()
		var pigment:=shade.lerp(mid,smoothstep(.0,.58,t)).lerp(lemon,t*t)
		for j in 3:
			var u:=j-1.
			var p:=pivot+side*u*span+UP*(span*absf(u)*.38)
			var n:=(face-side*u*.39).normalized()
			m.put(p,n,pigment.lightened(.05 if j==1 else .0),Vector2(.5*j,t))
		if k:m.connect_strip(m.vertices.size()-6,2,true)

static func _model(kind:int)->ArrayMesh:
	var m:=FORM.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=4969+kind*193
	var greens:=[Color("afbe3b"),Color("93ae37"),Color("7a9b33"),Color("749e47"),Color("81ad54"),Color("809f34")]
	var open:=kind in [3,4]
	for i in (5 if open else 8):
		var t:=i*2.3999
		var low:=Vector3(cos(t),0.,sin(t))*(.017 if open else .034)
		var h:=rng.randf_range(.044,.109)*(.54 if kind==0 else 1.)
		var length:=rng.randf_range(.035,.071) if not open else rng.randf_range(.070,.12)
		_blade(m,low-UP*.009,t,length,h,.029 if open else .013,greens[kind],4 if open else 3)
	if kind==4 or kind==5:
		# A leaning stem with a butter-yellow centre and a single row of
		# petals. Keep its small open face tilted into the gap in the roof.
		var head:=Vector3(.046,.155 if kind==5 else .123,.023)
		m.twig([Vector3(0.,-.01,0.),head*.56+Vector3(-.015,.017,0.),head],[.006,.0056,.0049],Color("859631"),5)
		var tilt:=Basis(Vector3(.9,0,.4).normalized(),.55)
		var petal:=Color("fc99a4") if kind==4 else Color("fff6d8")
		for j in 5:
			var axes:=tilt*Basis(UP,TAU*j/5.)*Basis(Vector3.RIGHT,-.345)
			m.oval(head+axes.z*.029,Vector3(.016,.006,.024),petal,axes,6,3,-.08,.28)
		m.oval(head+tilt.y*.01,Vector3(.017,.013,.017),Color("ffbb39"),tilt,8,4)
	return m.mesh()

func _plant(x:float,z:float,kind:int,zoom:float)->void:
	var key:=Vector3i(floori(x/6.),floori(z/6.),kind)
	if not _sprays.has(key):_sprays[key]=[]
	var axes:=Basis(UP,_seeds.randf()*TAU).scaled(Vector3.ONE*zoom)
	_sprays[key].append(Transform3D(axes,Vector3(x,GROUND-.002,-z)))

static func _lane(x:float,z:float)->float:
	var line:=lerpf(32.49+.41*sin(x*.93),31.+.21*sin(x*1.18-.5),smoothstep(13.,18.,x))
	var bend:=absf(Vector2(x-24.,z-34.).length()-3.)
	var walk:=absf(z-line) if x<24. else (bend if z<34. else absf(x-27.+.21*sin(z*1.87-.82)))
	if x>27.:
		walk=minf(walk,absf(z-35.4-.127*sin(x*2.1)))
	return walk

func _plot(x:float,z:float)->void:
	if x>18. and x<24. and (z<30.10 or z>32.20):return
	if x<18. and z>35.86:return
	if x>24. and z>39.17:return
	if x>31.2 or z<29.85:return
	for p:Vector3 in CLEAR:
		if (x-p.x)*(x-p.x)+(z-p.y)*(z-p.y)<p.z*p.z:return
	var lane:=_lane(x,z)
	var roll:=sin(x*4.41+z*2.37)+cos(x*1.89-z*4.8)*.93+sin(z*11.7+.53*x)*.43
	var width:=smoothstep(.28,.96,lane+.073*roll)
	var meadow:=smoothstep(-1.63,1.29,roll)
	var chance:=lerpf(.036,.34+.44*meadow,width)
	if _seeds.randf()>chance:return
	var kind:=0
	if width>.72 and meadow>.68 and _seeds.randf()<.10:
		kind=_seeds.randi_range(4,5)
	elif width>.33:
		kind=_seeds.randi_range(1,3)
	var zoom:=_seeds.randf_range(.65,1.17)*lerpf(.46,1.17,width)*(.78+.38*meadow)
	_plant(x,z,kind,zoom)

func plant()->void:
	if DisplayServer.get_name()=="headless":return
	_seeds.seed=320922
	_skin=ShaderMaterial.new()
	_skin.shader=SOFT
	_skin.set_shader_parameter("bed_origin",global_position)
	if _types.is_empty():
		for i in 6:_types.append(_model(i))
	for i in 113:
		var x:=10.1+i*.188
		for j in 51:
			_plot(x+_seeds.randf_range(-.085,.085),29.86+j*.187+_seeds.randf_range(-.084,.084))
	for key:Vector3i in _sprays:
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=_types[key.z]
		mm.instance_count=_sprays[key].size()
		for i in mm.instance_count:mm.set_instance_transform(i,_sprays[key][i])
		var cluster:=MultiMeshInstance3D.new()
		cluster.name="Cushions%d"%get_child_count()
		cluster.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cluster.material_override=_skin
		cluster.visibility_range_end=16.85
		cluster.multimesh=mm
		add_child(cluster)
	_sprays.clear()

var _wind:=-1.
func set_breeze(amount:float)->void:
	if _skin and absf(amount-_wind)>.004:
		_wind=amount
		_skin.set_shader_parameter("breeze",amount*1.66)

func follow(point:Vector3)->void:
	if _skin:_skin.set_shader_parameter("foot",point)
