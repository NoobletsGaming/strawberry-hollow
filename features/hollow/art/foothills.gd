extends RefCounted
## A real line of trees beyond the field. The first row closes gaps under
## the crowns. Behind it the treetops follow a pair of gently rolling hills.
## Each compass sector has a separate bounding box for frustum culling.
const FORM := preload("res://features/hollow/art/forms.gd")
const TONE := preload("res://features/hollow/art/foothills.gdshader")
const UP := Vector3.UP
const CENTRE := Vector3(39.,0.,-6.)
var rng := RandomNumberGenerator.new()
var plants := {}
var timber := FORM.new()
const LEAF_GREEN := Color(.48,.78,.64)
const HAZEL := Color("9c6946")
const LIMBS := preload("res://features/hollow/art/orchard.gdshader")

# Round, tapering leaf clusters follow the branch tips. On the nearest row,
# each little fan has an underside and separate leaves along its silhouette.
func _fan(stem: FORM, centre:Vector3, d:Vector3, radius:float, light:float) -> void:
	var side := UP.cross(d).normalized()
	var stem_base := centre - d*radius*.23
	for leaf in 6:
		var a := (leaf-2.5)*.49
		var f := (d*cos(a)+side*sin(a)+UP*rng.randf_range(-.28,.56)).normalized()
		var long := radius*rng.randf_range(.74,1.28)
		var rib := f*long
		var span := f.cross(UP).normalized()
		var across := span*long*rng.randf_range(.26,.412)
		var n := span.cross(f)
		var home := stem_base+side*(leaf-2.5)*radius*.13
		var mid := home+rib*.58+n*.12*long
		var left := mid-across-n*long*.055
		var right := mid+across-n*long*.055
		var end := home+rib-n*long*.22
		var index := stem.vertices.size()
		var heat := clampf(light+rng.randf_range(-.2,.15),.22,1.)
		stem.put(home,(n-f*.5).normalized(),Color(.12,heat*.43,.25))
		stem.put(left,(n-span*.4).normalized(),Color(.53,heat,.73))
		stem.put(right,(n+span*.4).normalized(),Color(.68,heat,.73))
		stem.put(mid,n,Color(.91,heat,.98))
		stem.put(end,(n+f*.67).normalized(),Color(.89,heat,.91))
		for j in [0,1,3,2,0,3,3,1,4,2,3,4]:
			stem.triangles.append(index+j)

func _leafy(groups := 17, fans := 13) -> Mesh:
	var stem := FORM.new()
	stem.oval(Vector3(0.,-.07,0.),Vector3(.72,.68,.73),LEAF_GREEN.darkened(.46),Basis.IDENTITY,9,6,.035)
	for i in groups:
		var h := -1.+2.*(i+.5)/groups
		var a := i*2.39996
		var axis := Vector3(cos(a),0.,sin(a))
		var g := (axis*sqrt(1.-h*h)+UP*h)
		var v := g*rng.randf_range(.612,.814)
		var r := rng.randf_range(.251,.384)
		var k := .67+.24*h
		stem.oval(v,Vector3(r*1.11,r*.89,r),Color(.58+.21*h,k,.76),Basis(UP,a),8,5,.139)
		for j in fans:
			var phi := 2.39996*j+a
			var shift := (Vector3(cos(phi),-.65+1.66*j/(fans-1.),sin(phi))+.39*g).normalized()
			var tip := v + r*shift*.94
			_fan(stem,tip,shift,.398*r,k+.045*j)
	var mat := ShaderMaterial.new()
	mat.shader = TONE
	return stem.mesh(mat)

func _sapling(x:float,z:float,h:float,age:float) -> void:
	var start := Vector3(x,-.33,z)
	var east := Vector3.RIGHT.rotated(UP,rng.randf_range(-PI,PI))
	var lean := east*rng.randf_range(.19,.45)
	var fork := start+lean+UP*h*.49
	var top := start+UP*h+lean*1.43
	timber.twig(PackedVector3Array([start,start+UP*.61-lean*.167,fork,top-lean,top]),
		PackedFloat32Array([.31,.209,.162,.086,.012]),HAZEL,11,.14,.41)
	for j in 5:
		var f := east.rotated(UP,2.39996*j)
		var r := rng.randf_range(.78,1.28)*(.83+h*.076)
		var end := top + f*(1.-.147*j)*1.26- UP*h*(.15-.054*j)
		var join := fork.lerp(top,.105*j)
		var corner := join.lerp(end,.64)+f*.25-UP*.078
		timber.twig(PackedVector3Array([join,corner,end]),PackedFloat32Array([.106,.056,.016]),HAZEL,8,.12,.32)
		_stand(end,Vector3(1.1,.88,1.14)*r,age,true)


