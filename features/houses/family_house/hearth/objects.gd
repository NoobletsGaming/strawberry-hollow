extends RefCounted
## Moving day. Reuse the permanent carpentry and make the loose pieces here.
## Coordinates stay in the house survey, with north along negative Z.

const OAK = "ce814a"
const HONEY = "eda65a"
const CREAM = "ffedc9"
const TEAL = "62968a"
const SAGE = "95b29b"
const BRASS = "f4b956"
const CLAY = "d75d46"
const BLUE = "557b90"
const LEAF = ["598045","7f9e4d","9fb856","4b7850"]
const LARGE = preload("res://features/houses/family_house/bedroom/carton_large.glb")
const SMALL = preload("res://features/houses/family_house/bedroom/carton_small.glb")
var host
var parent
var shapes = {}
var random = RandomNumberGenerator.new()

func furnish(root):
	host = root
	random.seed = 617
	_kitchen()
	_sitting_room()
	_hall()
	_bedroom()
	_details()
	_threshold()

func _group(label, at=Vector3.ZERO, yaw=0.):
	parent = Node3D.new()
	parent.name = label
	host.add_child(parent)
	parent.position = at
	parent.rotation.y = yaw
	return parent

func _show(mesh, at, col, kind):
	var obj = MeshInstance3D.new()
	obj.mesh = mesh
	obj.material_override = host.paint(Color(col),kind)
	obj.position = at
	parent.add_child(obj)
	return obj

func _block(at, size, col, kind=0, fillet=.009):
	var radius = minf(fillet,size[size.min_axis_index()]*.47)
	var key = str(size,"/",radius)
	if not shapes.has(key):
		var tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var core = size*.5-Vector3.ONE*radius
		for axis in 3:
			var u = (axis+1)%3
			var v = (axis+2)%3
			for side in [-1,1]:
				for i in 5:
					for j in 5:
						for index in ([0,2,1,1,2,3] if side>0 else [0,1,2,1,3,2]):
							var point = Vector3.ZERO
							point[axis] = side*size[axis]*.5
							var a = i+(index%2)
							var b = j+(index>>1)
							point[u] = core[u]*(-1 if a<3 else 1)+radius*[-1.,-.5,0.,0.,.5,1.][a]
							point[v] = core[v]*(-1 if b<3 else 1)+radius*[-1.,-.5,0.,0.,.5,1.][b]
							var center = point.clamp(-core,core)
							var normal = (point-center).normalized()
							tool.set_normal(normal)
							tool.add_vertex(center+radius*normal)
		tool.index()
		shapes[key] = tool.commit()
	return _show(shapes[key],at,col,kind)

func _oval(at, radii, col, kind=0):
	if not shapes.has("egg"):
		var sphere = SphereMesh.new()
		sphere.radius = 1
		sphere.height = 2
		sphere.radial_segments = 16
		sphere.rings = 10
		shapes.egg = sphere
	var piece = _show(shapes.egg,at,col,kind)
	piece.scale = radii
	return piece

func _rod(a,b,r,col,kind=0):
	if not shapes.has("rod"):
		var rod = CylinderMesh.new()
		rod.top_radius = 1
		rod.bottom_radius = 1
		rod.height = 1
		rod.radial_segments = 20
		shapes.rod = rod
	var piece = _show(shapes.rod,(a+b)*.5,col,kind)
	piece.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	piece.scale = Vector3(r,a.distance_to(b),r)
	return piece

# Turned stoneware profiles include the inner wall and a rolled lip.
func _turn(at, rings, col, kind=0):
	var tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings.size()-1:
		for i in 32:
			for corner in [0,1,2,2,1,3]:
				var a = TAU*(i+(corner%2))/32.
				var p = rings[j+(corner>>1)]
				tool.add_vertex(Vector3(cos(a)*p[0],p[1],sin(a)*p[0]))
	tool.generate_normals()
	tool.index()
	return _show(tool.commit(),at,col,kind)

func _vase(at, s, col):
	var piece = _turn(at,[[0,0],[.061,0],[.091,.038],[.103,.096],[.09,.15],[.047,.197],[.046,.226],[.054,.231],[.05,.24],[.036,.24],[.035,.164],[0,.142]],col,6)
	piece.scale = Vector3.ONE*s
	_rod(at+Vector3.UP*.207*s,at+Vector3.UP*.214*s,.048*s,BRASS,6)

