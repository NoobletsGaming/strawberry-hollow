extends Node3D
# World-space distance windows. A sprig collapses as one unit before its batch is hidden.
const BANDS=[Vector2.ZERO,Vector2(1.04,1.64),Vector2(1.48,2.46),Vector2(2.30,3.72)]
var groups=[]
var materials=[]
var active=true
var full=0
var selected=0
var layers=[0,0,0,0]
func configure(path,base_material,host,kind):
	for level in 3:
		var mat=base_material.duplicate()
		mat.shader=base_material.shader
		mat.set_shader_parameter("tier",level)
		if level>0:mat.set_shader_parameter("window_m",BANDS[level])
		materials.append(mat)
	var f=FileAccess.open(path,FileAccess.READ)
	for i in f.get_32():
		var level=f.get_32()
		var n=f.get_32()
		var t=f.get_32()
		var arr=[]
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=f.get_buffer(n*12).to_vector3_array()
		arr[Mesh.ARRAY_TEX_UV]=f.get_buffer(n*8).to_vector2_array()
		arr[Mesh.ARRAY_NORMAL]=f.get_buffer(n*12).to_vector3_array()
		if level:
			arr[Mesh.ARRAY_CUSTOM0]=f.get_buffer(n*16).to_float32_array()
		# Conform ground covers to the playable surface. Offset every
		# vertex of a shoot by its root height to preserve its curvature.
		if kind==1 or kind==4 or (kind==3 and int(path.get_file().get_basename().right(1))>=2):
			var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			if kind==3:
				var tree_id=int(path.get_file().get_basename().right(1))
				for j in n:vertices[j]=host.lean_tree(tree_id,vertices[j])
			elif level==0:
				for j in n:vertices[j].y+=host.soil_y(vertices[j]+host.BASE_PT)
			else:
				var roots:PackedFloat32Array=arr[Mesh.ARRAY_CUSTOM0]
				for j in range(0,n,3):
					var height=host.soil_y(host.BASE_PT+Vector3(roots[4*j],0,roots[4*j+2]))
					for k in range(j,j+3):
						vertices[k].y+=height
						roots[4*k+1]+=height
				arr[Mesh.ARRAY_CUSTOM0]=roots
			arr[Mesh.ARRAY_VERTEX]=vertices
		if kind==4:
			var packed=f.get_buffer(n*16).to_float32_array()
			var colors=PackedColorArray()
			colors.resize(n)
			for j in n:colors[j]=Color(packed[4*j],packed[4*j+1],packed[4*j+2],packed[4*j+3])
			arr[Mesh.ARRAY_COLOR]=colors
		arr[Mesh.ARRAY_INDEX]=f.get_buffer(t*12).to_int32_array()
		var m=ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{},(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) if level>0 else 0)
		var item=MeshInstance3D.new()
		item.mesh=m
		full+=t
		if kind==0:item.layers=512
		item.extra_cull_margin=.06
		if level>0:
			item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		item.material_override=materials[level]
		add_child(item)
		var bounds=m.get_aabb().grow(.064)
		groups.append([item,level,t,bounds.position,bounds.end])
	assert(f.get_position()==f.get_length())
func update_eye(pos):
	var local=to_local(pos)
	for mat in materials:mat.set_shader_parameter("eye_local",local)
	selected=0
	layers.fill(0)
	for record in groups:
		var tier=record[1]
		var enabled=tier==0 or local.distance_squared_to(local.clamp(record[3],record[4]))<BANDS[tier].y*BANDS[tier].y
		if record[0].visible!=enabled:record[0].visible=enabled
		if enabled:
			selected+=record[2]
			layers[tier]+=record[2]
