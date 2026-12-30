extends RefCounted
## The very first slope is also seen from Chibi's much smaller landing.
## Keep the actor, grip, ring and geometry of the survey under BankRecovery.
## Place the woodland meshes in its local metre frame, before the scale change.
var rng:=RandomNumberGenerator.new()
var bank
var slope
var wood
var complete := false
var _garden: Node3D
var _part := 0

func local_foot(x:float,z:float) -> Vector3:
	return Vector3(x,bank._ground_height(x,z)-.032,z)

func build(host):
	# Direct entry or a very short route can interrupt the gradual build.
	# Finish from the same random stream without duplicating earlier rows.
	while not complete:
		prepare_next(host)

func prepare_next(host) -> void:
	if complete:return
	match _part:
		0: _begin(host)
		1: slope_grass(_garden)
		2: _trees(_garden)
		3,4,5,6,7,8: _foliage(_garden,(_part-3)>>1,_part%2==1)
		9: _canopy(_garden)
		10:
			_lights(_garden)
			complete=true
	_part+=1

func _begin(host):
	wood=host
	bank=wood.opening.bank
	slope=bank._bank_ground
	if slope.has_node("SlipGarden"):
		complete=true
		return
	_garden=Node3D.new()
	_garden.name="SlipGarden"
	slope.add_child(_garden)
	rng.seed=781
	for n in slope.get_children():
		if n.name == &"HighBranches":
			n.hide()
			continue
		if not n is MeshInstance3D:continue
		if n.mesh is CylinderMesh or n.mesh is SphereMesh:
			n.hide()
		elif n.material_override is ShaderMaterial:
			earth(n)
		elif n.material_override is StandardMaterial3D and n.material_override.vertex_color_use_as_albedo:
			n.hide()

func _trees(garden):
	# Low, mossy forks against the north side of the fall, clear of the lens.
	var anchors:=[]
	for child in wood.get_children():
		if child is MeshInstance3D and child.material_override==wood.back_bark and child.position.x>122.:
			var bounds: AABB=child.mesh.get_aabb()
			if bounds.position.y<0. and bounds.size.y>3.1:
				anchors.append(child.mesh)
	if anchors.is_empty():
		complete=true
		return
	for k in 48:
		var row:=k/16
		var x:float=-24.+2.34*(k%16)+rng.randf_range(-.83,.83)
		var z:float=-3.6-4.4*row+rng.randf_range(-1.4,1.)
		var tree:=MeshInstance3D.new()
		tree.mesh=anchors[rng.randi_range(0,anchors.size()-1)]
		tree.material_override=wood.back_bark
		tree.position=local_foot(x,z)
		tree.rotation.y=rng.randf()*TAU
		tree.scale=Vector3.ONE*rng.randf_range(.93,1.74)
		garden.add_child(tree)

func _foliage(garden,k:int,bush:bool):
	if wood.has_method("_tufts"):
		var source: Array=wood._tufts(bush,k)
		scatter(garden,source[2],wood.shrub_shader_lod if bush else wood.fern_shader_lod,94 if bush else 65,bush)
		return
	if bush:
		var b=wood.shrub_source.new()
		b.tier=2
		scatter(garden,b.grow(k),wood.shrub_shader_lod,94,true)
	else:
		var f=wood.fern_source.new()
		f.tier=2
		scatter(garden,f.fern(k),wood.fern_shader_lod,65,false)

func _canopy(garden):
	for node in wood.get_children():
		if not node is MultiMeshInstance3D:continue
		var label:=str(node.name)
		if label.begins_with("WoodlandBlooms"):
			scatter(garden,node.multimesh.mesh,node.material_override,12,false)
		elif label.begins_with("LowerCanopy"):
			var poses:=[]
			for j in 108:
				var base:=local_foot(rng.randf_range(-17.,6.),rng.randf_range(-11.,-3.4))
				base.y+=rng.randf_range(1.7,4.9)
				var span:=rng.randf_range(.77,2.1) if label!="LowerCanopy2" else .68
				poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*span),base))
			batch(garden,node.multimesh.mesh,node.material_override,poses)

func _lights(garden):
	for spec in [[-5.4,-.32,1.74],[-1.6,-.39,1.37]]:
		var glow:=OmniLight3D.new()
		garden.add_child(glow)
		glow.position=local_foot(spec[0],spec[1])+Vector3.UP*spec[2]
		glow.light_color=Color("#ffdfad")
		glow.light_energy=.89
		glow.omni_range=3.25*20.
		glow.omni_attenuation=.64

