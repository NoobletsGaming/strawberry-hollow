extends RefCounted
## The dew walk, in the survey's metre frame. Station follows a diagonal
## through all five turns. A continuous cross section cannot fold back on
## itself on the inside of a corner as an offset polyline would.
const START := Vector3(122,0,-15)
const ALONG := Vector3(.70710678,0,-.70710678)
const SIDE := Vector3(.70710678,0,.70710678)
const STEP := .14
const HALF := 46
var wood
var terrain
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var knots := PackedVector2Array()
var ground_shape: CollisionShape3D
var trunks: Array[CollisionShape3D]=[]
var dew
var beds := []

func setup(host):
	wood=host
	terrain=host.opening.get_node("Terrain").data
	rng.seed=68314
	noise.seed=601
	noise.frequency=1.
	noise.fractal_octaves=3
	for p in host.opening.trail.TRAIL.slice(6):
		knots.append(Vector2((p-START).dot(ALONG),(p-START).dot(SIDE)))
	knots.append(knots[-1]+Vector2(8,8))

func lane(s:float) -> float:
	var y:=0.
	var slope:=0.
	for i in knots.size()-1:
		var v:=knots[i+1]-knots[i]
		var delta:=s-knots[i].x
		if delta< -1.6:break
		var ramp:=delta if delta>1.6 else pow(delta+1.6,2.)/6.4
		y+=ramp*(v.y/v.x-slope)
		slope=v.y/v.x
	return y+.19*sin(s*.51)+.09*sin(s*1.14)

func offset(p:Vector3) -> float:
	var q:=p-START
	var s:=q.dot(ALONG)
	var slope:=(lane(s+.28)-lane(s-.28))/.56
	return (q.dot(SIDE)-lane(s))/sqrt(1.+slope*slope)

func station(s:float, side:float) -> Vector3:
	var v:=(lane(s+.28)-lane(s-.28))/.56
	return START+ALONG*s+SIDE*(lane(s)+side*sqrt(1.+v*v))

func profile(p:Vector3,s:float,r:float) -> Vector2:
	var a:=noise.get_noise_2d(p.x*.71,p.z*.71)
	var b:=noise.get_noise_2d(p.x*3.3,p.z*3.3)
	var width:=.95+.115*sin(.83*s)+.12*cos(.37*s)+.18*a
	# Make a little fan of trampled earth at the inspection point.
	width+=.25*exp(-.55*pow(s-51.6,2.))
	var d:=absf(r)
	var lip:=smoothstep(width-.23,width+.85,d+.14*b)
	var hill:=.5+.5*sin(.45*s+signf(r)*1.8+.77*a)
	var rise:=.017+.006*a+.004*b+lip*(.085+.235*hill+.115*a+.047*b)
	rise+=lip*.17*exp(-pow((d-2.6-.47*a)/.64,2.))*hill
	rise+=.046*exp(-pow((d-width-.1)/.27,2.))*(.71+a)
	rise=lerpf(rise,-.16,smoothstep(3.25,4.36,d+.33*a))
	rise=lerpf(-.15,rise,smoothstep(.2,4.6,s))
	# The playable lane ends before this grade. Continue its worn crown
	# over the lip, then lose it in the moss at the foot of the bank.
	rise+=.064*smoothstep(210.7,211.65,p.x)
	rise=lerpf(rise,-.16,smoothstep(217.25,219.3,p.x))
	d+=2.85*smoothstep(213.,217.4,p.x+.36*a+.21*b)
	return Vector2(rise,maxf(0.,.60*d/width+.13*a+.085*b))

func surveyed_height(p:Vector3) -> float:
	var h:float=terrain.get_height(p)
	if not is_finite(h):h=0.
	if p.x<=210.65:return h
	# The terrain sampler returns stepped heights on this steep grade.
	# Evaluate the actual bank equation from terrain/generate.gd in its
	# measured central strip for both the walking mesh and its plants.
	var centre:=1.-smoothstep(2.6,3.45,absf(p.z+79.))
	var grade:=-clampf(p.x-211.,0.,6.)/3.
	return lerpf(h,grade,centre*smoothstep(210.65,210.91,p.x))

func plant_at(p:Vector3) -> Vector3:
	var s:float=(p-START).dot(ALONG)
	p.y=surveyed_height(p)+maxf(0.,profile(p,s,offset(p)).x)
	return p

