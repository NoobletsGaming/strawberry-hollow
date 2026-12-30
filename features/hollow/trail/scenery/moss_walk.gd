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
	var shade:=mid*Color(.29,.36,.31)
	var tip:=mid.lerp(Color("c9bc70").srgb_to_linear(),.23)
	# A slight sideways bow keeps the outline from forming identical stars.
	var curl:=sin(a*2.7+base.x*21.+base.z*17.)*.23
	for k in segments+1:
		var t:=float(k)/segments
		var span:=w*(.025+.975*pow(maxf(0.,sin(PI*pow(t,.84))),.72))
		var ht:=h*(2.05*t-1.34*t*t)
		var reach:=l*t*(.19+.81*t)
		var pivot:=base+UP*ht+d*reach+side*(curl*l*t*t)
		var face:=(UP*l*(.19+1.62*t)-d*h*(2.05-2.68*t)).normalized()
		var pigment:=shade.lerp(mid,smoothstep(.0,.63,t)).lerp(tip,t*t)
		for j in 3:
			var u:=j-1.
			var p:=pivot+side*u*span*(1.+u*curl)+UP*(span*absf(u)*.30)
			var n:=(face-side*u*.32).normalized()
			m.put(p,n,pigment.lightened(.025 if j==1 else .0),Vector2(.5*j,t))
		if k:m.connect_strip(m.vertices.size()-6,2,true)

static func _feather(m:FORM,base:Vector3,a:float,reach:float,height:float,tone:Color)->void:
	# Tiny alternating leaves follow the bend of each moss shoot. Their bases
	# meet its stem, so the close view reads as a plant rather than loose flecks.
	var d:=Vector3(cos(a),0.,sin(a))
	_blade(m,base,a,reach,height,.0032,tone,3)
	for j in 3:
		var t:=.33+j*.21
		var curl:=sin(a*2.7+base.x*21.+base.z*17.)*.23
		var at:=base+d*(reach*t*(.19+.81*t))+d.cross(UP)*(curl*reach*t*t)+UP*(height*(2.05*t-1.34*t*t))
		_blade(m,at,a+(-1. if j%2==0 else 1.)*(.86+.13*j),
			reach*(.47-.035*j),height*(.37-.025*j),.0055,tone,3)

static func _model(kind:int)->ArrayMesh:
	var m:=FORM.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=4969+kind*193
	var greens:=[Color("859848"),Color("829c51"),Color("708b48"),Color("769756"),Color("83a35e"),Color("899b50")]
	var open:=kind in [3,4]
	if kind in [0,2]:
		# Old, flattened leaves disappear into the soil around a live shoot.
		for i in 3:
			var a:=i*2.3999+.7
			_blade(m,Vector3(0.,-.012,0.),a,rng.randf_range(.031,.051),.022,.009,Color("66703b"),3)
	if kind==2:
		for i in 4:
			var a:=i*2.3999+rng.randf_range(-.31,.31)
			var base:=Vector3(cos(a),0.,sin(a))*.014-UP*.009
			_feather(m,base,a,rng.randf_range(.033,.060),rng.randf_range(.047,.078),greens[kind])
	for i in (0 if kind==2 else 5 if open else 7):
		var t:=i*2.3999
		var low:=Vector3(cos(t),0.,sin(t))*(.017 if open else rng.randf_range(.012,.030))
		var h:=rng.randf_range(.043,.093)*(.57 if kind==0 else 1.)
		var length:=rng.randf_range(.027,.066) if not open else rng.randf_range(.070,.12)
		_blade(m,low-UP*.009,t,length,h,.026 if open else rng.randf_range(.008,.013),greens[kind],4 if open else 3)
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
	# Broad damp pockets collect the feathery moss. Smaller breaks leave
	# the worn earth visible between them, without outlining the path in rows.
	var roll:=sin(x*2.31+z*1.23+.37*sin(z*2.8))+cos(x*1.89-z*3.2)*.78+sin(z*8.1+.53*x)*.30
	var width:=smoothstep(.28,.96,lane+.073*roll)
	var meadow:=smoothstep(-1.63,1.29,roll)
	var chance:=lerpf(.026,.29+.43*meadow,width)
	if _seeds.randf()>chance:return
	var kind:=0
	if width>.72 and meadow>.68 and _seeds.randf()<.10:
		kind=_seeds.randi_range(4,5)
	elif width>.33:
		kind=2 if meadow>.69 and _seeds.randf()<.55 else _seeds.randi_range(0,3)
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