func _crown() -> Mesh:
	var tree := FORM.new()
	tree.oval(Vector3(0,-.28,0),Vector3(.95,1.30,.96),Color(.69,.47,.62),Basis.IDENTITY,9,6,.21)
	for i in 10:
		var a := i * 2.39996
		var spread := lerpf(.795,.16,i/9.)
		var scale := rng.randf_range(.38,.53)
		var offset := Vector3(cos(a)*spread, -.25+.122*i, sin(a)*spread)
		var tint := Color(rng.randf_range(.736,1.),.625+.034*i,.84)
		tree.oval(offset, Vector3(scale*1.17,scale,scale*1.05),tint,Basis(UP,a),6,4,.16)
	# A scatter of little sunlit leaves breaks the outside arc.
	for i in 25:
		var a := i*2.39996
		var h := -.22+i*.052
		var w := .99 * (1.-pow(maxf(0.,h-.36),.89)*.62)
		var size := rng.randf_range(.125,.245)
		var at := Vector3(cos(a)*w,h,sin(a)*w)
		tree.oval(at,Vector3(size,size*1.05,size),Color(.97,.88,.91),Basis(UP,-a),5,3,.18)
	for i in tree.vertices.size():
		var y := tree.vertices[i].y
		var tint := tree.colours[i]
		tint.r = lerpf(tint.r, smoothstep(-1.,1.27,y), .64)
		tint.b = maxf(.10, .5 + tree.normals[i].y*.46)
		tree.colours[i] = tint
	var mat := ShaderMaterial.new()
	mat.shader=TONE
	return tree.mesh(mat)


func _stand(p: Vector3, scale: Vector3, age: float, near:bool=false) -> void:
	var tile := Vector3i(floori(p.x/38.),floori(p.z/38.),1 if near else 0)
	if not plants.has(tile): plants[tile] = []
	plants[tile].append([Transform3D(Basis(UP,rng.randf_range(0,TAU)).scaled(scale),p),Color(rng.randf(),age,0)])