func _flowers(at, s, col, petals):
	_vase(at,s,col)
	for i in 13:
		var theta = i*2.4
		var dir = Vector3(cos(theta),0,sin(theta))
		var tip = at+s*(Vector3.UP*(.56-.014*i+random.randf_range(-.025,.025))+dir*(.047+.012*i))
		var base = at+Vector3.UP*.21*s
		_rod(base,tip,.0035*s,"65833e")
		var leaf = _oval(base.lerp(tip,.57)+dir*.035*s,Vector3(.025,.009,.069)*s,LEAF[i%4])
		leaf.rotation = Vector3(-.42,PI*.5-theta,.15)
		var normal = (Vector3.UP+dir*1.46).normalized()
		var axis = Vector3.UP.cross(normal).normalized()
		var color = petals[i%petals.size()]
		for k in 6:
			var offset = axis.rotated(normal,k*PI/3.)
			var petal = _oval(tip+offset*.024*s,Vector3(.015,.008,.024)*s,color)
			petal.basis = Basis(normal.cross(offset),normal,offset).scaled_local(Vector3(.015,.008,.024)*s)
		_oval(tip+normal*.008*s,Vector3.ONE*.013*s,BRASS)

func _plant(at,s,col):
	var pot = _turn(at,[[0,0],[.092,0],[.122,.16],[.132,.16],[.132,.192],[.115,.192],[.111,.15],[0,.14]],col)
	pot.scale = Vector3.ONE*s
	_rod(at+Vector3.UP*.15*s,at+Vector3.UP*.177*s,.112*s,"593e34")
	for i in 23:
		var theta = i*2.4
		var dir = Vector3(cos(theta),0,sin(theta))
		var base = at+Vector3.UP*.172*s
		var mid = base+s*(dir*(.05+.006*i)+Vector3.UP*(.35-.014*i))
		_rod(base,mid,.004*s,LEAF[i%4])
		var leaf = _oval(mid,Vector3(.054,.015,.105)*s,LEAF[i%4])
		leaf.rotation = Vector3(-.98+.068*i,PI*.5-theta,.3)
		var vein = leaf.basis.z*.88
		_rod(mid-vein,mid+vein+Vector3.UP*.024*s,.0025*s,"a8b961")

func _books(at,n):
	for i in n:
		var base = at+Vector3.UP*i*.044
		var col = [CLAY,TEAL,"e1a747",BLUE][i%4]
		var yaw = sin(i*4.)*.14
		_block(base+Vector3.UP*.021,Vector3(.24,.033,.163),CREAM).rotation.y = yaw
		for y in [.003,.039]:
			_block(base+Vector3.UP*y,Vector3(.25,.006,.173),col).rotation.y = yaw
		_block(base+Vector3(0,.021,.082).rotated(Vector3.UP,yaw),Vector3(.248,.041,.014),col).rotation.y = yaw

func _mat(at,size,col):
	var carpet = _show(BoxMesh.new(),at+Vector3.UP*.003,col,10)
	carpet.scale = Vector3(size.x,.005,size.y)
	for side in [-1,1]:
		for i in 38:
			var p = at+Vector3(size.x*(i-18.5)/39.,.004,side*size.y*.5)
			_rod(p,p+Vector3(.006,0,side*.046),.004,"ecd5ae",4)

func _cupboard(x):
	_block(Vector3(x,2.02,-7.644),Vector3(1.14,.985,.322),"658a77")
	for y in [1.525,2.51]:
		_block(Vector3(x,y,-7.615),Vector3(1.18,.056,.384),SAGE)
	_block(Vector3(x,2.56,-7.598),Vector3(1.21,.064,.399),"b9ccab")
	for side in [-1,1]:
		var c = x+side*.283
		_block(Vector3(c,2.02,-7.466),Vector3(.557,.924,.044),SAGE)
		_block(Vector3(c,2.02,-7.438),Vector3(.435,.799,.022),"7f9f8b")
		_block(Vector3(c,2.02,-7.418),Vector3(.397,.759,.027),"abc1a3")
		for i in [-1,0,1]:
			_block(Vector3(c+i*.096,2.02,-7.403),Vector3(.007,.732,.004),"819d87")
		var knob = Vector3(c-side*.215,1.663,-7.38)
		_rod(knob-Vector3.BACK*.07,knob,.018,BRASS,6)
		_oval(knob,Vector3.ONE*.031,BRASS,6)