func floor_mesh():
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces:=PackedVector3Array()
	var vertices:=PackedVector3Array()
	var stride:=2*HALF+1
	for i in 872:
		if i % 2 == 0 and wood.batch_due():await wood.next_batch
		var s:=i*STEP
		var centre:=station(s,0.)
		var slope:=(lane(s+.28)-lane(s-.28))/.56
		for k in stride:
			var across:float=(k-HALF)*STEP
			var pt:=centre+SIDE*across
			var cross_distance:=across/sqrt(1.+slope*slope)
			var shape:=profile(pt,s,cross_distance)
			pt.y=surveyed_height(pt)+shape.x
			vertices.append(pt)
			st.set_uv(Vector2(pt.x,pt.z))
			st.set_uv2(Vector2(shape.y,shape.x))
			st.add_vertex(pt-wood.BASE_PT)
			if i==0 or k==0:continue
			var last:=vertices.size()-1
			for j in [last-stride-1,last-1,last-stride,last-stride,last-1,last]:
				st.add_index(j)
				if absf(cross_distance)<4.5 and s>1. and s<111.:
					faces.append(vertices[j])
	if wood.batch_due():await wood.next_batch
	st.generate_normals()
	if wood.batch_due():await wood.next_batch
	st.generate_tangents()
	if wood.batch_due():await wood.next_batch
	var path=wood.install(st.commit(),wood.soil)
	path.name="DewWalk"
	path.position=wood.BASE_PT
	var body:=StaticBody3D.new()
	body.name="DewTerraces"
	wood.add_child(body)
	var shape:=ConcavePolygonShape3D.new()
	shape.backface_collision=true
	if wood.batch_due():await wood.next_batch
	shape.set_faces(faces)
	ground_shape=CollisionShape3D.new()
	ground_shape.disabled=true
	ground_shape.shape=shape
	body.add_child(ground_shape)

func sheltered(p:Vector3) -> bool:
	var s:float=(p-START).dot(ALONG)
	return s>1. and s<133. and absf(offset(p))<23.+2.2*sin(.4*s)

func add_trees(stems:MultiMesh):
	var state=wood.rng.state
	wood.rng.seed=5312
	for i in stems.instance_count:
		var t:=stems.get_instance_transform(i)
		var foot:=t.origin-Vector3.UP*t.basis.y.length()*.5
		if not sheltered(foot) or wood.margins.contains_tree(foot-wood.BASE_PT):continue
		var w:=rng.randf_range(.73,1.39)
		var h:=rng.randf_range(4.5,9.8)
		var close:=absf(offset(foot))<7.2
		wood.woodland_tree(foot,h,w,12. if close else 26.,i,rng.randf()*TAU)
		wood.crown(foot,h,w,18. if close else 28.,i)
	wood.rng.state=state

func banks(plan):
	# Group the low branches into rooms, leaving breaks across the sunlight.
	for spec in [[7.,-3.4,1.17],[11.,2.97,1.07],[18.,-2.92,.94],[26.,3.5,1.27],
			[31.,-3.23,1.19],[38.,2.97,.98],[43.,-3.6,1.17],[48.,2.99,1.14],
			[53.5,-3.41,1.16],[59.,3.22,1.28],[66.,-3.1,1.05],[72.,2.9,1.34],
			[76.,-3.56,.91],[84.,-3.28,1.26],[86.,3.52,1.02],[93.,2.94,1.17],
			[99.,-2.87,1.32],[105.,3.1,1.08]]:
		var p:=plant_at(station(spec[0],spec[1]))
		var forward:Vector3=(station(spec[0]+.3,0.)-station(spec[0]-.3,0.)).normalized()
		var branch:=forward.cross(Vector3.UP)*-signf(spec[1])
		plan._arch(wood,p-Vector3.UP*.13,branch.rotated(Vector3.UP,rng.randf_range(-.73,.73)),spec[2])
		var body:=StaticBody3D.new()
		wood.add_child(body)
		var hit:=CollisionShape3D.new()
		var shape:=CylinderShape3D.new()
		shape.radius=.34
		shape.height=2.38
		hit.disabled=true
		hit.shape=shape
		hit.position=p+Vector3.UP*1.05
		body.add_child(hit)
		trunks.append(hit)
	for i in 134:
		var s:=rng.randf_range(6.,121.)
		var p:=plant_at(station(s,rng.randf_range(3.7,12.)*(-1. if i%2 else 1.)))
		plan._sapling(wood,p-Vector3.UP*.13,rng.randf_range(.81,1.65),i%9==0)
	for pt in [Vector3(212,0,-82.4),Vector3(216,0,-75.3),Vector3(220,0,-80.8),Vector3(213,0,-74.6)]:
		plan._arch(wood,plant_at(pt)-Vector3.UP*.15,Vector3.FORWARD*signf(pt.z+79.),rng.randf_range(1.06,1.4))
	for i in 43:
		var p:=plant_at(station(rng.randf_range(6.,107.),rng.randf_range(2.05,3.63)*(-1. if i%2 else 1.)))
		var scale_:=rng.randf_range(.49,.99)
		if p.distance_to(Vector3(192,0,-73.5))<3.2 or p.distance_to(Vector3(155,0,-42))<2.8:
			scale_*=.53
		plan._thicket(wood,p-Vector3.UP*.11,scale_)

