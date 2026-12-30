extends Node3D
## Close ground, a snapped twig and a few crumbs. The existing stoop is level,
## so only the very outside edge needs to turn down into the older moss.
const VELVET := preload("res://features/hollow/glen/land/velvet.gd")
const OXALIS := preload("res://features/hollow/glen/land/oxalis.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SOIL := preload("res://features/hollow/glen/land/velvet_soil.gdshader")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const FORMS := preload("res://features/hollow/glen/visitors/hazel/forms.gd")
var _mat: ShaderMaterial
var _last := -.1
var _season := -1

static func _p(x: float,z: float) -> Vector3:
	var r := Vector2(x,z).length()
	var turn := smoothstep(.52,.72,r)
	var rise := smoothstep(.21,.38,r)
	var wave := .0031*sin(x*46+z*1.7)+.0018*cos(z*93+x*78)+.004*sin(x*7-z*14)
	return Vector3(x,-.03875+wave*rise-.026*turn,z)

func setup() -> void:
	if _mat:
		return
	name = "BelowTheEaves"
	var floor := SCULPT.Surface.new()
	const N := 38
	for i in N+1:
		for j in N+1:
			var p := _p(lerpf(-.74,.74,i/float(N)),lerpf(-.74,.74,j/float(N)))
			floor.vertex(p)
	for i in N:
		for j in N:
			var k := i*(N+1)+j
			floor.quad(k,k+N+1,k+N+2,k+1)
	_mat = ShaderMaterial.new()
	_mat.shader = SOIL
	var cover := MeshInstance3D.new()
	cover.name = "FineWoodlandSoil"
	cover.mesh = floor.finish(_mat)
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cover)
	var moss := VELVET.new()
	add_child(moss)
	moss.position.y = -.041
	moss.setup(4823,true)
	_twigs()
	_sorrel()
	present(.0,0)

func _sorrel() -> void:
	# Two small banks leave a clear line to the knot, with the palest
	# flowers beyond it catching the light from the cottage.
	var bunch := [
		Vector3(-.235,-.123,1.14),Vector3(-.294,-.073,1.02),Vector3(-.210,-.092,.94),
		Vector3(-.311,.021,.93),Vector3(-.229,.118,.76),Vector3(-.300,.034,.78),
		Vector3(.218,-.204,1.18),Vector3(.190,-.162,.94),Vector3(.165,-.207,1.26),
		Vector3(.227,.064,.86),Vector3(.269,.048,1.10),Vector3(.133,.181,.83)]
	for i in bunch.size():
		var v: Vector3 = bunch[i]
		var tuft := OXALIS.new()
		add_child(tuft)
		tuft.position = _p(v.x,v.y)-Vector3.UP*.0035
		tuft.setup(["white","leaves","leaves","pink","pink","leaves","pink","leaves","white","leaves","white","leaves"][i],i+3)
		tuft.scale = Vector3.ONE*v.z
		tuft.rotation.y = i*2.414

func _twigs() -> void:
	var f := FORMS.new()
	var hazel := f.material(Color("754828"),.91)
	var cream := f.material(Color("d29f5a"),.9)
	var twig := [_p(-.345,-.227),_p(-.239,-.187)+Vector3.UP*.011,
		_p(-.178,-.181)+Vector3.UP*.013,_p(-.129,-.154)+Vector3.UP*.008]
	f.tube(self,twig,[.012,.010,.008,.006],hazel,8,4)
	f.tube(self,[twig[1],_p(-.22,-.194)+Vector3.UP*.024,_p(-.22,-.245)+Vector3.UP*.012],
			[.0065,.006,.002],hazel,7,4)
	var end := f.oval(self,twig[3],Vector3(.002,.005,.004),cream)
	end.rotation.y = -.56
	for i in 5:
		var p := _p(-.252+.017*i,-.186+.004*i)+Vector3.UP*.02
		var bump := f.oval(self,p,Vector3(.003,.002,.0038),cream)
		bump.rotation.y = .2*i
	var bright := f.material(Color("dca85e"),.42)
	var gold := f.material(Color("e9c078"),.67)
	for i in 6:
		var pos := _p(.179+.012*i+.011*sin(3.05*i),-.115+.031*cos(2.2*i))
		var seed := f.oval(self,pos+Vector3.UP*.0052,Vector3(.006,.004,.0095),bright if i%2 else gold)
		seed.rotation = Vector3(.05*i,i*1.7,.13)

func present(value: float, season: int) -> void:
	if _season != season:
		_season = season
		_mat.set_shader_parameter("tint",GROUND.SEASONS[season])
	if not is_equal_approx(value,_last):
		_last = value
		_mat.set_shader_parameter("opening",value)