func _kitchen():
	_group("SundayKitchen")
	for x in [.71,3.31]:
		_cupboard(x)
	for y in [1.69,2.15]:
		_block(Vector3(2.01,y,-7.643),Vector3(1.39,.053,.326),OAK,1)
		for x in [1.48,2.54]:
			_rod(Vector3(x,y-.134,-7.796),Vector3(x,y-.025,-7.536),.013,BRASS,6)
	_plant(Vector3(1.63,2.178,-7.62),.76,CREAM)
	for k in 3:
		var at = Vector3(1.6+k*.215,1.717,-7.6)
		var hue = [CREAM,"f9c470",TEAL][k]
		_turn(at,[[0,0],[.068,0],[.084,.022],[.084,.173],[.074,.203],[0,.203]],hue,6)
		_rod(at+Vector3.UP*.201,at+Vector3.UP*.226,.083,OAK,1)
		_oval(at+Vector3.UP*.24,Vector3.ONE*.021,HONEY)
		_rod(at+Vector3.UP*.05,at+Vector3.UP*.061,.085,"cc6650")
	for i in 4:
		var base = Vector3(2.411,1.717+i*.035,-7.609)
		_turn(base,[[0,0],[.065,0],[.132,.077],[.137,.097],[.123,.097],[.107,.076],[.054,.026],[0,.026]],CREAM if i%2==0 else BLUE,6)
	_vase(Vector3(2.22,2.18,-7.6),1.22,CLAY)
	_vase(Vector3(2.49,2.18,-7.59),.91,CREAM)
	# A pale tile splashback below the open shelves.
	for j in 4:
		for i in 18:
			_block(Vector3(.18+i*.218,1.04+j*.132,-7.799),Vector3(.215,.129,.028),["f4dab0","f8e4c8","f2ddbd"][(i+j)%3],6,.006)
	_block(Vector3(2.02,1.534,-7.775),Vector3(3.91,.031,.057),HONEY,1)
	for i in 2:
		var x = .92+i*.28
		var board = _block(Vector3(x,1.164,-7.685+i*.07),Vector3(.293,.412,.038),[OAK,HONEY][i],1,.018)
		board.rotation = Vector3(-.13,.06,-.14+i*.28)
		_rod(Vector3(x,1.34,-7.7+i*.07),Vector3(x,1.47,-7.71+i*.07),.038,OAK,1)
	_flowers(Vector3(.389,.966,-7.407),1.06,CREAM,["ff9685","fff3de","ef8076"])
	_plant(Vector3(4.49,.966,-6.42),.68,"ffe2af")
	# Fruit and a little cream jug live away from the lunch place settings.
	var bowl = Vector3(3.32,.966,-7.449)
	_turn(bowl,[[0,0],[.106,0],[.155,.042],[.202,.137],[.2,.154],[.185,.15],[.134,.059],[0,.02]],"ffedce",6)
	for i in 8:
		var a = i*TAU/7.
		var p = bowl+Vector3(cos(a)*.121,.14,sin(a)*.121) if i<7 else bowl+Vector3.UP*.199
		_oval(p,Vector3(.062,.061,.063),["d64b39","ed8832","e9ac3b"][i%3],6)
		_rod(p+Vector3.UP*.048,p+Vector3(.01,.079,0),.004,"70422b")
		_oval(p+Vector3(.026,.067,0),Vector3(.026,.006,.012),LEAF[i%4]).rotation.z = .32
	_vase(Vector3(3.77,.965,-7.59),1.12,TEAL)
	# Pot rail near the sink. Keep the reverse lunch camera at z -3.12 clear.
	_rod(Vector3(4.651,1.785,-5.57),Vector3(4.651,1.785,-3.83),.019,BRASS,6)
	for z in [-5.51,-3.88]:
		_rod(Vector3(4.65,1.785,z),Vector3(4.82,1.785,z),.026,OAK)
	for i in 3:
		var z = -5.31+.322*i
		var hue = ["b65c3b",BLUE,"d88b4f"][i]
		_rod(Vector3(4.651,1.78,z),Vector3(4.61,1.49,z),.023,OAK,1)
		_rod(Vector3(4.61,1.49,z),Vector3(4.59,1.45,z),.026,BRASS,6)
		_rod(Vector3(4.56,1.38,z),Vector3(4.68,1.38,z),.12+i*.009,hue,6)
		_rod(Vector3(4.555,1.38,z),Vector3(4.565,1.38,z),.096,BRASS,6)
	_flowers(Vector3(4.562,.966,-4.04),1.18,TEAL,["fff3c7","fff9e2","ffc487"])
	for i in 3:
		var p = Vector3(4.54+i*.081,1.406+i*.106,-7.101)
		_oval(p,Vector3(.035,.035,.014),[CLAY,TEAL,BRASS][i],6)
	_block(Vector3(4.515,1.319,-7.109),Vector3(.178,.217,.004),"fff1c9").rotation.z = .091
	# A little landscape clipped to the refrigerator.
	_block(Vector3(4.513,1.306,-7.104),Vector3(.147,.117,.003),"aed8dc")
	for i in 3:
		_oval(Vector3(4.48+i*.033,1.265,-7.102+i*.001),Vector3(.039,.017+.012*i,.002),LEAF[i])
	_oval(Vector3(4.479,1.332,-7.1),Vector3(.017,.017,.002),BRASS)
	_block(Vector3(4.8,1.071,-6.405),Vector3(.22,.076,1.165),HONEY,1)
	_block(Vector3(4.794,2.41,-6.405),Vector3(.15,.29,1.23),SAGE)
	# Small painted cornice also covers the interior edge of the window lintel.
	_block(Vector3(4.739,2.57,-6.405),Vector3(.237,.06,1.27),CREAM)
	for z in [-6.956,-5.847]:
		_block(Vector3(4.79,1.682,z),Vector3(.093,1.191,.078),CREAM)

