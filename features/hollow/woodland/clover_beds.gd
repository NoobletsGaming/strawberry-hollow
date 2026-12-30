extends RefCounted
## The shape of each authored clover is eight floating-point vectors. Share
## a single sampling grid per tier and send the bends and three leaf records
## to the same material that animates the CPU meshes in the botany study.
## Plants near the climb also get their original CPU collision envelope.

const SURFACE := preload("res://features/hollow/woodland/clover_surface.gd")
const VERTEX := "res://features/hollow/woodland/leaf_record.gdshaderinc"
const CENTRE := Vector3(115.,0.,-2.)
const COLUMNS := 64
const PIXELS := 8
const STRIDE := PIXELS*4
var material := ShaderMaterial.new()
var field := PackedFloat32Array()
var groups := {}
var tiers := []
var proxy
var plants := 0

func prepare(source: ShaderMaterial) -> void:
	var shader := Shader.new()
	var original := source.shader.code
	var a := original.find("varying vec3 pos;")
	var b := original.find("void fragment()",a)
	assert(a>=0 and b>a)
	shader.code = original.left(a)+FileAccess.get_file_as_string(VERTEX)+"\n"+original.substr(b)
	material.shader = shader
	for lod in 3:
		var grid := SURFACE.Tier.new(lod)
		tiers.append(_grid(grid))
		if lod==2:
			proxy=grid

func _grid(grid: SURFACE.Tier) -> ArrayMesh:
	# Stalk ring vectors and an unfolded heart. The heart retains the
	# study's exact outline and sampling density at every tier.
	var points := PackedVector3Array()
	var coords := PackedVector2Array()
	var pigment := PackedColorArray()
	for i in grid.steps+1:
		for j in grid.sides:
			var ring := Vector3(grid.ring_cos[j],float(i)/grid.steps,grid.ring_sin[j])
			points.append(ring)
			coords.append(Vector2.ZERO)
			pigment.append(grid.green)
	for k in 3:
		var g := grid.leaf
		for i in range(0,g.size(),8):
			points.append(Vector3(g[i],g[i+1],g[i+3]-g[i+5]))
			coords.append(Vector2(k+1,g[i+2]))
			pigment.append(Color(1.-g[i+6],1.,1.,1.))
	grid.cover(1)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_TEX_UV]=grid.uv
	arrays[Mesh.ARRAY_COLOR]=pigment
	arrays[Mesh.ARRAY_TEX_UV2]=coords
	arrays[Mesh.ARRAY_INDEX]=grid.indices(1)
	var builder:=SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.create_from_arrays(arrays)
	builder.generate_normals()
	var mesh := builder.commit()
	mesh.custom_aabb=AABB(Vector3(-.39,-.22,-.39),Vector3(.78,.82,.78))
	return mesh

func add(records: Array, foliage: Node3D) -> void:
	if records.is_empty():
		return
	var centre := Vector3.ZERO
	var close := false
	for record: Array in records:
		var root: Vector3=record[0]
		centre+=root
		if root.distance_squared_to(CENTRE)<49.0: close=true
	centre/=records.size()
	var cell:=Vector2i(floori(centre.x/7.0),floori(centre.z/7.0))
	if not groups.has(cell):
		groups[cell]=[[],[]]
	var target: Array=groups[cell]
	var contact := SURFACE.new(proxy,records.size()) if close else null
	for row: Array in records:
		if contact: contact.add(row)
		var root: Vector3 = row[0]
		var axis: Vector3 = row[1]-root
		var angle: float = row[3]
		var bend := Vector3(0.82,0,0.48).rotated(Vector3.UP,.82*sin(angle))*(.036+.012*cos(angle))
		var values:=PackedFloat32Array([axis.x,axis.y,axis.z,row[2],bend.x,bend.y,bend.z,0.])
		for leaf: Array in row[4]:
			var direction: Vector3 = leaf[0]
			var colour: Color = leaf[1]
			values.append_array(PackedFloat32Array([direction.x,direction.y,direction.z,leaf[2],
				colour.r,colour.g,colour.b,1.]))
		assert(values.size()==STRIDE)
		field.append_array(values)
		target[0].append(Transform3D(Basis.IDENTITY,root))
		# Store a small column and row separately for half-float renderers.
		target[1].append(Color(plants%COLUMNS,plants/COLUMNS,0,0))
		plants+=1
	if contact:
		foliage.probes.append([contact.finish(),Transform3D.IDENTITY])

func finish(foliage: Node3D) -> void:
	if plants==0:
		return
	var rows := ceili(float(plants)/COLUMNS)
	field.resize(COLUMNS*STRIDE*rows)
	var lookup := Image.create_from_data(COLUMNS*PIXELS,rows,false,Image.FORMAT_RGBAF,field.to_byte_array())
	material.set_shader_parameter(&"leaf_data",ImageTexture.create_from_image(lookup))
	for batch: Array in groups.values():
		foliage.add_set(0,tiers,material,batch[0],.165,1,batch[1])
	field.clear()
	groups.clear()
