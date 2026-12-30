extends Node3D
## The tree line belongs to the walk, so it survives a start at the cottage.
## Leave the light on the path, the beds and the open door unchanged.

const SLENDER := preload("res://assets/environment/woodland/life_oak/distant_trunk_b.glb")
const FORK := preload("res://assets/environment/woodland/life_oak/distant_trunk_c.glb")
const BARK := preload("res://assets/environment/woodland/life_oak/textures/T_LifeOakBarkNear_BaseColor.png")

static func timber() -> ShaderMaterial:
	var bark := ShaderMaterial.new()
	bark.shader = preload("res://features/hollow/trail/scenery/hazel.gdshader")
	bark.set_shader_parameter("grooves",BARK)
	return bark

func setup(woodland: Node3D, pigment: ShaderMaterial) -> void:
	var bark := timber()
	# Two loose stands. The nearest fork falls in the right-hand view
	# when carrying moss, with another pair above the bedroom wall.
	var trees: Array[Vector4] = [
			Vector4(33.2,13.5,0.79,1.74), Vector4(48.1,16.4,0.91,4.73),
			Vector4(51.6,28.1,0.83,2.61), Vector4(55.5,39.2,0.66,0.33),
			Vector4(48.2,51.6,0.78,1.35), Vector4(39.0,56.4,0.89,2.15),
			Vector4(23.1,55.2,0.97,4.02)]
	for i in trees.size():
		var mark := trees[i]
		var scene := FORK if i % 2 == 0 else SLENDER
		var tree := scene.instantiate() as Node3D
		tree.transform = Transform3D(Basis(Vector3.UP,mark.w).scaled(Vector3.ONE * mark.z),
			Vector3(mark.x,-0.52,-mark.y))
		for child in tree.find_children("*","MeshInstance3D",true,false):
			var wood := child as MeshInstance3D
			wood.material_override = bark
			wood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tree)

	# Borrow three live meshes. Stagger the fans behind the lower curled
	# leaves to break the ground line without a solid wall of green.
	_layer(woodland,pigment,"DistantSpires",[
		Vector4(27.6,17.9,1.03,1.32),Vector4(38.5,19.8,1.26,4.78),
		Vector4(47.3,24.2,1.13,2.32),Vector4(46.8,38.9,1.23,0.74),
		Vector4(43.3,47.1,0.92,2.16),Vector4(34.7,53.7,1.08,3.62),
		Vector4(24.2,52.7,1.15,0.52)])
	_layer(woodland,pigment,"OuterClover1",[
		Vector4(30.9,19.2,2.46,1.52),Vector4(42.3,22.6,2.14,3.17),
		Vector4(46.8,31.4,2.69,4.12),Vector4(41.2,42.3,2.05,5.69),
		Vector4(38.4,53.2,2.32,2.57),Vector4(20.7,53.8,1.93,4.63)])
	_layer(woodland,pigment,"Fern1",[
		Vector4(35.4,18.9,3.02,4.27),Vector4(42.6,30.2,3.42,2.14),
		Vector4(41.8,46.7,2.95,0.87),Vector4(25.8,56.7,3.38,1.82)])

func _layer(woodland: Node3D, pigment: ShaderMaterial, label: String, marks: Array[Vector4]) -> void:
	var source := woodland.get_node(label) as MultiMeshInstance3D
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = source.multimesh.mesh
	batch.instance_count = marks.size()
	for i in marks.size():
		var site := marks[i]
		# First Clover meshes are one twentieth of their size on this bank.
		var axes := Basis(Vector3.UP,site.w).scaled(Vector3.ONE * (20.0 * site.z))
		batch.set_instance_transform(i,Transform3D(axes,Vector3(site.x,-0.16,-site.y)))
	var leaves := MultiMeshInstance3D.new()
	leaves.name = "Far" + label
	leaves.multimesh = batch
	leaves.material_override = pigment
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaves.extra_cull_margin = 0.48
	add_child(leaves)