# Layered, cut-paper pictures. All marks are physical layers within the frame.
func _print(at, s, variant, yaw=0.):
	var saved = parent
	var frame = _group("Hills" if variant==0 else "Botanical",at,yaw)
	frame.scale = Vector3.ONE*s
	_block(Vector3(0,0,-.046),Vector3(.442,.603,.067),"7a4931",1)
	_block(Vector3.ZERO,Vector3(.66,.794,.04),"995532",1)
	_block(Vector3(0,0,.023),Vector3(.61,.743,.009),HONEY)
	_block(Vector3(0,0,.031),Vector3(.587,.72,.01),CREAM)
	_block(Vector3(0,0,.038),Vector3(.473,.59,.007),["85b8b8","53796c","eb9776"][variant])
	if variant==0:
		_oval(Vector3(.085,.15,.044),Vector3(.083,.083,.006),"ffe398")
		for i in 5:
			var x = [-.084,.074,-.069,.06,-.059][i]
			_oval(Vector3(x,-.061-i*.039,.049+.004*i),Vector3(.227-abs(x),.133,.004),["597e85","73958c","618462","9da647","ebba66"][i])
		for i in 3:
			var x = -.143+i*.057
			_rod(Vector3(x,-.208,.075),Vector3(x,-.043,.075),.008,"774532")
			_oval(Vector3(x,-.046+.061*sin(i*2.),.077+i*.002),Vector3(.049,.104,.005),"346155")
	else:
		for i in 3:
			var x = -.137+i*.137
			var center = Vector3(x,.074+.115*sin(1.7*i),.062)
			_rod(Vector3(0,-.24,.055),center,.006,"cdd288")
			for k in 7:
				var ang = k*TAU/7.
				_oval(center+Vector3(sin(ang),cos(ang),0)*.044,Vector3(.022,.038,.006),[CREAM,"fec17a","fff7d2"][i]).rotation.z = -ang
			_oval(center+Vector3.BACK*.01,Vector3(.031,.031,.01),"e57a37")
			_oval(Vector3(x*.66,-.116,.074),Vector3(.039,.092,.006),"afc06a").rotation.z = x*-5.
	parent = saved

func _sitting_room():
	_group("Afternoon")
	_mat(Vector3(-3.34,0,-3.225),Vector2(2.06,2.84),"b76349")
	_books(Vector3(-3.69,.552,-3.68),2)
	_flowers(Vector3(-3.682,.552,-2.915),.636,"96c1bc",["fffaf1","ffe8a3"])
	_plant(Vector3(-4.378,.652,-2.655),.53,"dd9657")
	_print(Vector3(-4.783,1.74,-1.95),1.02,1,PI/2)
	_print(Vector3(-4.783,1.735,-4.73),.95,2,PI/2)
	# The shallow built-in follows the existing stair cheek. Shut below,
	# open above, with the first books out and a few empty pigeonholes.
	_group("UnderTheStairs",Vector3(0,0,-6.47))
	for i in 15:
		var x = -3.35+i*.25
		var h = (x+3.55)*.698
		_block(Vector3(x,h*.5,-.067),Vector3(.249,h,.125),"81a28f",8)
	_block(Vector3(-1.585,.08,.012),Vector3(3.83,.14,.12),"557c6f",8)
	_block(Vector3(-1.588,1.459,.012),Vector3(5.07,.112,.117),TEAL).rotation.z = .6147
	for i in 5:
		var x = -2.08+i*.49
		_block(Vector3(x,.45,.041),Vector3(.48,.621,.054),SAGE,8)
		_block(Vector3(x,.448,.069),Vector3(.376,.505,.018),"719885")
		_block(Vector3(x,.448,.08),Vector3(.339,.469,.018),"99b59c")
		_oval(Vector3(x+.154,.658,.11),Vector3.ONE*.024,BRASS,6)
	for i in 3:
		var y = .795+i*.478
		var w = 2.71-i*.678
		_block(Vector3(.385-w*.5,y,.008),Vector3(w,.055,.232),HONEY,1)
		_block(Vector3(.36,y+.245,.007),Vector3(.055,.474,.229),SAGE)
	for i in 7:
		var h = .195+random.randf_range(.01,.134)
		var x = -1.46+i*.067
		_block(Vector3(x,.824+h*.5,.005),Vector3(.065,h,.168),[CLAY,BLUE,CREAM,TEAL,HONEY][i%5])
		for dh in [.03,h-.043]:
			_block(Vector3(x,.824+dh,.091),Vector3(.058,.009,.005),BRASS)
	_books(Vector3(-.67,.825,0),4)
	_plant(Vector3(.134,1.304,.003),.57,CREAM)
	_vase(Vector3(-.363,1.305,.007),.98,TEAL)
	_books(Vector3(-.047,1.783,-.004),2)
	_block(Vector3(-.075,.987,.003),Vector3(.604,.324,.185),"c89763",4,.03)
	for i in 6:
		_block(Vector3(-.075,.872+i*.044,.094),Vector3(.596,.02,.015),"eec48a",4)
	_block(Vector3(-.075,1.013,.103),Vector3(.154,.057,.012),"885135")

