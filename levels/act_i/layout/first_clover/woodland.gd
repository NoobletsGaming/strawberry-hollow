extends Node3D
## Centimetres inside the study. BankRecovery owns the enlarged transform,
## story clock, camera, floor, trigger volumes and the trembling drop.
const GREEN := preload("res://levels/act_i/layout/first_clover/green.gdshader")
const LOAM := preload("res://levels/act_i/layout/first_clover/loam.gdshader")
const DEW := preload("res://levels/act_i/layout/first_clover/dew.gdshader")
const CLOVER_LOD := preload("res://levels/act_i/layout/first_clover/clover_lod.gd")
const Y := Vector3.UP
var rng := RandomNumberGenerator.new()
var pigment := ShaderMaterial.new()
var earth := ShaderMaterial.new()
var st := SurfaceTool.new()
var count := 0
var _index_cursor := 0
var _clover_parts: Array = []
var kind := 0.0
var give := 1.0
var bloom_root := Vector2.ZERO
var walker: Node3D
var drop: MeshInstance3D

func grow(bead: MeshInstance3D) -> void:
	rng.seed = 147103
	pigment.shader = GREEN
	pigment.set_shader_parameter("origin",global_position)
	pigment.set_shader_parameter("cm",100.0/global_basis.x.length())
	earth.shader = LOAM
	drop = bead
	var recovery := get_parent().get_parent()
	if recovery and recovery.has_method("advance_free"):
		walker = recovery.get("_runner") as Node3D
	_floor_skin()
	_bead()
	_bowers()
	_borders()
	_litter()
	_accents()
	preload("res://features/hollow/art/planting_distance.gd").floor_plants(self)
	_process(0.0)

