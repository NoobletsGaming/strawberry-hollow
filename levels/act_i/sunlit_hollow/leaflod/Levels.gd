extends Node3D
# Screen-space selection per plant or small flowerbed. Group identical meshes by
# tier for rendering. Repack transforms only on a tier change.
var families=["Clover","Fern","Shrub","BerryBush","Berries"]
var totals=[0,0,0,0,0]
var metrics=[]
var batches=[]
var changes=0
var all_near=0
var selected=0
var override_level=-1
var probes=[]
func choose(px,old):
	if old<0:return 0 if px>=100. else (1 if px>=34. else 2)
	if px>111. or (old==0 and px>89.):return 0
	if px<29. or (old==2 and px<39.):return 2
	return 1
func add_set(family,meshes,material,transforms,feature,weight=1,addresses:=[]):
	assert(meshes.size()==3 and transforms.size()>0)
	# Split distant trail families spatially while keeping exactly the
	# same per-plant selection thresholds, material and world transforms.
	if transforms.size()>400 and addresses.is_empty():
		var patches:={}
		for pose in transforms:
			var cell:=Vector2i(floori(pose.origin.x/14.),floori(pose.origin.z/14.))
			if not patches.has(cell):patches[cell]=[]
			patches[cell].append(pose)
		if patches.size()>1:
			for patch in patches.values():add_set(family,meshes,material,patch,feature,weight)
			return
	var levels=[]
	var costs=[]
	for tier in 3:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=meshes[tier]
		mm.use_custom_data=not addresses.is_empty()
		mm.instance_count=transforms.size()
		mm.visible_instance_count=0
		var group=MultiMeshInstance3D.new()
		group.name=families[family]+str(batches.size())+"_"+str(tier)
		group.multimesh=mm
		group.material_override=material
		group.extra_cull_margin=.48
		add_child(group)
		levels.append(mm)
		var mesh=mm.mesh
		costs.append(mesh.surface_get_array_index_len(0)/3 if mesh is ArrayMesh else mesh.get_faces().size()/3)
	assert(costs[0]>costs[1] and costs[1]>costs[2] and costs[2]>0)
	var last=[]
	var targets=[]
	var box=meshes[0].get_aabb()
	for pose in transforms:
		var point=pose*box.get_center()
		var size=pose.basis.get_scale().abs().max_axis_index()
		targets.append([point,feature*absf(pose.basis.get_scale()[size])])
		last.append(-1)
		if addresses.is_empty() and family!=4 and point.distance_to(Vector3(115.,0.,-2.))<6.:
			probes.append([meshes[2],pose])
	batches.append([levels,costs,transforms,targets,last,family,weight,addresses])
	all_near+=costs[0]*transforms.size()
	totals[family]+=transforms.size()*weight
func register_probes(arms):
	# Use a stable simplified envelope even if the render LOD changes.
	for proxy in probes:
		arms.register_foliage_mesh(proxy[0],proxy[1])
func select(camera):
	var focal=.5*camera.get_viewport().get_visible_rect().size.y/tan(deg_to_rad(camera.fov)*.5)
	var eye=to_local(camera.global_position)
	metrics=[[0,0,0],[0,0,0],[0,0,0],[0,0,0],[0,0,0]]
	selected=0
	for batch in batches:
		var dirty=false
		var levels=batch[0]
		var transforms=batch[2]
		var last=batch[4]
		for i in transforms.size():
			var target=batch[3][i]
			var px=focal*target[1]/maxf(.01,eye.distance_to(target[0]))
			var level=choose(px,last[i]) if override_level<0 else override_level
			if last[i]!=level:
				if last[i]!=-1:changes+=1
				last[i]=level
				dirty=true
			metrics[batch[5]][level]+=batch[6]
			selected+=batch[1][level]
		if dirty:
			var used=[0,0,0]
			for i in transforms.size():
				var tier=last[i]
				levels[tier].set_instance_transform(used[tier],transforms[i])
				if not batch[7].is_empty():
					levels[tier].set_instance_custom_data(used[tier],batch[7][i])
				used[tier]+=1
			for tier in 3:
				levels[tier].visible_instance_count=used[tier]
func _process(_dt):
	var camera=get_viewport().get_camera_3d()
	if camera:select(camera)