func _sconce(at):
	_oval(at,Vector3(.096,.158,.034),OAK,1)
	var base = at+Vector3(0,-.03,.164)
	_rod(at+Vector3.DOWN*.061,base,.019,BRASS,6)
	_rod(base,base+Vector3.UP*.063,.054,BRASS,6)
	_oval(base+Vector3.UP*.117,Vector3(.097,.129,.097),"ffe0ad",11)
	_rod(base+Vector3.UP*.208,base+Vector3.UP*.223,.076,BRASS,6)
	var lamp = OmniLight3D.new()
	parent.add_child(lamp)
	lamp.position = base+Vector3.BACK*.084
	lamp.light_color = Color("ffb456")
	lamp.light_energy = .145
	lamp.omni_range = 1.32
	lamp.shadow_enabled = false

func _hall():
	_group("Landing")
	for i in 3:
		_print(Vector3(-3.03+i*1.19,2.1+i*.803,-7.766),.848,[2,0,1][i])
	_sconce(Vector3(-4.244,1.93,-7.764))
	_sconce(Vector3(.989,4.863,-7.765))
	_print(Vector3(1.737,4.44,-7.781),.72,1)
	_print(Vector3(2.298,4.54,-6.333),.89,0,-PI/2.)
	_mat(Vector3(1.435,3,-5.099),Vector2(1.26,2.323),"588e8d")
	# Door stop, shaped casings and a narrow transom moulding on both faces.
	for side in [-1,1]:
		var z = -3.55+side*.099
		for x in [1.007,2.293]:
			_block(Vector3(x,4.149,z),Vector3(.112,2.297,.068),CREAM)
			_block(Vector3(x,3.105,z),Vector3(.145,.21,.095),HONEY,1)
			_block(Vector3(x,4.288,z+side*.035),Vector3(.027,2.024,.021),"e2bc85")
		_block(Vector3(1.65,5.278,z),Vector3(1.411,.124,.087),CREAM)
		_block(Vector3(1.65,5.366,z),Vector3(1.493,.058,.122),HONEY,1)
	# Landing skirting stops at the jambs.
	_block(Vector3(1.468,3.081,-7.775),Vector3(1.761,.16,.069),CREAM)
	_group("PegRail")
	_block(Vector3(4.762,1.496,-1.05),Vector3(.104,.161,1.46),OAK,1)
	for j in 5:
		var p = Vector3(4.72,1.485,-1.62+j*.285)
		_rod(p,p+Vector3(-.101,.029,0),.016,BRASS,6)
		_oval(p+Vector3(-.101,.029,0),Vector3.ONE*.032,HONEY)
	# Straw sunhat with a faded red ribbon.
	var hat = Vector3(4.601,1.363,-.76)
	_oval(hat,Vector3(.033,.282,.288),"f4c479",4)
	_oval(hat+Vector3.LEFT*.042,Vector3(.134,.157,.155),"e9ae59",4)
	_rod(hat+Vector3.LEFT*.028,hat+Vector3.LEFT*.076,.158,CLAY,4)
	_mat(Vector3(2.926,0,-.872),Vector2(1.229,.772),"528984")

func _linen(side, centre, outer, drop):
	# The folds gather under their ties then fan out below. The existing
	# breeze node drives the fabric and retains the casement's sightline.
	var tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 36:
		for j in 24:
			for corner in [0,1,2,2,1,3,0,2,1,2,3,1]:
				var u = float(i+corner%2)/36.
				var v = float(j+(corner>>1))/24.
				var pinch = exp(-pow((v-.839)*6.22,2.))
				# The tie sits just above the sill. The gently flared edge
				# sweeps across the two upper corners when looking outside.
				var flare = smoothstep(.0,.62,v)*(1.-pinch)
				var width = .361-.217*pinch+.025*v+.293*flare
				var t = u*TAU*4.+.3*sin(8.*v)
				var ripple = (.038-.021*pinch)*sin(t)
				var p = centre+Vector3(-.092-.032*v+ripple-.07*pow(v,6.),-drop*v-.021*cos(t)*v,side*(outer+(u-.5)*width+.058*pinch+.104*flare*u))
				tool.set_normal(Vector3(-1,0,side*.6*cos(t)).normalized())
				tool.add_vertex(p)
	tool.index()
	var sheet = _show(tool.commit(),Vector3.ZERO,"fff1cc",4)
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var tie = centre+Vector3(-.119,-drop*.839,side*(outer+.058))
	_oval(tie,Vector3(.053,.053,.098),HONEY,4)
	# The tie pin echoes the round leaflets in the woodland.
	_oval(tie+Vector3.LEFT*.046,Vector3(.024,.037,.037),"98622f",6)
	var pin = tie+Vector3.LEFT*.067
	for j in 3:
		var a = TAU*j/3.
		var v = Vector3(0,cos(a),sin(a))
		var leaf = _oval(pin+v*.016,Vector3(.006,.016,.012),["8eaf71","7b9a61","668453"][j],6)
		leaf.rotation.x=a
	_oval(pin+Vector3.LEFT*.006,Vector3(.005,.008,.008),BRASS,6)
	for k in 5:
		var loop = centre+Vector3(-.095,.012,side*(outer+(k-2)*.082))
		_rod(loop,loop+Vector3.UP*.054,.013,CREAM,4)