func scatter(garden,mesh,mat,count,bush):
	var poses:=[]
	for j in count:
		var x:=rng.randf_range(-12.,2.7)
		var z:=rng.randf_range(-7.6,-1.13) if bush else rng.randf_range(-3.7,-.59)
		# The sequence camera tracks the south side of the slope.
		# Keep tall leaves behind Chibi throughout the tumble.
		if j%5==0 and x< -2.4:
			z=rng.randf_range(.89,1.9) if not bush else rng.randf_range(-3.5,-1.65)
		var size:=rng.randf_range(.66,1.46)
		if absf(z)<1.55:size*=.63
		if z>0.:size*=.51
		poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),local_foot(x,z)))
	batch(garden,mesh,mat,poses)

func batch(garden,mesh,mat,poses):
	var mm:=MultiMesh.new()
	mm.mesh=mesh
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.instance_count=poses.size()
	for i in poses.size():mm.set_instance_transform(i,poses[i])
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.material_override=mat
	garden.add_child(node)
	# Following the fall the whole bank is enlarged together. Group the
	# bushes before that change so the narrow clearing view can cull beds.
	if poses.size() > 40:
		preload("res://features/hollow/art/planting_distance.gd").beds(node,3.0,700.0,false)

func earth(node):
	var mat=wood.soil.duplicate()
	mat.shader=wood.soil.shader.duplicate()
	mat.shader.code=wood.soil.shader.code.replace("void vertex(){p=VERTEX.xz;}","""void vertex(){
		p=VERTEX.xz+vec2(102.,-77.);
		UV2=vec2(max(.84*abs(VERTEX.z),.24+1.16*smoothstep(-1.87,-.05,VERTEX.x)),.043);
		TANGENT=normalize(vec3(1.,-.33,0.));
		BINORMAL=vec3(0.,0.,1.);
	}""").replace("shader_type spatial;","shader_type spatial;\nrender_mode cull_disabled;")
	# The flat woodland skin intersects this mesh at local x=-.039. Sample
	# exactly the same pigment and normal there, then ease back into the bank.
	# This is appended after the inherited soil treatment so the two surfaces
	# agree at the visible join. The meshes and their collisions are unchanged.
	var code: String = mat.shader.code.strip_edges()
	# The woodland shader has a local named bank_soil. The shared include
	# defines a function with that name, so keep the two identifiers distinct.
	code = code.replace("bank_soil", "bank_loam")
	code = code.replace("void fragment(){", "#include \"res://features/hollow/bank/soil.gdshaderinc\"\nvoid fragment(){")
	code = code.trim_suffix("}") + """
		vec2 join_pos = p - vec2(102., -77.);
		float join = bank_join_weight(join_pos);
		if (join > .0001) {
			ALBEDO = mix(ALBEDO, bank_join_turf(join_pos), join);
			NORMAL = normalize(mix(NORMAL, VIEW_MATRIX[1].xyz, join));
			NORMAL_MAP_DEPTH *= 1. - join;
			ROUGHNESS = mix(ROUGHNESS, .98, join);
			AO = mix(AO, 1., join);
			SPECULAR = mix(SPECULAR, .08, join);
		}
	}"""
	mat.shader.code=code
	node.material_override=mat

func slope_grass(garden):
	preload("res://features/hollow/bank/leaf_mould.gd").dress(garden, bank._ground_height)
	var grass=load(wood.dir+"understory/two_tuft6.gd").new().tuft(false)
	var pigment:=ShaderMaterial.new()
	pigment.shader=Shader.new()
	pigment.shader.code="""shader_type spatial;
render_mode cull_disabled;
varying float h;
void vertex(){ h=smoothstep(.0,.14,VERTEX.y); }
void fragment(){
	if(!FRONT_FACING) NORMAL=-NORMAL;
	ALBEDO=mix(vec3(.028,.078,.013),vec3(.32,.47,.057),h)*COLOR.rgb;
	BACKLIGHT=ALBEDO*.69;
	ROUGHNESS=.84;
}"""
	var poses:=[]
	var g:=RandomNumberGenerator.new()
	g.seed=422
	for i in 192:
		var x:=g.randf_range(-9.,-.15)
		var z:=g.randf_range(.62,2.57)*(-1. if i%3==0 else 1.)
		for j in 7:
			var pos:=local_foot(x+g.randfn(0.,.13),z+g.randfn(0.,.088))
			var size:=g.randf_range(.48,1.25)
			poses.append(Transform3D(Basis(Vector3.UP,2.4*j+x).scaled(Vector3.ONE*size),pos+Vector3.UP*.031))
	batch(garden,grass,pigment,poses)
