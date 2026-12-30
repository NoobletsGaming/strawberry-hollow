extends RefCounted
## Offline joinery for a forked trunk. Blend the tapered heartwood of each
## branch into the bole, then build one closed surface through the crossings.
## Coordinates are metres local to the foot of the tree.
const STEP := .036
const COUNT := 148
const ROW := COUNT
const SLAB := ROW * COUNT
const SIZE := COUNT*SLAB
const ORIGIN := Vector3(-2.64,-1.1,-2.64)
const HOPS := [0,1,ROW,ROW+1,SLAB,SLAB+1,SLAB+ROW,SLAB+ROW+1]
const CORNERS := [Vector3.ZERO,Vector3(1,0,0),Vector3(0,1,0),Vector3(1,1,0),
	Vector3(0,0,1),Vector3(1,0,1),Vector3(0,1,1),Vector3.ONE]
const EDGES := [[0,1],[2,3],[4,5],[6,7],[0,2],[1,3],[4,6],[5,7],[0,4],[1,5],[2,6],[3,7]]
var grid := PackedFloat32Array()
var surface := PackedInt32Array()
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var index := PackedInt32Array()
var active := PackedInt32Array()
var missed := 0

func _init() -> void:
	grid.resize(SIZE)
	grid.fill(10.)
	surface.resize(SIZE)
	surface.fill(-1)

func grow(a:Vector3, b:Vector3, w:float, r:float, blend:float) -> void:
	var wide := Vector3.ONE*(maxf(w,r)+blend+.08)
	var lo := Vector3i(((a.min(b)-wide-ORIGIN)/STEP).floor()).max(Vector3i.ONE)
	var hi := Vector3i(((a.max(b)+wide-ORIGIN)/STEP).ceil()).min(Vector3i.ONE*(COUNT-1))
	var d := b-a
	var axis := d/d.length_squared()
	var turn := d.normalized().cross(Vector3(.3,.12,.95)).normalized()
	for z in range(lo.z, hi.z):
		for y in range(lo.y, hi.y):
			var start := ORIGIN+Vector3(0,y,z)*STEP-a
			var row := z*SLAB + y*ROW
			for x in range(lo.x, hi.x):
				var v := start+Vector3.RIGHT*(x*STEP)
				var t := clampf(v.dot(axis),.0,1.)
				var radial := v-d*t-turn*(.036*sin(t*PI))
				var radius := lerpf(w,r,t)
				var distance := radial.length()-radius
				var old := grid[row+x]
				if distance > old+blend:
					continue
				var joint := maxf(blend - absf(distance-old),0.)
				grid[row+x]=minf(old,distance)-joint*joint/(4.*blend)

func _flute() -> void:
	# Long swells in the bark. Towards the base a curl becomes a root.
	var known := PackedByteArray()
	known.resize(SIZE)
	var n := FastNoiseLite.new()
	n.seed=798429
	n.frequency=1.
	n.fractal_octaves=2
	n.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	for z in range(1,COUNT-1):
		for y in range(1,COUNT-1):
			var off := z*SLAB+y*ROW
			var base := ORIGIN+Vector3(0,y,z)*STEP
			var twist := base.y*.37
			for x in range(1,COUNT-1):
				var i := off+x
				if absf(grid[i])>.24: continue
				var p := base+Vector3.RIGHT*(x*STEP)
				var core := 1.-smoothstep(.53,1.38,p.length()*.09+Vector2(p.x,p.z).length())
				var a := atan2(p.z,p.x)+.18*sin(.75*p.y)
				var grain := n.get_noise_3d(3.19*p.x+twist,1.17*p.y,3.19*p.z-twist)
				var ridges := (.029*sin(a*7.-twist)+.017*sin(a*12.+twist))
				grid[i]+=grain*(.033+.033*core)+core*ridges
				# A sharp turn can change sign faster than a nominal cell width.
				# Include every cell incident on this side of the surface.
				if grid[i] < 0.:
					for hop: int in HOPS:
						if known[i-hop]: continue
						active.append(i-hop)
						known[i-hop] = 1

func _join(i:int, u:int, v:int, inside:bool) -> void:
	var a := surface[i]
	var b := surface[i-u]
	var c := surface[i-u-v]
	var d := surface[i-v]
	if mini(mini(a,b),mini(c,d)) < 0:
		missed += 1
		push_error("Open surface at %d" % i)
		return
	if inside:
		index.append_array(PackedInt32Array([a,d,b, b,d,c]))
	else:
		index.append_array(PackedInt32Array([a,b,d, b,c,d]))

func mesh() -> ArrayMesh:
	_flute()
	for i in active:
		var inside := grid[i] < 0.
		var diff := false
		for hop: int in HOPS:
			if (grid[i+hop] < 0.) != inside:
				diff = true
				break
		if not diff: continue
		var pos := Vector3.ZERO
		var count := 0
		for edge: Array in EDGES:
			var a: int = edge[0]
			var b: int = edge[1]
			var l := grid[i+HOPS[a]]
			var r := grid[i+HOPS[b]]
			if (l<0.) != (r<0.):
				pos += CORNERS[a].lerp(CORNERS[b],l/(l-r))
				count += 1
		var dx := grid[i+1]-grid[i]+grid[i+ROW+1]-grid[i+ROW]+grid[i+SLAB+1]-grid[i+SLAB]+grid[i+SLAB+ROW+1]-grid[i+SLAB+ROW]
		var dy := grid[i+ROW]-grid[i]+grid[i+ROW+1]-grid[i+1]+grid[i+SLAB+ROW]-grid[i+SLAB]+grid[i+SLAB+ROW+1]-grid[i+SLAB+1]
		var dz := grid[i+SLAB]-grid[i]+grid[i+SLAB+1]-grid[i+1]+grid[i+SLAB+ROW]-grid[i+ROW]+grid[i+SLAB+ROW+1]-grid[i+ROW+1]
		surface[i] = vertices.size()
		@warning_ignore("integer_division")
		var chunk := Vector3(i%ROW,(i/ROW)%ROW,i/SLAB)
		vertices.append(ORIGIN+(chunk+pos/count)*STEP)
		normals.append(Vector3(dx,dy,dz).normalized())
	for i in active:
		if surface[i]<0: continue
		var in_wood := grid[i]<0.
		if (grid[i+1]<0.)!=in_wood: _join(i,ROW,SLAB,in_wood)
		if (grid[i+ROW]<0.)!=in_wood: _join(i,SLAB,1,in_wood)
		if (grid[i+SLAB]<0.)!=in_wood: _join(i,1,ROW,in_wood)
	var model := ArrayMesh.new()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_INDEX] = index
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	print("Park heartwood ",vertices.size()," vertices, ",index.size()/3," faces")
	return model