func _bedroom():
	_group("SunRoom")
	# Two unsorted cartons and a stack of books against the north wall.
	for i in 2:
		var carton = (LARGE if i==0 else SMALL).instantiate()
		parent.add_child(carton)
		carton.position = Vector3(4.462,3.+i*.406,-3.115)
		carton.rotation.y = .19 if i else -.14
		for item in carton.find_children("*","MeshInstance3D",true,false):
			host._finish(item,"Cartons")
	# A narrow shelf sits well above the adventure box and its moving flaps.
	_block(Vector3(.71,4.514,-1.509),Vector3(.238,.056,1.439),OAK,1)
	for z in [-.988,-2.057]:
		_rod(Vector3(.599,4.29,z),Vector3(.799,4.496,z),.018,BRASS,6)
	_plant(Vector3(.704,4.542,-.992),.697,CREAM)
	_books(Vector3(.702,4.542,-1.502),3)
	_vase(Vector3(.701,4.542,-1.923),.868,CLAY)
	# Built-up aprons and returns live on the inside of the window reveals.
	_block(Vector3(4.754,3.673,-2),Vector3(.204,.08,1.579),HONEY,1)
	_block(Vector3(4.775,3.597,-2),Vector3(.107,.101,1.415),CREAM)
	for z in [-2.657,-1.343]:
		_block(Vector3(4.79,4.462,z),Vector3(.077,1.5,.111),OAK,1)
	_block(Vector3(4.786,5.222,-2),Vector3(.124,.105,1.483),HONEY,1)
	_block(Vector3(3,3.665,-.214),Vector3(1.648,.083,.211),HONEY,1)
	_block(Vector3(3,3.579,-.194),Vector3(1.495,.09,.134),CREAM)
	for x in [2.25,3.75]:
		_block(Vector3(x,4.448,-.211),Vector3(.117,1.501,.085),CREAM)
	_block(Vector3(3,5.251,-.202),Vector3(1.602,.109,.104),OAK,1)
	_rod(Vector3(4.718,5.354,-2.941),Vector3(4.718,5.354,-1.059),.023,OAK,1)
	for z in [-2.941,-1.059]:
		_oval(Vector3(4.718,5.354,z),Vector3.ONE*.055,BRASS,6)
	parent = host.get_parent().get_node("EastCurtain")
	for old in parent.get_children():
		if old is MeshInstance3D:
			old.hide()
	for side in [-1,1]:
		_linen(side,Vector3(4.81,5.295,-2),.705,1.637)

# The ramp and landing colliders are already continuous. The visible upper
# mesh stops short of the last step. Join the deck and finish its underside.
func _landing():
	_group("LandingJoin")
	_block(Vector3(1.006,2.863,-7.178),Vector3(.997,.242,1.478),"f5d7af")
	_block(Vector3(1.018,2.74,-7.179),Vector3(.983,.024,1.48),"efdbb4")
	for i in 7:
		var z = -6.44-(i+.5)*1.56/7.
		_block(Vector3(1.016,2.99,z),Vector3(.969,.02,.221),["cd8350","c47d4c","d18954","cb8551"][i%4],2,.002)
	_block(Vector3(.516,2.976,-7.167),Vector3(.063,.048,1.45),HONEY,7)
	# Deep, stepped cornice on the inside of the kitchen corner.
	_group("KitchenCornice")
	_block(Vector3(4.321,2.579,-7.052),Vector3(1.119,.317,1.634),"e3c6a5")
	_block(Vector3(4.306,2.41,-7.035),Vector3(1.151,.083,1.662),"ffe5bd")
	_block(Vector3(4.312,2.353,-7.058),Vector3(1.11,.047,1.628),OAK,1)
	_block(Vector3(4.616,2.535,-5.008),Vector3(.418,.407,2.527),"f4d5ab")
	_block(Vector3(4.598,2.349,-5.001),Vector3(.46,.061,2.526),HONEY,1)
	for z in [-5.538,-4.868,-4.198]:
		_block(Vector3(4.397,2.547,z),Vector3(.042,.267,.639),CREAM)
		_block(Vector3(4.365,2.544,z),Vector3(.031,.205,.568),SAGE)
	# Tiered trim above the arch. It stays on the hall side of the jamb.
	_group("InnerDoorCap")
	_block(Vector3(3,2.378,-.241),Vector3(1.671,.069,.161),HONEY,1)
	_block(Vector3(3,2.328,-.24),Vector3(1.583,.052,.119),CREAM)
	for x in [2.294,3.706]:
		_block(Vector3(x,1.159,-.231),Vector3(.089,2.28,.093),CREAM)
		_block(Vector3(x,.136,-.237),Vector3(.143,.272,.121),HONEY,1)
		_block(Vector3(x,2.24,-.24),Vector3(.145,.129,.127),HONEY,1)