func bank_view():
	# Keep the centre of the slope open until it reaches the landing.
	# A separate stream keeps all existing trail placements unchanged.
	var g:=RandomNumberGenerator.new()
	g.seed=2231
	for i in 86:
		var x:=g.randf_range(212.3,219.4)
		var spread:=1.-smoothstep(215.8,218.,x)
		var z:=-79.+(-1. if i%2 else 1.)*g.randf_range(1.14*spread,2.67)
		var pt:=plant_at(Vector3(x,0.,z))
		var size:=g.randf_range(.44,1.07)
		var transform:=Transform3D(Basis(Vector3.UP,g.randf()*TAU).scaled(Vector3.ONE*size),pt-Vector3.UP*.061)
		if i%3==0 or x<214.5:wood.fern_sets[i%3].append(transform)
		else:wood.shrub_sets[i%3].append(transform)

func undergrowth():
	bank_view()
	for i in 400:
		if i % 16 == 0 and wood.batch_due():await wood.next_batch
		var s:=rng.randf_range(4.,114.)
		var side:=1. if i%2 else -1.
		var edge:=rng.randf_range(1.12,2.54) if i%3 else rng.randf_range(2.68,5.9)
		var kind:=rng.randi_range(0,2)
		for j in rng.randi_range(3,7):
			var v:=s+rng.randfn(0.,.48)
			var r:=maxf(.82,edge+rng.randfn(0.,.39))
			var pt:=plant_at(station(v,r*side))
			if pt.distance_to(Vector3(162.38,.1,-48.38))<.88:continue
			var radius:=rng.randf_range(.53,1.11)*smoothstep(.53,1.57,r)
			var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU),pt-Vector3.UP*.042)
			if j==0 or (r<1.65 and j<4) or i%7==0:
				pose.basis=pose.basis.scaled(Vector3(1.14,.97,1.21)*maxf(.32,radius*1.21))
				wood.fern_sets[(kind+j)%3].append(pose)
			else:
				pose.basis=pose.basis.scaled(Vector3(1.14,.84,1.06)*maxf(.26,radius))
				wood.shrub_sets[kind].append(pose)
	for i in 62:
		var s:=rng.randf_range(6.,108.)
		var r:=rng.randf_range(.83,1.58)*(1. if i%2 else -1.)
		var clover:=[]
		for j in 6:
			var p:=plant_at(station(s+rng.randfn(0.,.19),r+rng.randfn(0.,.11)))
			wood.add_trail_clover(clover,p,rng.randf_range(.09,.23),j*2.4+s,rng)
		await wood.clover_bed(clover)
		for j in rng.randi_range(1,3):
			var p:=plant_at(station(s+.24*j,r+rng.randf_range(-.14,.31)))
			beds.append([p-Vector3.UP*.01,rng.randf_range(.73,1.27),i%3 if i%4==0 else 0,rng.randf()*TAU])

func stones(rock):
	for i in 82:
		var s:=rng.randf_range(6.,108.)
		var side:=1. if i%2 else -1.
		var r:=rng.randf_range(1.28,2.7)
		var radius:=rng.randf_range(.24,.62)
		for j in 4:
			var p:=plant_at(station(s+j*.25,side*(r+rng.randfn(0.,.19))))
			var w:=radius*(1. if j==0 else rng.randf_range(.14,.72))
			var a:=rng.randf_range(-.71,.71)
			rock._layer(p-Vector3.UP*.045,Vector3(w,.71*w,.81*w),a,.36,false,10)
			rock._layer(p+Vector3.UP*w*.38,Vector3(.82*w,.24*w,.68*w),a,.56,true,10)
			for n in 5:
				var l:=a+2.4*n
				var c:=p+Vector3(cos(l)*.54,.39,sin(l)*.51)*w
				var tuft:=rng.randf_range(.12,.36)*w
				rock._layer(c,Vector3(tuft,tuft*.69,tuft*.84),l,.43,true,8)
	for i in 390:
		var s:=rng.randf_range(4.,108.)
		var r:=rng.randf_range(.23,.94)*(1. if i%2 else -1.)
		for j in 5:
			var p:=plant_at(station(s+rng.randfn(0.,.12),r+rng.randfn(0.,.054)))
			var w:=rng.randf_range(.009,.038)
			rock._layer(p,Vector3(w,w*.53,w*.74),i*.77,rng.randf(),false,6)


