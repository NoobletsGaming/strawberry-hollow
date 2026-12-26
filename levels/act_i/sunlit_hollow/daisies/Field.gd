extends Node3D
# Each recipe contains a local cluster of stems. Identical field clusters share
# meshes and are batched by current level. Local flower coordinates stay fixed.
var recipes=[]
var batches=[]
var selected=[0,0,0]
var triangles=0
var changes=0
var backend
var mat
func add_patch(records,placements,kind):
	recipes.append([records,placements,kind])
func choose(px,previous):
	if previous<0:return 0 if px>=74. else (1 if px>=23. else 2)
	if px>81. or (previous==0 and px>67.):return 0
	if px<20. or (previous==2 and px<26.):return 2
	return 1
func build(library,material):
	backend=library
	mat=material
	var counts={}
	for recipe in recipes:
		var flowers=recipe[0]
		var places=recipe[1]
		var kind=recipe[2]
		counts[kind]=counts.get(kind,0)+places.size()*flowers.size()
		var levels=[]
		var costs=[]
		var centre=Vector3.ZERO
		var diameter=0.
		for entry in flowers:
			centre+=entry[1]
			diameter=maxf(diameter,.108*entry[5])
		centre/=flowers.size()
		for tier in 3:
			var builder=backend.new()
			for f in flowers:
				build_flower(builder,f,tier)
			var mesh=builder.finish()
			costs.append(mesh.surface_get_array_index_len(0)/3)
			var group=MultiMeshInstance3D.new()
			group.name=kind+str(batches.size())+"_"+str(tier)
			var mm=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=mesh
			mm.instance_count=places.size()
			mm.visible_instance_count=0
			group.multimesh=mm
			group.material_override=mat
			group.extra_cull_margin=.46
			add_child(group)
			levels.append(mm)
		assert(costs[0]>costs[1] and costs[1]>costs[2])
		var which=[]
		which.resize(places.size())
		which.fill(-1)
		var eyes=[]
		for pose in places:
			eyes.append([pose*centre,diameter*pose.basis.x.length()])
		batches.append([levels,places,which,eyes,flowers.size(),costs])
func update_lod(camera):
	var focal=.5*camera.get_viewport().get_visible_rect().size.y/tan(deg_to_rad(camera.fov)*.5)
	var eye=to_local(camera.global_position)
	selected.fill(0)
	triangles=0
	for batch in batches:
		var dirty=false
		var levels=batch[0]
		var places=batch[1]
		var which=batch[2]
		for i in places.size():
			var item=batch[3][i]
			var px=focal*item[1]/maxf(.01,eye.distance_to(item[0]))
			var tier=choose(px,which[i])
			if tier!=which[i]:
				if which[i]>=0:changes+=1
				which[i]=tier
				dirty=true
			selected[tier]+=batch[4]
			triangles+=batch[5][tier]
		if dirty:
			var used=[0,0,0]
			for i in places.size():
				var tier=which[i]
				levels[tier].set_instance_transform(used[tier],places[i])
				used[tier]+=1
			for tier in 3:levels[tier].visible_instance_count=used[tier]
func _process(_dt):
	var camera=get_viewport().get_camera_3d()
	if camera:update_lod(camera)
func build_flower(b,f,tier):
	var base=f[0]
	var head=f[1]
	var tilt=f[2]
	var angle=f[3]
	var idx=f[4]
	var scale_=f[5]
	var colour=f[6]
	b.st.set_uv2(Vector2(base.y,0.))
	var d=(head-base).normalized()
	var side=d.cross(Vector3.FORWARD).normalized()
	var stalk=Color("#83ab37")
	if tier==0:b.tube(base,head,.0036,stalk)
	else:
		var start=b.count
		var sides=5 if tier==1 else 3
		for h in 2:
			for j in sides:
				b.vertex(base.lerp(head,h)+side.rotated(d,TAU*j/sides)*.0036,stalk,2.,.5)
		b.stitch(start,sides)
	if f[7] and tier<2:
		for sign_ in [-1.,1.]:
			var v=Vector3(cos(angle),0,sin(angle))*sign_
			var p=base.lerp(head,.39)
			var w=v.cross(Vector3.UP)*.029
			var stem=v*.077+Vector3.UP*.04
			var first=b.count
			for i in 5:
				var t=i*.25
				for x in [-1.,1.]:
					b.vertex(p+stem*t+w*x*sqrt(maxf(0.,sin(PI*t)))+Vector3.UP*.016*sin(PI*t),Color("#88b53e"),x,t)
				if i:
					var k=first+2*i
					for a in [k-2,k-1,k,k,k-1,k+1]:b.st.add_index(a)
	b.st.set_uv2(Vector2(base.y,colour))
	b.daisy(head,tilt.scaled(Vector3.ONE*scale_),angle,idx,tier)