# Hand sewn pennants stay above the headboard and out of the window light.
func _garland():
	_group("LittleFlags")
	var prev = Vector3.ZERO
	for i in 33:
		var u = i/32.
		var p = Vector3(2.434+1.97*u,4.873-.348*4.*u*(1.-u),-3.416+.076*sin(PI*u))
		if i>0:
			_rod(prev,p,.006,"99542e")
		prev = p
		if i in [0,32]:
			_rod(p,p+Vector3.FORWARD*.085,.019,HONEY)
			_oval(p,Vector3.ONE*.028,BRASS)
		elif i%4==0:
			var hue = [CLAY,"e9ab3e",TEAL,"ffedde","d97762","90b1ab","efb949"][i/4-1]
			var tilt = atan((u-.5)*1.414)
			var tool = SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			var corners = [Vector3(-.1,0,0),Vector3(.1,0,0),Vector3(.008,-.24,.03)]
			for j in [0,1,2,0,2,1]:
				tool.set_normal(Vector3.BACK)
				tool.add_vertex(corners[j])
			var flag = _show(tool.commit(),p,hue,4)
			flag.rotation.z = tilt
			_rod(p+Vector3.LEFT.rotated(Vector3.BACK,tilt)*.1,p+Vector3.RIGHT.rotated(Vector3.BACK,tilt)*.1,.012,hue,4)
			_oval(p+Vector3(0,-.073,.011).rotated(Vector3.BACK,tilt),Vector3(.024,.024,.006),CREAM if i!=16 else CLAY,4)

func _bird(at,s,yaw):
	_group("Robin",at,yaw).scale = Vector3.ONE*s
	_oval(Vector3.ZERO,Vector3(.357,.398,.038),OAK,1)
	_oval(Vector3(0,0,.028),Vector3(.337,.378,.025),BRASS,6)
	_oval(Vector3(0,0,.04),Vector3(.317,.357,.023),"ffe8bc")
	_rod(Vector3(-.222,-.177,.075),Vector3(.213,-.119,.075),.013,"825135")
	for x in [-.046,.032]:
		_rod(Vector3(x,-.161,.076),Vector3(x+.01,-.066,.076),.006,"86532c")
	_oval(Vector3(-.124,-.049,.072),Vector3(.043,.128,.015),BLUE).rotation.z = -1.018
	_oval(Vector3(.01,.019,.073),Vector3(.139,.151,.02),BLUE)
	_oval(Vector3(.054,.003,.083),Vector3(.098,.115,.019),"e86b44")
	_oval(Vector3(-.06,.008,.101),Vector3(.059,.114,.018),"77aaa1").rotation.z = -.837
	_oval(Vector3(.099,.118,.092),Vector3.ONE*.018,"4e3734")
	_oval(Vector3(.156,.079,.085),Vector3(.036,.014,.013),"c07d27")
	for i in 3:
		_oval(Vector3(-.179+i*.043,.136+i*.039,.076),Vector3(.022,.046,.012),LEAF[i]).rotation.z = .3+i*.51

func _details():
	_landing()
	_garland()
	_bird(Vector3(1.235,1.72,-.19),1.33,PI)
	_bird(Vector3(-1.133,4.46,-4.63),.93,PI/2.)
	# A cream and coral tea towel over the unused end of the return.
	_group("TeaTowel")
	for j in 14:
		var z = -4.628+.023*j
		var c = CLAY if j in [1,3,10,12] else CREAM
		_block(Vector3(4.302,.975,z),Vector3(.255,.014,.024),c,4)
		_block(Vector3(4.173,.818,z),Vector3(.015,.317+sin(j*.7)*.012,.024),c,4)
	# Brass loops hold the pans on the rail.
	for i in 3:
		var p = Vector3(4.65,1.795,-5.31+.322*i)
		var hook = TorusMesh.new()
		hook.inner_radius = .028
		hook.outer_radius = .039
		_show(hook,p,BRASS,6).rotation.x = PI*.5
	# Warm backsplash return and shorter rail below the stove.
	_block(Vector3(4.065,.476,-7.509),Vector3(.2,.882,.562),SAGE)
	_block(Vector3(4.071,.918,-7.509),Vector3(.201,.087,.655),"f8e2c6")

	# The original chair spindles finish just above the boards. Give each a
	# turned foot and a felt pad without moving the seat or the lunch actors.
	for x in [2.05,3.05]:
		for z in [-4.12,-5.78]:
			for u in [-.192,.192]:
				for v in [-.18,.18]:
					var point = Vector3(x+u,0,z+v)
					_rod(point,point+Vector3.UP*.01,.026,"764333")
					_rod(point+Vector3.UP*.009,point+Vector3.UP*.033,.027,OAK,1)
	# A rebated apron ties the underside of the landing to its guard.
	_group("LandingApron")
	_block(Vector3(-1.696,2.865,-6.443),Vector3(4.435,.261,.097),"f1d4a5")
	_block(Vector3(-1.696,2.974,-6.463),Vector3(4.438,.059,.122),OAK,1)
	_block(Vector3(-1.696,2.754,-6.464),Vector3(4.438,.047,.104),HONEY,1)

