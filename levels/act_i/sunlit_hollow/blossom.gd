extends RefCounted
## Flowering tree on the park bend. Coordinates in metres, relative to the foot.

const CHERRY := preload("res://features/hollow/art/park_cherry.scn")
const FOOT := Vector2(69.0, 7.8)
const STONE_FERN := preload("res://features/hollow/art/oak_bank.scn")
const VERGE := preload("res://features/hollow/art/daisy_verge.scn")
const UPPER := preload("res://features/hollow/art/pitch_crown.scn")
const PATH_BLOSSOMS := preload("res://features/hollow/art/park_bough.scn")

func build(park) -> void:
	var root := CHERRY.instantiate() as Node3D
	root.position = Vector3(FOOT.x, park.height(FOOT.x,FOOT.y), FOOT.y)
	park.add_child(root)
	park.winds.append(root.get_node("FlowersLeavesAndBuds").material_override)
	# The eye-level branch and the distant pink crown belong to one tree.
	for growth in [UPPER, PATH_BLOSSOMS]:
		var bough := growth.instantiate() as Node3D
		root.add_child(bough)
		for limb in bough.get_children():
			var tint := limb.mesh.surface_get_material(0) as ShaderMaterial
			park.winds.append(tint)
	_plant_banks(park)

# Clumps sit below eye level, outside the usable width of the dirt path.
# Two much smaller drifts mark the turn through the open playing-field gate.
func _plant_banks(park:Node3D) -> void:
	var low := Node3D.new()
	low.name="BetweenTheRoots"
	park.add_child(low)
	var materials := {}
	for row in [
		[58.92,6.35,.74,-.15,0],[60.18,6.33,.97,.06,1],[60.95,6.29,.74,-.24,0],
		[62.23,6.28,1.05,.26,0],[63.22,6.47,1.22,-.07,1],[64.39,6.54,.88,.51,0],
		[65.69,6.53,.95,.12,1],[67.3,6.73,1.14,-.13,0],[68.16,6.62,1.39,.41,1],
		[68.71,6.46,.79,-.22,0],[69.58,6.75,1.03,.1,0],[70.13,6.48,.94,-.33,1],
		[71.53,6.37,.72,.47,0],[73.51,6.75,1.25,.57,0],[74.34,6.47,.95,.04,1],
		[13.91,8.1,1.08,.14,1],[18.46,6.47,.93,.23,0],[23.12,6.58,.81,-.34,0],
		[26.36,7.44,1.23,.53,1],[35.72,6.36,.94,.16,0],[49.18,6.38,.87,-.38,0],
		[11.89,3.31,.81,3.01,0],[18.17,3.38,.80,3.25,0],[24.72,3.34,.79,3.51,0],
		[33.12,3.23,.94,3.11,0],[39.86,3.23,.76,3.15,0],[44.13,3.28,.87,2.92,0],
		[50.78,3.33,.72,3.28,0],[56.33,3.29,.93,3.14,0],[59.37,3.24,.78,3.21,0],
		[61.3,3.34,.63,3.24,0],[62.67,3.25,.83,3.16,0],[65.33,3.32,.74,3.19,0],
		[70.37,3.31,.88,3.03,0],[72.65,3.38,.83,2.87,0]]:
		var plant:Node3D = STONE_FERN.instantiate() if row[4] else VERGE.instantiate()
		low.add_child(plant)
		plant.position=Vector3(row[0],park.height(row[0],row[1])-.008,row[1])
		plant.rotation.y = row[3]
		plant.scale=Vector3.ONE*row[2]
		for item in plant.get_children():
			var tint:=item.mesh.surface_get_material(0) as ShaderMaterial
			if not materials.has(tint):
				park.winds.append(tint)
				if tint.get_shader_parameter("part") == 0:
					park.underfoot.append(tint)
				materials[tint] = true
