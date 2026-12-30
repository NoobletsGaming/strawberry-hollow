extends RefCounted
## Street planting measured against the survey. Reuse a handful of clumps
## with independent poses. Reserve the gate, the lay-by and the park path.

const COPSE := preload("res://features/hollow/art/coppice.gd")
const BRANCH := preload("res://tools/hollow/street/sprigs.gd")
const OAK := preload("res://tools/hollow/street/joinery.gd")
const PETAL := preload("res://features/hollow/art/bracts.gdshader")
const WAY := preload("res://levels/act_i/sunlit_hollow/paving.gd")
const UP := Vector3.UP
var rng := RandomNumberGenerator.new()
var data: Object
var garden: Node3D
var lane := WAY.new()
var holds := {}
var models := {}
var mats := {}
var colour := ShaderMaterial.new()
var hardware := OAK.new()
var under := 0

func _prepare() -> void:
	colour.shader = PETAL
	var brush := COPSE.new().crown_mesh(true)
	for name: StringName in [&"ShrubDark",&"ShrubLight",&"Middle",&"Light",&"Deep",&"Cherry"]:
		models[name] = brush
		mats[name] = COPSE.paint(name)
	for i in 4:
		var turf := BRANCH.new()
		turf.tuft(i)
		models["Turf"+str(i)] = turf.mesh(colour)
		var thorn := BRANCH.new()
		thorn.sprig(i)
		models["Hawthorn"+str(i)] = thorn.mesh(colour)
	for i in 5:
		var roses := BRANCH.new()
		roses.mound(i)
		models["Geranium"+str(i)] = roses.mesh(colour)
	for i in 2:
		var ivy := BRANCH.new()
		ivy.bushy(i)
		models["Ivy"+str(i)] = ivy.mesh(colour)
	var trunk := ShaderMaterial.new()
	trunk.shader = preload("res://features/hollow/art/alder.gdshader")
	models["Alder"] = COPSE.new().trunk(true,trunk)

func at(x: float,z: float) -> Vector3:
	var p:=Vector3(x,.0,z)
	p.y=data.get_height(p)
	return p if is_finite(p.y) else Vector3(x,0.,z)

func _plant(label: String,p: Vector3,size: Vector3,reach: int,angle:=INF,leans:=.0) -> void:
	var width := 28. if reach<65 else 58.
	var slot := Vector4i(floori(p.x/width),floori(p.z/width),reach,0)
	var id := "%s_%s" % [label,slot]
	if not holds.has(id):
		holds[id]=[label,[],reach]
	var turn := rng.randf()*TAU if is_inf(angle) else angle
	var basis := Basis(UP,turn)*Basis(Vector3.RIGHT,leans)
	holds[id][1].append(Transform3D(basis.scaled_local(size),p))

func _bunches() -> void:
	for group: Array in holds.values():
		var label: String=group[0]
		var poses: Array=group[1]
		var mesh := MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.mesh=models[label]
		mesh.instance_count=poses.size()
		for i in poses.size():
			mesh.set_instance_transform(i,poses[i])
		var plant := MultiMeshInstance3D.new()
		plant.name=label+str(garden.get_child_count())
		plant.multimesh=mesh
		if mats.has(label):
			plant.material_override=mats[label]
		plant.visibility_range_end=group[2]
		plant.visibility_range_end_margin=minf(2.4,plant.visibility_range_end*.05)
		plant.extra_cull_margin=.1
		if label.begins_with("Ivy") or label.begins_with("Turf"):
			plant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		garden.add_child(plant)
		under+=poses.size()

func build(host: Node3D,land: Object,lime: ShaderMaterial) -> void:
	rng.seed = 954062
	garden=host
	data=land
	_prepare()
	_gardens()
	_hills()
	_residential()
	_moving_day()
	_bunches()
	var fence := hardware.finish(garden,"RailsPostsAndClimbers",lime)
	fence.visibility_range_end=91.
	print("Street planting ",under," clumps in ",holds.size()," batches.")

func _turf(point: Vector3,s: float,hue:=0) -> void:
	_plant("Turf"+str(hue),point,Vector3.ONE*s,21 if hue in [0,3] else 33)

func _flowers(where: Vector3,id: int,s:=1.) -> void:
	_plant("Geranium"+str(id),where,Vector3(s,rng.randf_range(.85,1.14)*s,s),38)

