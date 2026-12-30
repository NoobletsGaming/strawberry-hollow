extends MeshInstance3D
## The path is a raised shelf. This verge runs *down* the outside of the
## shelf, well beyond the walk line, so neither roots nor feet hang in air.
const TURF := preload("res://features/hollow/trail/scenery/bank.gdshader")
const MARK := Vector3(19.62,2.215,-28.13)
const WIDTH := 3.22
const SLICES := 42
const ROW_Z := [-1.65,-1.54,-1.36,-1.07,-.57,-.28,.0,.45,.98,1.23,1.37,1.50,1.61,1.68,1.83]
const ROW_Y := [-.059,-.026,.076,.135,.09,.0,.012,.041,.056,.019,-.035,-.14,-.42,-1.03,-2.83]

# The bank is fixed in world space. Cache only points and the immutable mesh.
static var _grid: Array[PackedVector3Array] = []
static var _bank_mesh: ArrayMesh

static func _point(x: float, row: int) -> Vector3:
	var roll := .5 + .28*sin(2.7*x) + .22*sin(.93*x+1.3)
	var edge := smoothstep(1.94,WIDTH,absf(x))
	var fall := 2.3 * edge
	var scallop := sin(x*4.8+.6)*.068 + cos(x*8.3)*.043
	var value: float = ROW_Z[row]
	var w := smoothstep(-1.49,-.16,value)
	var noise := .01 + .06*absf(value)
	var depth := float(ROW_Y[row]) - fall + noise*(roll-.5)
	if row > 10:
		depth -= .27*scallop*float(row-10)
	return MARK + Vector3(x,depth,value+(scallop*.84 - edge*.42)*w)


static func _prepare_grid() -> void:
	if not _grid.is_empty():
		return
	for ix in SLICES+1:
		var x := lerpf(-WIDTH, WIDTH, float(ix)/SLICES)
		var column := PackedVector3Array()
		for iz in 15:
			column.append(_point(x,iz))
		_grid.append(column)


## Sample the same triangles used by setup, in coordinates relative to MARK.
static func sample_surface(x: float, z: float) -> Vector3:
	_prepare_grid()
	var cell := clampf((x+WIDTH)/(2.*WIDTH)*SLICES,0.,float(SLICES)-.00001)
	var col := int(floor(cell))
	var t := cell-float(col)
	for row in 14:
		var a: Vector3 = _grid[col][row]-MARK
		var b: Vector3 = _grid[col+1][row]-MARK
		var c: Vector3 = _grid[col][row+1]-MARK
		var d: Vector3 = _grid[col+1][row+1]-MARK
		var low := a.lerp(b,t)
		var high := c.lerp(d,t)
		if z <= high.z or row == 13:
			var diagonal := c.lerp(b,t)
			if z <= diagonal.z:
				return Vector3(x,low.y+(z-low.z)/(c.z-a.z)*(c.y-a.y),z)
			return Vector3(x,diagonal.y+(z-diagonal.z)/(d.z-b.z)*(d.y-b.y),z)
	return Vector3(x,0.,z)


func setup() -> void:
	name="MossAtTheBend"
	var surface := ShaderMaterial.new()
	surface.shader = TURF
	if _bank_mesh:
		mesh = _bank_mesh
		material_override = surface
		return
	_prepare_grid()
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in SLICES+1:
		for iz in 15:
			var p: Vector3 = _grid[ix][iz]
			st.set_uv(Vector2(maxf(0.,MARK.y-p.y),0.))
			st.add_vertex(p)
	for ix in SLICES:
		for iz in 14:
			var n := ix*15+iz
			for corner in [n,n+15,n+1,n+1,n+15,n+16]:
				st.add_index(corner)
	st.generate_normals()
	# Keep the shader's foot uniform on the instance, not on the shared mesh.
	_bank_mesh = st.commit()
	mesh = _bank_mesh
	material_override = surface