func install(host: Node3D) -> void:
	rng.seed=107352
	var shape := _crown()
	for side in 3:
		var radius: float = [158.,106.,72.][side]
		var n := roundi(3.66*radius/3.51)
		for i in n:
			var a := -2.86 + 3.66 * i/n + .004*sin(i*2.4)
			var aim := Vector3(cos(a),0,sin(a))
			var rise := .185 + .056*sin(a*5.44+.17) + .037*cos(a*10.-.3) + .009*sin(a*19.+.6)
			# A lower saddle behind the flowering tree. The same ridge
			# seen from the bedroom stays readable from the pitch.
			var east := smoothstep(-1.12,-.48,a)
			rise=lerpf(rise,.127+.018*cos(9.*a+.75)+.011*sin(a*17.+1.6),east)
			var roof: float = [1.,.83,.65][side]
			var r := radius + rng.randf_range(-4.,4.)
			var factor := clampf(1.0-.114*side,.6,1.)
			var high := r*rise*roof + 3.2
			var age: float = [.95,.62,.30][side]
			# Keep the tree line beyond all the turns in the footpath, including
			# where the route leaves the pitch to climb over the fallen tree.
			if a > -1.15:
				var road := smoothstep(-1.15,-.67,a)
				var beyond := maxf(r, 251. - 15.*side)
				high += road*(beyond-r)*rise*roof*.92
				r = lerpf(r,beyond,road)
			var p := CENTRE+aim*r
			for j in 4:
				var w := rng.randf_range(2.44,3.62)*factor*(1.+.34*east)
				var h := high - j*(4.08*factor) + rng.randf_range(-.71,.86)
				var at := p + aim.cross(UP)*rng.randf_range(-1.71,1.71) - aim*j*2.85 + UP*h
				_stand(at,Vector3(w,w*rng.randf_range(.9,1.18),w),age)
			var under := maxf(4., high*.85)
			_stand(p+aim*3.1+UP*(high-under-4.5), Vector3(8.,under*.915,8.),age)
	for i in 38:
		var x := 5.+float(i)*2.13
		var p := Vector3(x,1.68+sin(x*.34)*.73,-39.-rng.randf_range(0.,2.8))
		for j in 2:
			_stand(p+Vector3(j*.7,j*-.79,j*2.45),Vector3(2.55,2.07,1.69)*(1.-j*.32),.15)
	# Between the far gate and the first tall trees the old dense green
	# wall is broken up by little hazels standing on either side of a dip.
	var saved_seed := rng.state
	var twigs := _leafy()
	rng.state=saved_seed
	for i in 44:
		var z := -.36-i*1.03
		var x := 84.6 + sin(z*.42)*1.28 + rng.randf_range(-.34,1.69)
		var w := rng.randf_range(.65,1.2)
		_stand(Vector3(x,.46+sin(z*.68)*.27,z),Vector3(1.44,1.02,1.23)*w,.19,true)
		if i%2==0:
			_stand(Vector3(x+2.41,.59,z-.31),Vector3(1.83,1.59,1.84)*w,.39,true)
	for i in 11:
		var z := -2.21-4.35*i + rng.randf_range(-.48,.48)
		var h := 3.86+1.25*cos(z*.42)+.58*sin(z*.79)
		_sapling(86.4+rng.randf_range(-1.1,2.35),z,h,.065)
	for i in 23:
		var z := -3.52 - i*2.61
		var p := Vector3(97.+cos(z*.55)*2.,1.,z)
		var rise := smoothstep(.0,19.,absf(z))
		var h := 1.2+sin(z*.44)*.76+3.58*rise+rng.randf_range(-.83,.56)
		_stand(p+UP*h,Vector3(2.33,2.14,2.78),.38,true)
		_stand(p+Vector3(2.,.38,0.),Vector3(3.2,2.12,3.79),.57)
	var hills := Node3D.new()
	hills.name="HazelHills"
	host.add_child(hills)
	var bark := ShaderMaterial.new()
	bark.shader = LIMBS
	timber.finish(hills,"HazelStems",bark,false)
	_batches(hills,shape,twigs)


func _batches(hills:Node3D,shape:Mesh,twigs:Mesh) -> void:
	for tile: Vector3i in plants:
		var rows: Array = plants[tile]
		var m := MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.use_custom_data=true
		m.mesh=shape if tile.z==0 else twigs
		m.instance_count=rows.size()
		for i in rows.size():
			m.set_instance_transform(i,rows[i][0])
			m.set_instance_custom_data(i,rows[i][1])
		var band:=MultiMeshInstance3D.new()
		band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		band.name="Tops_%d_%d_%d" % [tile.x,tile.y,tile.z]
		band.multimesh=m
		hills.add_child(band)


# The spray leaves are individual shapes. From the far end of the pitch
# their projection falls below a single pixel. Keep a softer mass within
# those exact crowns so that the tips of the living trees stay green.
func shelter(host:Node3D,wood:Node) -> void:
	rng.seed=41727
	var shape := _leafy(13,7)
	for tree in wood.scene.get_children():
		if not tree is MeshInstance3D or not String(tree.name).begins_with("GroveStem"):continue
		var p:Vector3=tree.position
		if p.x<2. or p.x>174. or p.z< -83. or p.z>51.:continue
		var h:float=tree.get_aabb().end.y
		if h<3.56:continue
		var foot:=p+UP*h
		var width:=clampf(h*.21,.83,2.32)
		var age:=rng.randf_range(.19,.55)
		_stand(foot-UP*(.069*h),Vector3(1.17,.845,1.12)*width,age)
		for j in 4:
			var aim:=Vector3.FORWARD.rotated(UP,p.z+j*1.571)
			var q:=foot+aim*width*.86-UP*h*rng.randf_range(.079,.215)
			_stand(q, Vector3(.825,.713,.878)*width,age)
	var hills:=Node3D.new()
	hills.name="SummerShade"
	host.add_child(hills)
	for key in plants:
		var rows:Array=plants[key]
		for i in rows.size():
			rows[i][1].b=1.
	_batches(hills,shape,shape)