func _shrub(where: Vector3,w: float,h: float,bright:=false,near:=false) -> void:
	var pose := where + UP*h*.325
	var size := Vector3(w,h,w*rng.randf_range(.78,1.08))
	_plant("ShrubLight" if bright else "ShrubDark",pose,size,83)
	if near:
		_plant("Ivy1" if bright else "Ivy0",pose,size*1.082,29)

func _hedge(a: Vector3,b: Vector3,tall: float,wide: float,trimmed:=true,near:=false) -> void:
	var n := maxi(1,roundi(a.distance_to(b)/(wide*.51)))
	for i in n+1:
		var p := a.lerp(b,float(i)/n)
		var size := tall*rng.randf_range(.93,1.058) if trimmed else tall*rng.randf_range(.49,1.38)
		_shrub(p,wide*rng.randf_range(.89,1.17),size,rng.randf()>.69,near)
		if near and (i%3==0 or i%13==2):
			_flowers(p+Vector3(rng.randf_range(-.148,.148),size*.397,.187*wide),i%4,minf(.77,size*.77))

func _climb(p: Vector3,h: float,direction: float=1.) -> void:
	var last := p
	for i in 19:
		var f:=float(i+1)/19.
		var range_ := smoothstep(.56,1.,f)
		var point := p+Vector3((.049*sin(i*1.71)+range_*.534)*direction,f*h,.035*cos(i*.6))
		hardware.post(last,point,.027,Color("#613916"),1.,5)
		_plant("Hawthorn"+str(rng.randi_range(0,3)),point,Vector3.ONE*rng.randf_range(.48,.89),28)
		if i%3==1:
			_plant("Ivy0",point,Vector3(.456,.48,.266),29)
		last=point

func _gardens() -> void:
	# Each front door has a path, low lantern and two planted sides.
	for site in [Vector3(-39.,.0,7.),Vector3(-29.,.0,7.),Vector3(-19.,.0,4.88),
			Vector3(-45.,.0,-1.),Vector3(-32.,.0,-4.),Vector3(-20.,.0,-6.)]:
		var p: Vector3=site+Vector3.BACK*3.094
		var left:=p-Vector3.RIGHT*3.34
		var right:=p+Vector3.RIGHT*3.27
		_hedge(left+Vector3.BACK*.49,p+Vector3(.23,0,.49),.62,.706,true,true)
		_hedge(p+Vector3(2.26,0,.39),right+Vector3.BACK*.39,.56,.656,true,true)
		_hedge(left,left+Vector3.FORWARD*6.4,1.052,.94,false,true)
		_climb(p+Vector3(-2.77,.33,.044),3.13,1.)
		_climb(p+Vector3(2.73,.25,.044),2.81,-1.)
		var sill:=p+Vector3(-1.41,.782,.184)
		hardware.timber(sill,Vector3(1.643,.216,.345),Color("#ab4d2f"),Basis.IDENTITY,.045)
		hardware.timber(sill+UP*.081,Vector3(1.717,.084,.383),Color("#e19156"),Basis.IDENTITY,.035)
		for j in 4:
			_flowers(sill+Vector3((j-1.5)*.356,.072,.0),0 if j%2==0 else 1,.44)
		var lamp:=p+Vector3(2.124,1.953,.211)
		hardware.post(lamp,lamp+Vector3.FORWARD*.35,.042,Color("#453636"),.7)
		hardware.bead(lamp-UP*.21,Vector3(.138,.176,.138),Color("#ffcd62"))
		hardware.beat_cap(lamp-UP*.069,.189)
		hardware.beat_cap(lamp-UP*.345,.131)
		var landing:=p+Vector3(1.23,.014,.581)
		for i in 5:
			hardware.timber(landing+Vector3(0,.03,.199*(i-2)),Vector3(1.46,.127,.203),Color("#d5a57d").lightened(.092*(i%2)),Basis.IDENTITY,.028)
		if p.z>9.:
			_hedge(right+Vector3(0.,.0,.28),right+Vector3(1.125,.0,.36),1.4,1.28,false)
			_shrub(right+Vector3(.66,0.,-1.2),2.,1.87,true)
	for i in 2:
		var start:=Vector3(-52.-2.17*i,.0,7.48)
		_hedge(start,start+Vector3(5.,0.,1.93),1.146,.92,false,true)
		for j in 6:
			_flowers(start+Vector3(j*.96,.04,j*.39+.835),(i+j)%4,1.12)

