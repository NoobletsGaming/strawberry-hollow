extends "res://features/hollow/art/forms.gd"
## A crown is shared between the original survey's four broadleaf swatches.
## Low bushes use a slightly flatter spray with smaller tips. Keep the stem
## transforms intact. The evening woodland reads them when it opens the trail.

const GREEN := preload("res://features/hollow/art/leaf_light.gdshader")
const WOOD := preload("res://features/hollow/art/alder.gdshader")
const PLANTS := preload("res://features/hollow/art/planting_distance.gd")
const PAIRS := {
	&"Deep":["1f5042","63943a","c5ca38"],
	&"Middle":["264d3a","86ad39","d7cf36"],
	&"Light":["405733","9baf2c","e6db42"],
	&"Distant":["256259","629447","b2c352"],
	&"ShrubDark":["1a422e","608f22","c7c928"],
	&"ShrubLight":["384923","8aa422","eed239"],
	&"Cherry":["642457","e6748b","ffd5d2"],
	&"Cornflower":["112f45","477189","94bbe1"],
}
var rng := RandomNumberGenerator.new()

static func paint(label: StringName) -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = GREEN
	for i in 3:
		finish.set_shader_parameter([&"shade",&"green",&"tip"][i],Color(PAIRS[label][i]))
	return finish

func install(root: Node3D) -> void:
	var crown := crown_mesh(false)
	var far := get_script().new()._hilltop() as ArrayMesh
	var bush := get_script().new().crown_mesh(true) as ArrayMesh
	for label in [&"Canopy",&"Understory"]:
		for bed in root.get_node(NodePath(label)).get_children():
			if not bed is MultiMeshInstance3D or not PAIRS.has(bed.name):
				continue
			var tall: bool = label == &"Canopy"
			bed.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			bed.multimesh = bed.multimesh.duplicate()
			bed.multimesh.mesh = crown if tall else bush
			bed.material_override = paint(bed.name)
			# The survey keeps entire trunks for the woodland generator.
			# Their crowns must survive at the same range, even from home.
			if tall:
				_skyline(bed,far)
			PLANTS.beds(bed,66.,0. if tall else 124.,true)
	var bark := ShaderMaterial.new()
	bark.shader = WOOD
	for limb in root.get_node("Trunks").get_children():
		if not limb is MultiMeshInstance3D:
			continue
		limb.multimesh = limb.multimesh.duplicate()
		limb.multimesh.mesh = get_script().new().trunk(limb.name == &"Stem",bark)

# On the outer ridge the leaves are subpixel. Keep the silhouette
# with a softer mass and a scattering of sunlit billows. The original
# positions are still available for the survey's per-tree clearance pass.
func _hilltop() -> ArrayMesh:
	var scale_ := Vector3(1.192,1.272,1.21)
	_puff(Vector3.ZERO,.505,.41,scale_,8,5)
	for i in 7:
		var yaw := 2.39996*i
		var h := -.38+.174*i
		var spread := sqrt(1.-h*h)
		var here := Vector3(sin(yaw)*spread,h,cos(yaw)*spread)
		_puff(here*.37,.244+.027*sin(3.27*i),.41+.057*i,scale_,5,3)
	return mesh()


func _skyline(bed:MultiMeshInstance3D, far:ArrayMesh) -> void:
	var full := bed.multimesh
	var rim := MultiMesh.new()
	rim.transform_format=MultiMesh.TRANSFORM_3D
	rim.mesh=far
	var low:Array[Transform3D]=[]
	var high:Array[Transform3D]=[]
	for i in full.instance_count:
		var t := full.get_instance_transform(i)
		var p := t.origin
		if p.x>183. or p.x< -156. or absf(p.z)>137.:
			high.append(t)
		else:
			low.append(t)
	if high.is_empty():return
	rim.instance_count=high.size()
	for i in high.size():rim.set_instance_transform(i,high[i])
	# Fill the complete static batch before publishing it to the renderer.
	var near_trees := MultiMesh.new()
	near_trees.transform_format=MultiMesh.TRANSFORM_3D
	near_trees.mesh=full.mesh
	near_trees.instance_count=low.size()
	for i in low.size():near_trees.set_instance_transform(i,low[i])
	bed.multimesh=near_trees
	var edge := MultiMeshInstance3D.new()
	edge.name=String(bed.name)+"Hilltops"
	edge.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	edge.transform=bed.transform
	edge.multimesh=rim
	edge.material_override=bed.material_override
	edge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bed.get_parent().add_child(edge)
	PLANTS.beds(edge,79.,0.,false)