# Interior face of the porch joinery. The moving leaf and coir mat are
# owned by the arrival and garden, respectively. All trim stays in the hall.
func _threshold():
	_group("Threshold")
	var green = "42675a"
	_block(Vector3(3,.006,-.121),Vector3(1.158,.012,.222),"925536",1,.004)
	for z in [-.211,-.058]:
		_block(Vector3(3,.013,z),Vector3(1.151,.006,.018),"dfac5e",6,.002)
		for i in 6:
			_oval(Vector3(2.492+i*.203,.0164,z),Vector3(.004,.0015,.004),"7a472b",6)
	for side in [-1,1]:
		var x = 3.+side*.632
		_block(Vector3(x,.87,-.274),Vector3(.028,1.45,.029),green,0)
		_block(Vector3(x,1.59,-.285),Vector3(.129,.067,.071),green)
		_block(Vector3(x,1.626,-.285),Vector3(.117,.016,.061),HONEY,1)
		_block(Vector3(x,.134,-.272),Vector3(.08,.265,.036),green)
		_block(Vector3(x,.271,-.272),Vector3(.105,.029,.045),HONEY,1)
	for ring in 2:
		var prev=Vector3.ZERO
		for j in 41:
			var a = j*PI/40.
			var p=Vector3(3,1.59,-.278)+Vector3(cos(a),sin(a),0)*(.632+ring*.032)
			if j>0:
				var edge=(p-prev).normalized()*.0007
				_rod(prev-edge,p+edge,.014 if ring==0 else .006,green if ring==0 else HONEY,ring)
			prev=p
	_block(Vector3(3,2.239,-.282),Vector3(.087,.066,.058),green)
	_oval(Vector3(3,2.239,-.313),Vector3(.019,.019,.009),BRASS,6)

# The park has its own environment after departure. Until then, use the
# same directional cloud field for the patches of sky seen from inside.
# No pane, camera override, lighting change or second landscape.
func make_sky():
	var sky = MeshInstance3D.new()
	sky.name="SkyThroughTheWindows"
	var shell=BoxMesh.new()
	shell.size=Vector3(720,720,720)
	sky.mesh=shell
	sky.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	var finish=ShaderMaterial.new()
	finish.shader=Shader.new()
	finish.shader.code="""
shader_type spatial;
render_mode unshaded,cull_front,fog_disabled,depth_draw_never;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
// Matches the park.gd sky south and east of the house.
float sky_hash(vec2 p){
 vec3 a=fract(vec3(p.xyx)*.1031);
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
float billow(vec2 uv){
 vec2 p=floor(uv),f=fract(uv);f=f*f*(3.-2.*f);
 return mix(mix(sky_hash(p),sky_hash(p+vec2(1,0)),f.x),mix(sky_hash(p+vec2(0,1)),sky_hash(p+1.),f.x),f.y);
}
void fragment(){
 vec3 eye=CAMERA_POSITION_WORLD;
 if(abs(eye.x)>5.2 || eye.z< -8.1 || eye.z>.02 || eye.y<.08 || eye.y>5.99) discard;
 vec3 dir=normalize(world-eye);
 float h=max(dir.y,0.);
 vec3 blue=mix(vec3(.88,.77,.65),vec3(.125,.47,.94),smoothstep(.0,.37,h));
 vec2 uv=dir.xz*vec2(2.1,2.8)/(.23+h);
 float shape=billow(uv)*.57+billow(uv*2.46)*.29+billow(uv*6.)*.1+billow(uv*13.5)*.04;
 float cloud=smoothstep(.53,.68,shape+.065*cos(uv.x*2.))*smoothstep(.0,.19,h);
 vec3 sunlit=mix(vec3(1.08,.83,.82),vec3(1.55,1.35,1.19),smoothstep(.5,.79,shape));
 ALBEDO=.92*mix(vec3(.53,.655,.705),mix(blue,sunlit,cloud),.44*smoothstep(.01,.23,h));
}"""
	sky.material_override=finish
	sky.visible=false
	host.add_child(sky)
	return sky