func _copse(p: Vector3,s: float,blossom:=false) -> void:
	var h:=s*rng.randf_range(.86,1.08)
	_plant("Alder",p+UP*(h*.282-.126),Vector3(h*.073,h*.602,h*.073),181)
	var tint: Array[String]=["Middle","Light","Light","Deep"]
	for i in 6:
		var a:=i*2.4+rng.randf_range(-.18,.18)
		var d:=Vector3(cos(a),0.,sin(a))*h*(.0 if i==0 else .226)
		var pos:=p+d+UP*h*(.811 if i==0 else rng.randf_range(.527,.717))
		var r:=h*(.669 if i==0 else rng.randf_range(.407,.552))
		var label: String = tint[rng.randi_range(0,3)]
		if blossom and i!=2:
			label="Cherry"
		_plant(label,pos,Vector3(r,r*rng.randf_range(.83,1.01),r),181)

func _hills() -> void:
	var x: float = -68.
	while x<94.:
		var z:=rng.randf_range(-44.8,-41.8)
		var gap:=rng.randf_range(2.4,4.85)
		if x> -49. and (x< -3. or x>3.):
			_copse(at(x,z),rng.randf_range(5.32,11.73),absf(x-29.)<1.27)
			for i in 3:
				_shrub(at(x+i*.94,z+1.81),rng.randf_range(1.56,3.9),rng.randf_range(2.3,5.4),i==1)
		x+=gap
	for i in 40:
		var z:float=rng.randf_range(-36.98,-20.46)
		var spot:=at(rng.randf_range(-47.6,3.45),z)
		_copse(spot,rng.randf_range(6.68,14.4),i%7==1)
		for j in 4:
			_shrub(spot+Vector3(j-1.5,.0,1.3),rng.randf_range(2.96,4.14),rng.randf_range(2.5,6.47),i%7==2)
	for i in 17:
		var spot:=at(-53.8+rng.randf_range(-.64,1.34),5.86-i*2.36)
		_copse(spot,rng.randf_range(4.87,8.47),i==6)
		_shrub(spot+Vector3(1.54,0.,.0),2.63,3.19,i%3==1)
	# Shore-side thickets at several levels keep the pier and water open.
	for i in 204:
		var a:=rng.randf_range(.59,5.63)
		var p:=at(-112.+cos(a)*rng.randf_range(49.,53.),sin(a)*rng.randf_range(47.,51.))
		if p.x< -164. or p.y>2.1 or lane.road_dist(Vector2(p.x,p.z))<4.85:
			continue
		_shrub(p,rng.randf_range(1.41,3.57),rng.randf_range(1.744,3.76),i%4==1)
		if i%4==1:
			_copse(p,rng.randf_range(6.73,11.75),i%13==1)
	for i in 23:
		var q:=at(-123.+i*2.948,-120.7+i*2.992)
		if lane.road_dist(Vector2(q.x,q.z))<7.3:
			continue
		_copse(q,rng.randf_range(4.77,9.37),i%6==1)

func _residential() -> void:
	# Keep the ride's clear sightline low on either side of the road.
	for i in range(8):
		var a: Vector2=WAY.STREETS[i]
		var b: Vector2=WAY.STREETS[i+1]
		var along:=a.direction_to(b)
		var across:=Vector2(-along.y,along.x)
		var length:=a.distance_to(b)
		var count:=int(length*8.6)
		for side: float in [-1.,1.]:
			for j in count:
				var f:float=(j+rng.randf())/count
				var separation:=rng.randf_range(3.02,4.08)
				var point:=a.lerp(b,f)+across*separation*side
				if point.x> -16. or (point.x > -44.55 and point.y>5. and point.y<14.):
					continue
				var anchor:=at(point.x,point.y)
				var clear:=lane.road_dist(point)
				if clear<.382 or absf(anchor.y)>.48:
					continue
				var height:=rng.randf_range(.39,1.1)
				var style:=0
				if (j%9<4 and j%3!=0) or rng.randf()<.065:
					style=1 if rng.randf()<.73 else 2
				_turf(anchor,height,style)
				if j%2==0:
					var close:=point-across*side*.312
					if lane.road_dist(close)>.402:
						_turf(at(close.x,close.y),height*.82,0)
				if j%21==3 and i<7:
					var far:=point+across*side*rng.randf_range(.7,1.82)
					if lane.road_dist(far)<1.24 or (far.x> -65. and absf(far.y)<4.5):
						continue
					var bush:=at(far.x,far.y)
					if bush.y<-.01:
						continue
					_shrub(bush,rng.randf_range(.74,2.28),rng.randf_range(.71,1.16),j%4<2)
					if j%3==0:
						_flowers(anchor,0 if j%8<4 else 1,rng.randf_range(.36,.93))
	# Green mass low down on the cut bank.
	for i in 87:
		var x:=rng.randf_range(-115.,-75.)
		var z:=x+17.36+rng.randf_range(.0,9.9)
		if lane.road_dist(Vector2(x,z))<5.38:
			continue
		var point:=at(x,z)
		_shrub(point,rng.randf_range(1.491,3.48),rng.randf_range(1.4,3.39),i%4==2)
	# Tiny flower groves at the front of the houses and across the way.
	for i in 9:
		var base:=at(-50.+i*4.02,17.59+rng.randf_range(-.23,.33))
		for j in 6:
			_flowers(base+Vector3(j*.416,.0,sin(j*1.81)*.19),i%5,rng.randf_range(.52,1.12))
		_shrub(base,1.01,.76,true,true)