func _process(_dt: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(walker):
		return
	var foot := to_local(walker.global_position) * 100.0
	pigment.set_shader_parameter("foot", foot)
	earth.set_shader_parameter("foot", foot)

func _start(species: float, flex := 1.0) -> void:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	count = 0
	_index_cursor = 0
	_clover_parts = []
	kind = species
	give = flex

func _v(p: Vector3, color: Color, uv := Vector2.ZERO) -> void:
	st.set_color(color.srgb_to_linear())
	st.set_uv(bloom_root if kind == 5.5 else uv)
	st.set_uv2(Vector2(kind, give))
	st.add_vertex(p * 0.01)
	count += 1

func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	for ix in range(count, count + 3):
		st.add_index(ix)
	_index_cursor += 3
	_v(a, ca)
	_v(b, cb)
	_v(c, cc)

func _row(sides: int, closed := true, reverse := false) -> void:
	var first := count - 2 * sides
	for j in range(sides if closed else sides - 1):
		var a := first + j
		var b := first + (j + 1) % sides
		var c := a + sides
		var d := b + sides
		for ix: int in ([a,b,c,b,d,c] if reverse else [a,c,b,b,c,d]):
			st.add_index(ix)
	_index_cursor += 6 * (sides if closed else sides - 1)

func _commit_mesh() -> ArrayMesh:
	# Also used by the batched planter after its normals task has joined.
	if not _clover_parts.is_empty():
		var mesh := CLOVER_LOD.make(st.commit_to_arrays(), _clover_parts, count)
		if mesh:
			return mesh
	return st.commit()

func _mesh() -> ArrayMesh:
	st.generate_normals()
	return _commit_mesh()

func _plant(label: String) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = _mesh()
	item.material_override = pigment
	item.extra_cull_margin = 0.25
	add_child(item)
	return item

func _scatter(label: String, sites: Array) -> void:
	if sites.is_empty():
		return
	var patch := MultiMesh.new()
	patch.transform_format = MultiMesh.TRANSFORM_3D
	patch.mesh = _mesh()
	patch.instance_count = sites.size()
	for i in sites.size():
		patch.set_instance_transform(i, sites[i])
	var item := MultiMeshInstance3D.new()
	item.name = label
	item.multimesh = patch
	item.material_override = pigment
	item.extra_cull_margin = 0.3
	add_child(item)

func _site(p: Vector3, size: float, angle: float, rise := 1.0) -> Transform3D:
	var basis_at := Basis(Y, angle) * Basis.from_scale(Vector3(size, size * rise, size))
	return Transform3D(basis_at, p * 0.01)

func _dir(a: float) -> Vector3:
	return Vector3(cos(a), 0, sin(a))

func _twig(path: Array, radii: Array, base: Color, end: Color, sides := 7) -> void:
	var normal := Vector3.RIGHT
	for i in path.size():
		var t := float(i) / (path.size()-1)
		var tangent: Vector3 = (path[mini(i+1,path.size()-1)] - path[maxi(i-1,0)]).normalized()
		if absf(normal.dot(tangent)) > 0.96:
			normal = Vector3.BACK
		var other := tangent.cross(normal).normalized()
		normal = other.cross(tangent)
		for j in sides:
			var a := TAU*j/sides
			var offset := (normal*cos(a) + other*sin(a)) * float(radii[i])
			_v(path[i] + offset, base.lerp(end,t) * (0.96 + 0.04*cos(a*3.0+t)), Vector2(j,t))
		if i:
			_row(sides)

func _seed(p: Vector3, radii: Vector3, base: Color, top: Color) -> void:
	var sides := 10 if radii.x > 0.3 else 6
	for i in 7:
		var a := (i/6.0 - 0.5) * 3.14
		for j in sides:
			var b := j*TAU/sides
			var bump := 1.0 + 0.065*sin(3*b + a*1.7 + p.x)
			_v(p + radii * (_dir(b)*cos(a)*bump + Y*sin(a)), base.lerp(top, 0.5 + 0.5*sin(a)))
		if i:
			_row(sides,true,true)

func _floor_skin() -> void:
	# Fold the skirt under the surrounding bank. The playable plane is level.
	_start(0.0)
	for j in 49:
		for i in 73:
			var x := lerpf(-20,310,i/72.0)
			var z := lerpf(-157,99,j/48.0)
			var edge := minf(310.0-x,minf(z+157.0,99.0-z))
			var height := 0.10 - 3.0 * (1.0-smoothstep(0,20,edge))
			_v(Vector3(x,height,z),Color.WHITE)
		if j:
			_row(73,false,true)
	var rug := _plant("WoodlandFloor")
	rug.material_override = earth
	rug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _bead() -> void:
	_start(0)
	# Preserve the original node's scale animation and centre. The neck
	# reaches the curled west leaflet even at the minimum tremble scale.
	for i in 25:
		var v := i/24.0
		var a := (v-0.5)*3.14
		var r := 48.0*cos(a)*(1.0-0.17*sin(a))
		for j in 32:
			_v(_dir(j*TAU/32)*r + Y*(43.0*sin(a)+13.0*pow(v,9)),Color.WHITE)
		if i:
			_row(32,true,true)
	drop.mesh = _mesh()
	var mat := ShaderMaterial.new()
	mat.shader = DEW
	drop.material_override = mat
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Elliptical sections wrap all the way round each blade. The cleft grows
# deeper toward its end. Both sets of ribs use the same skin coordinates.
func _skin(hub: Vector3, d: Vector3, span: float, lift: float, t: float, s: float, face: float) -> Vector3:
	var radius := pow(maxf(0.00005,sin(PI*t)),0.53) * (0.30 + 1.21*t)
	var u := s * radius
	var notch := 0.216 * t*t*t * exp(-12.0*u*u)
	var lengthwise := t - notch
	var fold := (sqrt(u*u+0.0036)-0.06) * (0.195 - 0.13*t) - 0.054*u*u
	var bow := 0.107*sin(PI*t) - 0.085*t*t*t + lift*t
	var rim := 0.043 * face * radius + 0.034*u*t + 0.006*sin(t*15.0)*u*u
	return hub + span * (d*lengthwise + Y*(fold + bow + rim) + Y.cross(d)*u*0.67)

func _heart(hub: Vector3, d: Vector3, span: float, lift: float, color: Color, detail: bool) -> void:
	kind = 2.0
	var rows := 38 if detail else 15
	var sides := 60 if detail else 22
	var first_vertex := count
	var first_index := _index_cursor
	for i in rows+1:
		var t := float(i)/rows
		for j in sides:
			var a := j*TAU/sides
			var p := _skin(hub,d,span,lift,t,cos(a),sin(a))
			_v(p,color,Vector2(cos(a),t))
		if i:
			_row(sides)
	_clover_parts.append(CLOVER_LOD.block(first_index, first_vertex, rows, sides,
		2, 2, 4 if detail else 3, 3 if detail else 2))
	if not detail:
		return
	kind = 3.0
	for face: float in [-1.0,1.0]:
		_rib(hub,d,span,lift,face,0.005,0.982,0.0,0.013)
		for sign_side: float in [-1.0,1.0]:
			for i in 5:
				var start := 0.103 + 0.146*i + sign_side*0.014
				_rib(hub,d,span,lift,face,start,minf(0.968,start + 0.307 - 0.016*i),sign_side*0.925,0.0067)

func _rib(hub: Vector3, d: Vector3, span: float, lift: float, face: float,
		start: float, end: float, side: float, width: float) -> void:
	var path := []
	var radii := []
	var steps := 28 if side == 0.0 else 15
	for i in steps+1:
		var k := i/float(steps)
		var t := lerpf(start,end,k)
		var s := side * sin(k*1.35)
		var y := face * sqrt(1.0 - s*s)
		var r := span * width * (1.0 - 0.86*k) * (1.0 if face < 0 else 0.62)
		path.append(_skin(hub,d,span,lift,t,s,y) - Y*face*r*0.12)
		radii.append(r)
	var first_vertex := count
	var first_index := _index_cursor
	_twig(path,radii,Color("b4ca56"),Color("cadb71"),7)
	# The mid level retains all branching ribs. At the far level only the
	# raised midrib remains; the shader still draws the branching veins.
	_clover_parts.append(CLOVER_LOD.block(first_index, first_vertex, steps, 7,
		2 if side == 0.0 else 3, 1, 4 if side == 0.0 else 0, 2))

func _clover(base: Vector3, hub: Vector3, span: float, heading: float, detail := false, hero := false) -> void:
	var path := []
	var radii := []
	var curl := _dir(heading+0.53) * span * -0.23
	kind = 1.0
	for i in 17:
		var t := i/16.0
		path.append(base.lerp(hub,t) + curl*sin(t*PI))
		radii.append(span*(0.063 - 0.03*t + 0.024*exp(-12.0*t) + 0.013*pow(t,10)))
	var first_vertex := count
	var first_index := _index_cursor
	_twig(path,radii,Color("455926"),Color("a9c739"),14)
	_clover_parts.append(CLOVER_LOD.block(first_index, first_vertex, 16, 14, 4, 2, 8, 2))
	_seed(hub,Vector3(0.047,0.042,0.047)*span,Color("74952b"),Color("b6d054"))
	for k in 3:
		var angle := heading + k*TAU/3.0
		var reach: float = span * [1.0,0.93,1.04][k]
		var lift: float = [-0.065,0.26,0.17][k]
		if hero and k == 0:
			lift = -0.057
		_heart(hub,_dir(angle),reach,lift,[Color("91b73f"),Color("84b333"),Color("a5c43b")][k],detail)

func _bowers() -> void:
	_start(1,0.0)
	# A little south of the direct walk, arching north over the listening spot.
	_clover(Vector3(57,0,-16.4),Vector3(55,10.42,-20),9.22,PI,true,true)
	_plant("FirstClover")
	_start(1,0.34)
	# Frame the existing meeting, leaving its standalone hiding leaf,
	# actor marks, web, and interpolated western entrance clear.
	_clover(Vector3(215,0,-67),Vector3(221,13.6,-57),12.8,3.5,true)
	_clover(Vector3(241,0,-47),Vector3(236,15.3,-53),11.7,4.1,true)
	_plant("ClearingRoof")
	_start(1,0.8)
	for a in [[15,35,14,8,1.4],[38,39,13,9,2.6],[76,8,18,12,-0.6],
			[90,66,12,9,2.4],[126,26,14,8,0.4],[151,64,19,12,1.4],
			[178,23,16,11,2.1],[186,77,17,12,-1.2],[202,31,12,9,0.2]]:
		var base := Vector3(a[0],0,-a[1])
		_clover(base,base + _dir(a[4])*3.2 + Y*float(a[2]),a[3],a[4],true)
	_plant("WaysideHearts")
	# Reuse several unequal clumps for a loose far canopy.
	for group in 3:
		_start(1,0.83)
		var span := 7.6 + group*1.2
		_clover(Vector3.ZERO,Vector3(2,10+group*3,-2),span,0.6+group)
		_clover(Vector3(2,0,1),Vector3(-2,6+group,-1),span*0.62,0.35)
		var sites := []
		for j in 65:
			var p := _margin(24,133)
			if not _open(p,24):
				sites.append(_site(_high_ground(p),rng.randf_range(0.58,2.4),rng.randf()*TAU))
		_scatter("OuterClover"+str(group),sites)


func _center(x: float) -> float:
	return 0.4*minf(x,112.0) + 0.069*maxf(0,x-112) + 1.65*sin(x*0.08)

func _open(p: Vector3, width: float) -> bool:
	var north := -p.z
	if p.x < 27 and north > -39 and north < 16:
		return true
	if p.x > 181 and p.x < 258 and north > 24 and north < 83:
		return true
	return absf(north-_center(p.x)) < width

# Keep the high growth beyond the sweep of the follow camera on the
# north shoulder. Flowers and low moss continue through the opening.
func _high_ground(p: Vector3) -> Vector3:
	var north := -p.z
	var offset := north-_center(p.x)
	if offset > 0.0:
		var shoulder := 9.0*smoothstep(5.,34.,p.x) + 12.0*smoothstep(35.,66.,p.x)
		var edge := (1.0-smoothstep(82.,113.,p.x))*(1.0-smoothstep(26.,70.,offset))
		p.z -= shoulder*edge
	elif p.x>38 and p.x<70:
		p.z += 5.0*(1.0-smoothstep(6.,18.,absf(p.x-55.)))
	return p

func _margin(low: float, high: float) -> Vector3:
	var x := rng.randf_range(3,282)
	var n := _center(x) + rng.randf_range(low,high)*(-1.0 if rng.randf() < 0.5 else 1.0)
	return Vector3(x,0.055,-n)

func _blade(base: Vector3, a: float, length: float, width: float, reach: float, curl: float, tint: Color) -> void:
	var d := _dir(a)
	var crosswise := Y.cross(d)
	var rows := 11 if length > 4 else 6
	for j in rows+1:
		var t := float(j)/rows
		var s := sin(t*PI)
		var lean := t*t*(0.86+0.14*t)
		var p := base + length * (d*reach*lean + Y*(t-curl*pow(t,3.0)) + crosswise*0.06*s)
		var half := width * (0.012+pow(maxf(0.0,sin(PI*(0.19+t*0.81))),0.68))
		var w := crosswise.rotated((d*reach*t+Y).normalized(),0.56*t*sin(a*7))
		for k in 5:
			var u := (k-2)*0.5
			var pt := p+half*(w*u - Y*(0.32*u*u) - d*absf(u)*0.34)
			var col := Color("203d26").lerp(tint,0.16+0.84*pow(t,0.68))
			if k==2:
				col = col.lightened(0.10)
			_v(pt,col,Vector2(u,t))
		if j:
			_row(5,false,true)

func _frond(base: Vector3, a: float, size: float) -> void:
	var path := []
	var radii := []
	var d := _dir(a)
	for i in 25:
		var t := i/24.0
		var p := base + size*(d*0.84*t*t + Y*(1.64*t-1.12*t*t))
		path.append(p)
		radii.append(size*(0.014-0.011*t))
		if i<5 or i%2==0:
			continue
		for side: float in [-1.0,1.0]:
			var reach := size*(0.018+0.25*sin(PI*t))
			var u := a+side*(1.19-0.38*t)
			_blade(p,u,reach,reach*0.19,1.0,0.84+0.33*t,Color("b9c842"))
	_twig(path,radii,Color("6a872d"),Color("bbcf46"))

func _borders() -> void:
	# Beyond the meeting, overlap deep leaves against the far horizon.
	_start(4,0.45)
	for j in 11:
		_blade(_dir(j*2.41)*1.7,j*2.41,13.0+j*2.7,2.3,0.42,0.26,Color("387347"))
	var backdrop := []
	for j in 44:
		var p := Vector3(rng.randf_range(268,307),-1,rng.randf_range(-139,93))
		backdrop.append(_site(p,rng.randf_range(1.05,2.6),j*2.4))
	_scatter("DistantSpires",backdrop)
	for group in 5:
		_start(4,1.0)
		var sites := []
		var color := Color("458046").lerp(Color("a6ba36"),group*0.25)
		for j in 7:
			var a := j*2.4
			_blade(_dir(a)*0.5,a,rng.randf_range(9,26),rng.randf_range(0.53,1.53),
				rng.randf_range(0.11,0.54),rng.randf_range(0.04,0.48),color)
		for j in 108:
			var p := _margin(13.0,132)
			if _open(p,13.0):continue
			var edge := smoothstep(12,64,absf(p.z+_center(p.x)))
			var size := lerpf(0.57,1.97,edge)*rng.randf_range(0.58,1.54)
			sites.append(_site(_high_ground(p),size,rng.randf()*TAU))
		_scatter("Woodrush"+str(group),sites)
	for group in 3:
		_start(4,1.0)
		for j in 3:
			_frond(Vector3.ZERO,j*2.41,7.5+2*group+j*1.2)
		var ferns := []
		for i in 32:
			var p := _margin(12,82)
			if not _open(p,12):ferns.append(_site(_high_ground(p),rng.randf_range(0.45,1.5),rng.randf()*TAU))
		_scatter("Fern"+str(group),ferns)
		_start(5,1.0)
		_posy(Vector3.ZERO,1,group != 1)
		var flowers := []
		for i in 38:
			var p := _margin(7.8,47)
			if not _open(p,7.8):
				if Vector2(p.x-57,p.z+16.4).length()<3.3:
					p.z+=4.3
				flowers.append(_site(p,rng.randf_range(0.60,1.47),rng.randf()*TAU))
		var marks := [[19,-14],[23,15],[37,5],[53,13],[61,14],[68,35],[91,28],[114,52],
			[130,37],[156,55],[172,38],[180,58],[193,63],[210,66],[233,72]]
		for i in range(group,marks.size(),3):
			var a: Array = marks[i]
			flowers.append(_site(Vector3(a[0],0.06,-a[1]),rng.randf_range(0.84,1.17),rng.randf()*TAU))
		_scatter("WoodSorrel"+str(group),flowers)

func _litter() -> void:
	for group in 4:
		var cushions := []
		var stones := []
		var shoots := []
		var chips := []
		var grass := []
		for i in 520:
			var p := _margin(3.2,79)
			if p.x>208 and p.x<249 and -p.z>35 and -p.z<69:continue
			var gap := absf(p.z+_center(p.x))
			var edge := smoothstep(3.2,19,gap)
			var size := rng.randf_range(0.24,1.22)*(0.33+1.25*edge)
			var angle := rng.randf()*TAU
			# The low reverse lens sweeps this patch above the landing.
			var near_landing := Vector2(p.x-14.0,(p.z-3.0)*0.62).length()
			size *= lerpf(0.12,1.0,smoothstep(6.5,12.,near_landing))
			if p.x<106 and -p.z>_center(p.x):
				var pocket := smoothstep(4.,9.,gap)*(1.0-smoothstep(16.,28.,gap))
				size *= 1.0-0.66*pocket
			if i%3==0:
				stones.append(_site(p,size,angle,rng.randf_range(0.42,1.02)))
			else:
				cushions.append(_site(p,size,angle,rng.randf_range(0.5,1.13)))
			for j in 3:
				var q := p+_dir(angle+j*2.3)*size*rng.randf_range(1.0,3.5)
				grass.append(_site(q,0.17+size*rng.randf_range(0.5,1.45),angle+j))
		for i in 640:
			var p := _margin(0,13.5)
			if p.x>208:continue
			var edge := smoothstep(1.3,8,absf(p.z+_center(p.x)))
			var item := _site(p,rng.randf_range(0.15,0.56)+edge*rng.randf_range(0.0,0.58),rng.randf()*TAU)
			if i%3==0:chips.append(item)
			else:shoots.append(item)
		if group==0:
			for p: Vector3 in [Vector3(56,0,-16),Vector3(59,0,-17),Vector3(54,0,-13),Vector3(22,0,-16)]:
				cushions.append(_site(p,0.95,0.3))
			stones.append(_site(Vector3(55.1,0,-17.2),0.88,0.5))
		_start(6,0)
		var stone: Color = [Color("ae866a"),Color("998477"),Color("bf9d71"),Color("81736b")][group]
		_seed(Vector3(0,-0.1,0),Vector3(1.53,1.24,1.16),Color("4d3932"),stone)
		_seed(Vector3(1.36,-0.04,0.5),Vector3(0.7,0.59,0.6),Color("492f25"),stone)
		_scatter("Riverstone"+str(group),stones)
		_start(6,0)
		_seed(Vector3(0,0.02,0),Vector3(0.46,0.19,0.27),Color("533828"),stone)
		_seed(Vector3(-0.64,0.03,0.15),Vector3(0.27,0.17,0.16),Color("533828"),stone)
		_scatter("Grit"+str(group),chips)
		_start(7,0.82)
		var gold := Color("759131").lerp(Color("b0bd3a"),group*0.28)
		for j in 7:
			var a := j*2.4
			_blade(_dir(a)*0.17,a,rng.randf_range(0.27,0.83),0.063,0.55,0.15,gold)
		_scatter("Sprigs"+str(group),shoots)
		_start(7,0.94)
		for j in 7:
			var a := j*2.4
			_blade(_dir(a)*0.24,a,rng.randf_range(0.69,2.3),rng.randf_range(0.08,0.22),0.56,0.25,gold)
		_scatter("Sedge"+str(group),grass)
		_start(8,0)
		var mound := Vector3(2.86,1.13,2.05)
		_seed(Vector3(0,-0.19,0),mound,Color("1c3119"),gold)
		for j in 15:
			var a := j*2.39
			var r := sqrt(rng.randf())
			var p := (_dir(a)*r+Y*sqrt(1.0-r*r))*mound - Y*0.32
			_seed(p,Vector3(0.76,0.47,0.61)*rng.randf_range(0.43,1.0),Color("42571e"),gold)
		kind = 7
		give = 0.62
		for j in 57:
			var a := j*2.4
			var r := sqrt(rng.randf())
			var p := (_dir(a)*r+Y*sqrt(1.0-r*r))*mound - Y*0.24
			var w := _dir(a+1.2)*0.066
			_tri(p-w,p+w,p+Y*rng.randf_range(0.17,0.45)+_dir(a)*0.12,Color("4f721d"),gold,gold.lightened(0.12))
		_scatter("Pincushion"+str(group),cushions)


func _toadstool(p: Vector3, height: float, width: float, direction: float) -> void:
	# A fluted skirt curls into a russet cap.
	var slope := _dir(direction)
	var axis := (Y+slope*0.19).normalized()
	var hub := p+axis*height
	var u := Y.cross(axis).normalized()
	var v := axis.cross(u)
	kind = 9.0
	give = 0.0
	_twig([p-Y*0.3,p.lerp(hub,0.32)+slope*0.14,p.lerp(hub,0.72),hub],
		[height*0.26,height*0.16,height*0.113,height*0.23],Color("886044"),Color("ffe8ae"),16)
	var section := [[0.02,0.00,"aa6438"],[0.37,-0.09,"f3c88d"],[0.77,-0.16,"ffdaa1"],
		[0.97,-0.18,"ffe5ae"],[1.0,-0.12,"ffcd7c"],[0.96,-0.025,"e6974d"],
		[0.82,0.14,"d06a37"],[0.68,0.30,"bf5229"],[0.42,0.422,"cf642f"],
		[0.23,0.47,"e4843a"],[0.001,0.49,"eba450"]]
	for i in section.size():
		var profile: Array = section[i]
		for j in 80:
			var a := TAU*j/80.0
			var flute := 0.0 if i>3 or j%2==0 else 1.0
			var r := float(profile[0])*(1.0+0.031*cos(a*3.0)+0.017*sin(a*7.0))
			var h := float(profile[1])-flute*0.022+0.036*sin(4*a)*r*r
			var point := hub + width*((u*cos(a)+v*sin(a))*r + axis*h)
			_v(point,Color(profile[2]).darkened(flute*0.22))
		if i:_row(80)
	for j in 12:
		var a := j*2.4
		var r := 0.21+0.058*(j%8)
		var h := 0.49-0.45*r*r
		var center := hub + width*((u*cos(a)+v*sin(a))*r + axis*h)
		_seed(center,Vector3(0.068,0.046,0.064)*width,Color("cf8545"),Color("ffe5aa"))

func _bell(p: Vector3, a: float, height: float) -> void:
	# Bent pedicel, clasping green sepals, a flared five-point mouth.
	var d := _dir(a)
	var path := []
	var radii := []
	# Bend the whole flower around its root. The generic foliage flex also
	# pushes vertices down near the camera and can flatten a tall bell.
	kind = 5.5
	bloom_root = Vector2(p.x, p.z)
	# Rooted flowers don't use the ordinary flex coefficient. Store their
	# span instead so petals, anthers, leaves and stem share one silhouette.
	var prior := give
	give = -height
	for i in 17:
		var t := i/16.0
		path.append(p+height*(d*(0.51*t*t*t-0.18*t)+Y*(1.52*t-0.63*pow(t,4.0))))
		radii.append(height*(0.023-0.013*t))
	_twig(path,radii,Color("3a572a"),Color("b8bf46"),9)
	var hub: Vector3 = path.back()
	var axis := (d*0.54-Y).normalized()
	var u := Y.cross(axis).normalized()
	var v := axis.cross(u)
	var w := height*0.33
	_seed(hub,Vector3(0.055,0.067,0.055)*height,Color("62802d"),Color("baca58"))
	for i in 17:
		var t := i/16.0
		for j in 45:
			var a0 := j*TAU/45
			var petal := 0.5+0.5*cos(a0*5.)
			var length := t-0.136*pow(t,5.)*petal
			var spread := 0.045+0.36*sin(t*PI*0.74)+0.23*pow(t,6.)-0.063*petal*t
			var point := hub + w*(axis*length + (u*cos(a0)+v*sin(a0))*spread)
			var dye := Color("583068").lerp(Color("bc78d8"),smoothstep(0.0,0.86,t))
			dye = dye.lerp(Color("ffe0ee"),0.65*smoothstep(0.84,1.0,t))
			_v(point,dye.darkened(0.13*petal))
		if i:_row(45)
	for i in 5:
		var a0 := TAU*i/5.0
		var side := u*cos(a0)+v*sin(a0)
		var end := hub+(axis*0.95+side*0.16)*w
		_twig([hub,end],[0.022*w,0.015*w],Color("eed298"),Color("ffe697"),5)
		_seed(end,Vector3(.047,.072,.047)*w,Color("e88d3b"),Color("ffdf6c"))
		_blade(p,a+a0,height*0.52,height*0.058,0.69,0.33,Color("778f38"))
	give = prior

func _accents() -> void:
	_start(5)
	for spec in [[29,2,8.6,-1.3],[59,51,8.4,1.55],[97,26,9.4,-1.8],
			[136,59,8.4,1.7],[174,34,6.8,-1.7],[210,76,10.6,0.7],[244,72,8.5,2.3]]:
		var p := Vector3(spec[0],0.035,-spec[1])
		_bell(p,spec[3],spec[2])
		_bell(p+Vector3(0.72,0,0.19),spec[3]+0.87,spec[2]*0.78)
		_bell(p-Vector3(0.72,0,0.19),spec[3]-0.85,spec[2]*0.62)
	_plant("NoddingBells")
	_start(9,0)
	for spec in [[36,29,2.9,1.8],[40,32,1.75,1.31],[111,33,5.3,3.0],
			[108,34,3.37,2.23],[111,35,1.92,1.51],[145,55,2.18,1.65],[204,69,3.6,2.7]]:
		_toadstool(Vector3(spec[0],0.06,-spec[1]),spec[2],spec[3],spec[1]*2.5)
	_plant("HoneyCaps")
	# The slope crosses the top of the flat floor at x = -3.9 cm.
	# Tuck cushions into the grade without moving either collision body.
	preload("res://levels/act_i/layout/first_clover/tufted_moss.gd").grow(self)
	_start(5)
	for i in [-16,-9,10,14,23]:
		_posy(Vector3(-4,0.09,-i),rng.randf_range(0.66,1.13),i%2==0)
	_plant("LandingFlowers")

# Woodland flowers, modeled in centimetres. The five petals turn up at their edges
# and have separate warm throats, pale tips and a shallow central fold.
func _posy(p: Vector3, size: float, pink: bool) -> void:
	if size <= 0.0:
		return
	kind = 5.5
	bloom_root = Vector2(p.x,p.z)
	var turn: float = rng.randf_range(0.0, TAU)
	var heights: Array[float] = [1.72, 2.32, 1.98]
	var reaches: Array[float] = [0.62, 0.35, 0.76]
	for i in range(3):
		var angle: float = turn + float(i) * TAU / 3.0 + rng.randf_range(-0.12, 0.12)
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var sideways: Vector3 = outward.cross(Vector3.UP)
		var root: Vector3 = p + outward * (0.13 * size)
		var crown: Vector3 = p + outward * (reaches[i] * size) + Vector3.UP * (heights[i] * size)
		var stem_mid: Vector3 = root.lerp(crown, 0.54) + sideways * (0.11 * size)
		_twig([root, stem_mid, crown], [0.047 * size, 0.033 * size, 0.023 * size],
			Color("496522"), Color("a6bc49"), 6)
		# A pair of leaves branches from the stem at different heights.
		for j in range(2):
			var joint_t: float = 0.30 + float(j) * 0.19
			var joint: Vector3 = root.lerp(stem_mid, joint_t / 0.54)
			var leaf_angle: float = angle + (1.05 if j == 0 else -1.18)
			var leaf_dir: Vector3 = Vector3(cos(leaf_angle), 0.0, sin(leaf_angle))
			var leaf_base: Vector3 = joint + (leaf_dir * 0.15 + Vector3.UP * 0.10) * size
			_twig([joint, leaf_base], [0.022 * size, 0.013 * size], Color("668331"), Color("8caa43"), 5)
			_posy_leaf(leaf_base, leaf_dir, (0.61 - float(j) * 0.08) * size, 0.17 * size)
		var face: Vector3 = (Vector3.UP + outward * rng.randf_range(0.18, 0.38)).normalized()
		var radius: float = rng.randf_range(0.49, 0.64) * size
		_posy_bloom(crown, radius, face, angle + 0.3, pink if i != 1 else not pink)

	# Two closed buds sit below the open flowers.
	for i in range(2):
		var angle: float = turn + 0.9 + float(i) * 2.9
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var root: Vector3 = p + outward * (0.10 * size)
		var tip: Vector3 = p + outward * ((0.89 + 0.13 * float(i)) * size) + Vector3.UP * ((1.31 + 0.19 * float(i)) * size)
		var mid: Vector3 = root.lerp(tip, 0.55) - outward * (0.09 * size)
		_twig([root, mid, tip], [0.047 * size, 0.038 * size, 0.036 * size], Color("698538"), Color("b4c958"), 7)
		_posy_bud(tip, size, pink, outward)

	# Low leaves fill the space under the stems without hiding their bases.
	for i in range(4):
		var angle: float = turn + float(i) * TAU / 4.0 + 0.42
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var leaf_base: Vector3 = p + outward * (0.14 * size) + Vector3.UP * (0.18 * size)
		_twig([p, leaf_base], [0.034 * size, 0.018 * size], Color("4b6524"), Color("789537"), 5)
		_posy_leaf(leaf_base, outward, 0.72 * size, 0.19 * size)


func _posy_bloom(p: Vector3, radius: float, face: Vector3, phase: float, pink: bool) -> void:
	var axis_u: Vector3 = (Vector3.RIGHT - face * Vector3.RIGHT.dot(face)).normalized()
	var axis_v: Vector3 = axis_u.cross(face).normalized()
	for i in range(5):
		var angle: float = phase + float(i) * TAU / 5.0
		var radial: Vector3 = axis_u * cos(angle) + axis_v * sin(angle)
		var side: Vector3 = radial.cross(face).normalized()
		_posy_sepal(p - face * (radius * 0.06), radial, side, face, radius * 0.62)
		var petal_radius: float = radius * (1.0 + 0.035 * sin(angle * 3.0 + phase))
		var points: Array = []
		var colors: Array = []
		for row in range(8):
			var t: float = float(row) / 7.0
			var row_points: Array[Vector3] = []
			var row_colors: Array[Color] = []
			for col in range(5):
				var s: float = float(col) * 0.5 - 1.0
				row_points.append(_posy_petal_point(p, face, radial, side, petal_radius, t, s, angle))
				row_colors.append(_posy_petal_color(t, s, pink))
			points.append(row_points)
			colors.append(row_colors)
		for row in range(7):
			for col in range(4):
				_tri(points[row][col], points[row + 1][col], points[row + 1][col + 1],
					colors[row][col], colors[row + 1][col], colors[row + 1][col + 1])
				_tri(points[row][col], points[row + 1][col + 1], points[row][col + 1],
					colors[row][col], colors[row + 1][col + 1], colors[row][col + 1])

	# The warm disk and its ring of pollen-tipped filaments stand above the petals.
	_seed(p + face * (radius * 0.035), Vector3.ONE * (radius * 0.19), Color("c88626"), Color("ffcd4d"))
	for i in range(5):
		var angle: float = phase + float(i) * TAU / 5.0
		var radial: Vector3 = axis_u * cos(angle) + axis_v * sin(angle)
		var start: Vector3 = p + radial * (radius * 0.08) + face * (radius * 0.08)
		var tip: Vector3 = p + radial * (radius * 0.23) + face * (radius * 0.25)
		_twig([start, tip], [radius * 0.022, radius * 0.014], Color("e0a13c"), Color("ffe083"), 5)
		_seed(tip, Vector3(radius * 0.060, radius * 0.048, radius * 0.060), Color("de9429"), Color("ffe073"))


func _posy_petal_point(p: Vector3, face: Vector3, radial: Vector3, side: Vector3, radius: float, t: float, s: float, phase: float) -> Vector3:
	var arch: float = maxf(0.0, sin(PI * pow(t, 0.82)))
	var width: float = radius * (0.37 * pow(arch, 0.58) + 0.006)
	var edge: float = pow(absf(s), 1.7)
	var curl: float = 0.22 * t * t + 0.15 * edge * arch
	curl += 0.034 * sin(5.0 * PI * t + phase) * pow(absf(s), 3.0) * arch
	curl += 0.025 * cos(s * TAU) * arch
	var distance: float = radius * (0.10 + 0.90 * t - 0.035 * edge * pow(t, 6.0))
	return p + radial * distance + side * (s * width) + face * (radius * curl)


func _posy_petal_color(t: float, s: float, pink: bool) -> Color:
	var throat: Color = Color("dc7187") if pink else Color("e9b66c")
	var body: Color = Color("ffa9be") if pink else Color("fff1d5")
	var rim: Color = Color("ffe0db") if pink else Color("fffae9")
	var color: Color = throat.lerp(body, smoothstep(0.0, 0.62, t))
	var gleam: float = 0.33 * absf(s) + 0.43 * smoothstep(0.55, 1.0, t)
	gleam += 0.08 * (1.0 - absf(s)) * sin(PI * t)
	return color.lerp(rim, clampf(gleam, 0.0, 1.0))


func _posy_sepal(p: Vector3, radial: Vector3, side: Vector3, face: Vector3, length: float) -> void:
	var root: Vector3 = p + radial * (length * 0.10) - face * (length * 0.04)
	var middle: Vector3 = p + radial * (length * 0.56) - face * (length * 0.06)
	var ridge: Vector3 = middle + face * (length * 0.045)
	var left: Vector3 = middle - side * (length * 0.15)
	var right: Vector3 = middle + side * (length * 0.15)
	var tip: Vector3 = p + radial * length - face * (length * 0.12)
	var dark: Color = Color("57752b")
	var light: Color = Color("a0b843")
	_tri(root, left, ridge, dark, dark, light)
	_tri(root, ridge, right, dark, light, dark)
	_tri(left, tip, ridge, dark, light, light)
	_tri(ridge, tip, right, light, light, dark)


func _posy_bud(p: Vector3, size: float, pink: bool, outward: Vector3) -> void:
	var base: Color = Color("c47782") if pink else Color("dab66e")
	var top: Color = Color("ffc4ce") if pink else Color("fff4d9")
	_seed(p + Vector3.UP * (size * 0.11), Vector3(0.115, 0.22, 0.115) * size, base, top)
	var side_axis: Vector3 = outward.cross(Vector3.UP).normalized()
	_seed(p - Vector3.UP * (0.036 * size), Vector3(0.102, 0.112, 0.102) * size, Color("58742d"), Color("92b44f"))
	for i in range(5):
		var angle: float = float(i) * TAU / 5.0
		var radial: Vector3 = outward * cos(angle) + side_axis * sin(angle)
		var side: Vector3 = radial.cross(Vector3.UP).normalized()
		var root: Vector3 = p - Vector3.UP * (0.06 * size)
		var left: Vector3 = p + radial * (0.10 * size) - side * (0.050 * size) + Vector3.UP * (0.06 * size)
		var right: Vector3 = p + radial * (0.10 * size) + side * (0.050 * size) + Vector3.UP * (0.06 * size)
		var ridge: Vector3 = p + radial * (0.13 * size) + Vector3.UP * (0.08 * size)
		var tip: Vector3 = p + radial * (0.10 * size) + Vector3.UP * (0.20 * size)
		var dark: Color = Color("56752a")
		var light: Color = Color("9cb441")
		_tri(root, left, ridge, dark, dark, light)
		_tri(root, ridge, right, dark, light, dark)
		_tri(left, tip, ridge, dark, light, light)
		_tri(ridge, tip, right, light, light, dark)


func _posy_leaf(p: Vector3, direction: Vector3, length: float, width: float) -> void:
	var side: Vector3 = direction.cross(Vector3.UP).normalized()
	var points: Array = []
	var dark: Color = Color("526d25")
	var edge: Color = Color("829f37")
	var vein: Color = Color("a8bd51")
	for row in range(10):
		var t: float = float(row) / 9.0
		var arch: float = maxf(0.0, sin(PI * t))
		var tooth: float = 0.78 if row % 2 == 1 else 1.0
		var half_width: float = width * (pow(arch, 0.70) * tooth + 0.008)
		var center: Vector3 = p + direction * (length * t)
		center += Vector3.UP * (length * (0.42 * t + 0.21 * arch))
		var fold: float = width * 0.23 * arch
		points.append([center - side * half_width - Vector3.UP * fold, center,
			center + side * half_width - Vector3.UP * fold])
	for row in range(9):
		_tri(points[row][0], points[row + 1][0], points[row + 1][1], edge, edge, vein)
		_tri(points[row][0], points[row + 1][1], points[row][1], edge, vein, vein)
		_tri(points[row][1], points[row + 1][1], points[row + 1][2], vein, vein, dark)
		_tri(points[row][1], points[row + 1][2], points[row][2], vein, dark, dark)
	# Small diagonal veins run toward the serrations.
	for row in [2, 4, 6]:
		for edge_index in [0, 2]:
			var start: Vector3 = points[row][1] + Vector3.UP * (width * 0.025)
			var end: Vector3 = points[row + 1][edge_index].lerp(points[row + 1][1], 0.10) + Vector3.UP * (width * 0.025)
			var nearby: Vector3 = start.lerp(points[row + 1][1], 0.09)
			_tri(start, end, nearby, vein, edge, vein)
