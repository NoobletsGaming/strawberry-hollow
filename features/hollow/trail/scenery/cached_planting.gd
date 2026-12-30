extends "res://features/hollow/trail/scenery/planting.gd"
## Keep only the two completed beds' bare meshes between visits to the
## Atlas. Each visit still gets its own pigment and borrowed woodland.
const SHELF := &"_hollow_planting_meshes"
var _hedge_state := 0
var _split := 0

func _hedges(source: Node3D, high: bool) -> void:
	_hedge_state = rng.state
	_split = get_child_count()
	super._hedges(source, high)

func _shelf() -> Dictionary:
	var window := get_tree().root
	if not window.has_meta(SHELF):
		window.set_meta(SHELF, {})
		window.tree_exiting.connect(window.remove_meta.bind(SHELF), CONNECT_ONE_SHOT)
	var shelf: Dictionary = window.get_meta(SHELF)
	# A running editor build can reload either the layout or its generator.
	# In a packed game the recipe is constant for this process.
	var recipe: Array[String] = []
	var recipe_script: Script = get_script()
	while recipe_script:
		recipe.append(recipe_script.source_code if recipe_script.has_source_code() else recipe_script.resource_path)
		recipe_script = recipe_script.get_base_script()
	var edge: Script = VERGE
	recipe.append(edge.source_code if edge.has_source_code() else edge.resource_path)
	if shelf.get("recipe") != recipe:
		shelf.clear()
		shelf.recipe = recipe
	return shelf

func plant(source: Node3D, elevation: float, garden: Node = null) -> void:
	if elevation not in [0.02, 2.20]:
		await super.plant(source, elevation, garden)
		return
	var shelf := _shelf()
	var high := elevation > 1.8
	if not shelf.has(high):
		var recipe: Array = shelf.recipe
		await super.plant(source, elevation, garden)
		if _split == 0 or recipe != shelf.recipe:
			return
		var parts := []
		for child in get_children():
			if child is MeshInstance3D:
				parts.append([child.name, child.mesh, child.extra_cull_margin])
		shelf[high] = {"parts": parts, "split": _split, "hedges": _hedge_state,
			"seed": rng.seed, "state": rng.state}
		return
	_place_bed(elevation)
	var bed: Dictionary = shelf[high]
	for i in bed.parts.size() + 1:
		if i == bed.split:
			rng.state = bed.hedges
			super._hedges(source, high)
		if i == bed.parts.size():
			break
		var part: Array = bed.parts[i]
		var item := MeshInstance3D.new()
		item.name = part[0]
		item.mesh = part[1]
		item.extra_cull_margin = part[2]
		item.material_override = pigment
		add_child(item)
	rng.seed = bed.seed
	rng.state = bed.state