func _moving_day() -> void:
	# A hedge is set well back from the car doors.
	_hedge(at(-12.345,-4.),at(-12.43,6.4),1.31,1.25,true,true)
	_hedge(at(-12.56,-4.),at(-5.96,-5.65),2.23,1.56,false,true)
	for i in 11:
		var where:=at(-11.68+rng.randf_range(-.44,.38),6.-i*.74)
		_flowers(where,i%4,rng.randf_range(.83,1.336))
	for i in 7:
		_shrub(at(-10.5+i*.7,-3.22),2.86,3.44,i%3==0)
	for i in 3:
		_copse(at(-14.285-i*.68,-5.9-4.82*i),6.91+1.571*i,i==1)
	# Companion planting outside the front windows. Leave the real family
	# marks and the gangway used by the crew clear all the way to the door.
	_hedge(at(-2.914,2.627),at(1.263,2.625),.686,.546,true,true)
	_hedge(at(4.33,2.672),at(5.265,2.65),.675,.576,true,true)
	_hedge(at(5.54,.65),at(5.54,-5.1),1.344,.736,false,true)
	for i in 19:
		var where:=at(rng.randf_range(-2.531,1.15),rng.randf_range(1.89,2.25))
		_flowers(where+UP*.24,0 if i%4<2 else (2 if i%4==2 else 1),rng.randf_range(.728,1.222))
	for i in 18:
		var where:=at(rng.randf_range(4.35,5.18),rng.randf_range(2.25,3.05))
		_flowers(where+UP*.219,i%5,rng.randf_range(.566,.869))
	for i in 100:
		var q:=Vector2(rng.randf_range(2.95,8.57),rng.randf_range(6.55,12.78))
		if lane.road_dist(q)<.405:
			continue
		var p:=at(q.x,q.y)
		_turf(p,rng.randf_range(.69,1.69),1 if i%3==1 else 0)
		if i%7==0:
			_flowers(p,i%5,rng.randf_range(.627,1.14))
	# Set the far garden wall below the sill of the bedroom.
	for i in 16:
		var p:=at(-5.74+i*.796,-10.94)
		var s:=rng.randf_range(1.19,2.14)
		_shrub(p,1.752,s,i%3==1)
		if i%2==0:
			_flowers(p+UP*s*.71,i%5,1.131)
	# Arrival 017B. Keep the leading curve of the kerb visible between
	# separate little colonies. The last row lies right under the street
	# lens, so vary the height as well as the depth of the planting.
	var palette: Array[int] = [0,4,1,-1,0,-1,-1,1,-1,0,-1,-1,4,0,-1,1,-1,3,0,1,4]
	var sizes: Array[float] = [.76,.69,.45,.0,.56,.0,.0,.42,.0,.48,.0,.0,.67,.84,.0,.51,.0,.47,.83,.58,.75]
	for i in palette.size():
		var a:=1.4+.061*i+rng.randf_range(-.012,.012)
		var away:=Vector2(cos(a),sin(a))
		var centre:=Vector2(-1.,10.)
		var here:=centre+away*rng.randf_range(3.99,4.28)
		if lane.road_dist(here)<.345:continue
		var plant:=at(here.x,here.y)
		if palette[i]>=0:
			_flowers(plant,palette[i],sizes[i])
		for j in 3:
			var r:=a+rng.randf_range(-.039,.039)
			var edge:=centre+Vector2(cos(r),sin(r))*rng.randf_range(3.78,4.23)
			if lane.road_dist(edge)<.212:continue
			var tuft:=at(edge.x,edge.y)
			_turf(tuft,rng.randf_range(.36,.82),1 if (i*3+j)%7==0 else 0)