func trunk(solid: bool,finish: Material) -> ArrayMesh:
	var ripples := [1.53,1.24,1.06,1.03,1.04,1.12,1.17] if solid else [1.,1.,1.,1.]
	var heights := [-.51,-.466,-.388,-.165,.061,.242,.51] if solid else [-.54,-.01,.216,.538]
	var steps := 14 if solid else 8
	var phase := .442
	for i in heights.size():
		var t: float = heights[i]
		var r := (.417-.19*t)*float(ripples[i])
		var bend := Vector3(sin(t*9.+phase),0.,sin(t*5.+phase))*.096
		for k in steps+1:
			var a := TAU*float(k)/steps
			var yaw := a+.14*t
			var dir := Vector3(cos(yaw),0.,sin(yaw))
			var furrow := sin(yaw*5.)*.105+cos(3.*yaw)*.068
			var p := dir*r*(1.+furrow)+bend+Vector3.UP*t
			if solid and i == 0:
				p += dir*pow(.5+.5*sin(yaw*6.),2.)*.456
			var n := (dir+Vector3.UP*.037+Vector3(dir.z,0,-dir.x)*furrow*1.7).normalized()
			put(p,n,Color(1.,1.,1.),Vector2(a/TAU,t+.5))
		if i>0:
			connect_strip(vertices.size()-2*(steps+1),steps,true)
	return mesh(finish)

func crown_mesh(low: bool) -> ArrayMesh:
	rng.seed = 33160 if low else 2120
	var shape := Vector3(1.077,1.11,1.025) if low else Vector3(1.195,1.316,1.204)
	_puff(Vector3.ZERO,.447,.36,shape,9,5)
	# A branch tip on the next ring grows midway between the tips below.
	# The high, pale ones cast short shadows over the inside of the crown.
	for i in 18:
		var up := -1.+(i+.5)/9.
		var yaw := 2.399963*i
		var flat := sqrt(1.-up*up)
		var centre := Vector3(sin(yaw)*flat,up,cos(yaw)*flat)*rng.randf_range(.325,.423)
		var r := rng.randf_range(.158,.248)
		_puff(centre,r,rng.randf_range(.08,.96),shape,6,4)
		# An open spray on the sun-facing side of each bough. Spread the
		# tips in a spiral around the outward axis so they break the outline
		# instead of becoming buried in the middle of the crown.
		var axis := centre.normalized()
		var across := axis.cross(Vector3.UP).normalized()
		var other := axis.cross(across)
		var phase := rng.randf_range(0.0,TAU)
		for j in 13:
			var h := phase + 2.399963*j
			var v := .985 - j * .083
			var radial := across * cos(h) + other * sin(h)
			var ray := axis*v + radial*sqrt(1.-v*v)
			var p := (centre + ray * r * rng.randf_range(.90,1.065)) * shape
			var normal := (ray*.58 + axis*.39 + Vector3.UP*.13).normalized()
			var lateral := normal.cross(Vector3.UP + radial*.38).normalized()
			lateral=lateral.rotated(normal, rng.randf_range(-.92,.92))
			var upwards := normal.cross(lateral)
			var length := rng.randf_range(.027,.054) * (.91 if low else 1.)
			_fleck(p,normal,lateral,upwards,length)
	return mesh()

# Pack local light, vertical position and a leaf tip mask into RGB.
func _puff(origin: Vector3,r: float,light: float,scale_: Vector3,steps: int,rows: int) -> void:
	for i in rows+1:
		var pitch := PI*(float(i)/rows-.5)
		for j in steps+1:
			var a := TAU*float(j)/steps+.285*i
			var dir := Vector3(cos(a)*cos(pitch),sin(pitch),sin(a)*cos(pitch))
			var v := dir+origin*.784
			var jitter := .066*sin(v.x*7.+v.y*5.)+.075*cos(v.z*12.-v.y*8.4)
			var n := (dir*.54+origin*.94+Vector3.UP*.178).normalized()
			var p := (origin+dir*r*(1.+jitter))*scale_
			put(p,n,Color(clampf(.5+dir.y*.39+jitter,0.,1.),light,.0),Vector2(p.x,p.z))
		if i>0:
			# One triangle at each pole collapses. Spend those indices on
			# leaf tips while keeping the original per-tree budget.
			var start := vertices.size()-2*(steps+1)
			for k in steps:
				var first := start+k
				var upper := first+steps+1
				if i>1:
					triangles.append_array(PackedInt32Array([first,first+1,upper]))
				if i<rows:
					triangles.append_array(PackedInt32Array([upper,first+1,upper+1]))

func _fleck(p: Vector3,n: Vector3,lateral: Vector3,rise: Vector3,r: float) -> void:
	var a := vertices.size()
	var x := (lateral*.925+n*.148)*r
	var y := (rise*.58+n*.35)*r
	var k := rng.randf_range(.24,.895)
	put(p-x-y*.13,n,Color(.65,k,1.),Vector2(.0,.5))
	put(p+y,n,Color(.75,k,1.),Vector2(.5,1.))
	put(p+x+y*.12,n,Color(.94,k,1.),Vector2(1.,.5))
	put(p-y,n,Color(.39,k,1.),Vector2(.5,.0))
	triangles.append_array(PackedInt32Array([a,a+1,a+2,a,a+2,a+3]))