func organise_plants():
	for plant in wood.get_children():
		if not plant is MultiMeshInstance3D:continue
		var mesh:MultiMesh=plant.multimesh
		if not mesh or mesh.instance_count<50 or mesh.use_colors or mesh.use_custom_data:continue
		if not (str(plant.name).begins_with("OuterGlade") or str(plant.name).begins_with("LowerCanopy") or mesh.mesh in wood.sprays):
			continue
		var cells:={}
		for i in mesh.instance_count:
			var pose:=mesh.get_instance_transform(i)
			var key:=Vector2i(floori(pose.origin.x/15.),floori(pose.origin.z/15.))
			if not cells.has(key):cells[key]=[]
			cells[key].append(pose)
		var first:=true
		for poses in cells.values():
			var part:=MultiMesh.new()
			part.transform_format=MultiMesh.TRANSFORM_3D
			part.mesh=mesh.mesh
			part.instance_count=poses.size()
			for j in poses.size():part.set_instance_transform(j,poses[j])
			var node:MultiMeshInstance3D=plant if first else MultiMeshInstance3D.new()
			if not first:
				node.material_override=plant.material_override
				node.extra_cull_margin=plant.extra_cull_margin+.2
				wood.add_child(node)
			node.multimesh=part
			first=false

func details():
	dew=load(wood.dir+"dew.gd").new()
	dew.build(wood)
	organise_plants()
	wood.margins.parts[wood.opening.trail._dew]=wood.opening.trail._dew.visible
	leaf_fall()
	for cue in [[Vector3(162.2,1.72,-48.6),2.8,.79],[Vector3(209.5,2.1,-79.45),4.3,.96],[Vector3(183.6,2.35,-65.5),3.15,.73]]:
		var lamp:=OmniLight3D.new()
		lamp.position=cue[0]
		lamp.light_color=Color("#ffd486")
		lamp.light_energy=cue[2]
		lamp.omni_range=cue[1]
		lamp.omni_attenuation=.69
		lamp.light_specular=.36
		wood.add_child(lamp)
	load(wood.dir+"blooms.gd").new().build(wood,beds)

func skirts(groups):
	var g:=RandomNumberGenerator.new()
	g.seed=77189
	for i in 470:
		var s:=g.randf_range(2.5,121.)
		var side:=1. if i%2 else -1.
		var r:=g.randf_range(3.1,13.4)
		if s>106. and i%4==0:r=g.randf_range(1.06,2.54)
		for k in 10:
			var p:=plant_at(station(s+g.randfn(0.,1.25),side*(r+g.randfn(0.,.7))))
			if absf(offset(p))<1.12:continue
			var size:=g.randf_range(.66,1.58)
			var group:=i%3 if k<4 else (3+k%3 if k<7 else 6)
			groups[group].append(Transform3D(Basis(Vector3.UP,g.randf()*TAU).scaled(Vector3(1.28,.98,1.12)*size),p-Vector3.UP*.055))

func tufts(poses,broad):
	var g:=RandomNumberGenerator.new()
	g.seed=9118 if broad else 2905
	for i in 276:
		var s:=g.randf_range(5.,109.)
		var edge:=g.randf_range(.62,1.71)*(-1. if i%2 else 1.)
		for j in (4 if broad else 12):
			var p:=plant_at(station(s+g.randfn(0.,.26),edge+g.randfn(0.,.11)))
			var size:=g.randf_range(.55,1.57)*smoothstep(.34,1.07,absf(edge))
			poses.append(Transform3D(Basis(Vector3.UP,j*2.4+s).scaled(Vector3.ONE*size),p-Vector3.UP*.009))

func leaf_fall():
	var mat=wood.leaf_material()
	mat.shader.code=mat.shader.code.replace("VERTEX.y+=max(0.,level-p.y)*.99;","")
	for k in 4:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dye:Color=[Color("#bd863b"),Color("#c27743"),Color("#9f8241"),Color("#cd5835")][k]
		wood.autumn(st,Vector3.ZERO,Vector3(0,0,.076),Vector3(.036,0,0),dye)
		var poses:=[]
		for i in 61:
			var s:=rng.randf_range(5.,107.)
			var edge:=rng.randf_range(.27,1.24)*(-1. if i%2 else 1.)
			for j in rng.randi_range(2,6):
				var p:=plant_at(station(s+rng.randfn(0.,.22),edge+rng.randfn(0.,.17)))
				var size:=rng.randf_range(.48,1.04)
				poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),p+Vector3.UP*.002))
		wood.foliage_batch(st.commit(),poses,mat)
