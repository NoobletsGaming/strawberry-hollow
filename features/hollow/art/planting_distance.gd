extends RefCounted
## Render the same planted transforms in small beds. A single MultiMesh
## spanning the pitch and the woods otherwise submits thousands of blossoms
## whenever a corner of the field (or its shadow) enters the view.
##
## The first bed keeps the existing node and material. All other beds are
## siblings, so the opening's clearance pass can still inspect every plant.
## Only immutable, all-visible, transform-only batches may be partitioned.
static func beds(patch: MultiMeshInstance3D, width: float, distance: float, shadows := true) -> void:
	var source := patch.multimesh
	if not source or not source.mesh or source.instance_count == 0 \
			or source.visible_instance_count >= 0 or source.use_colors or source.use_custom_data \
			or source.transform_format != MultiMesh.TRANSFORM_3D:
		return
	var groups := {}
	var center := source.mesh.get_aabb().get_center()
	for i in source.instance_count:
		var pose := source.get_instance_transform(i)
		var point := pose * center
		var cell := Vector2i(floori(point.x/width),floori(point.z/width))
		if not groups.has(cell):
			groups[cell] = []
		groups[cell].append(pose)
	if not shadows:
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var first := true
	for poses: Array in groups.values():
		var bed := patch
		if not first:
			bed = MultiMeshInstance3D.new()
			bed.transform = patch.transform
			bed.layers = patch.layers
			bed.material_override = patch.material_override
			bed.material_overlay = patch.material_overlay
			bed.extra_cull_margin = patch.extra_cull_margin
			bed.cast_shadow = patch.cast_shadow
			bed.visible = patch.visible
			patch.get_parent().add_child(bed)
		first = false
		if groups.size() > 1:
			var sub := MultiMesh.new()
			sub.transform_format = MultiMesh.TRANSFORM_3D
			sub.mesh = source.mesh
			sub.instance_count = poses.size()
			for j in poses.size():
				sub.set_instance_transform(j,poses[j])
			bed.multimesh = sub
		reach(bed,distance)

static func reach(item: GeometryInstance3D, distance: float) -> void:
	item.visibility_range_end = distance
	item.visibility_range_end_margin = minf(1.8,distance * .08)

static func woodland(wood: Node3D) -> void:
	# Preserve the crowns and trunks on the skyline. Limit only the
	# detailed underplanting, runway grass and numerous individual leaves.
	# The independent three-tier plant selector owns its own moving batches.
	for child in wood.get_children():
		var patch := child as MultiMeshInstance3D
		if not patch or not patch.multimesh or not patch.multimesh.mesh:
			continue
		var source := patch.multimesh
		if source.visible_instance_count >= 0 or patch.visibility_range_end > 0.0:
			continue
		var extent := patch.get_aabb().size
		var span := maxf(extent.x,extent.z)
		if str(patch.name).begins_with("WoodlandBlooms"):
			beds(patch,10.0,23.0,false)
		elif extent.y < 1.5 and span > 26.0 and source.instance_count > 250:
			beds(patch,10.0,19.5,false)
		elif span < 34.0 and extent.y < 3.5:
			reach(patch,24.0+span*.43)
		elif span < 34.0 and source.instance_count > 45:
			reach(patch,55.0+span*.4)
	for leaf in wood.foliage.get_children():
		if not leaf is MultiMeshInstance3D:
			continue
		var label := str(leaf.name)
		var distance := 25.5 if label.begins_with("Shrub") or label.begins_with("Berry") else 20.0
		reach(leaf,distance)

static func floor_plants(wood: Node3D) -> void:
	# This study uses real metres under a twenty-fold parent. Every cell is
	# a sibling so trail and Glen clearance still see the planted transforms.
	var unit := wood.global_basis.x.length()
	for child in wood.get_children():
		var patch := child as MultiMeshInstance3D
		if not patch:
			continue
		var label := str(child.name)
		if label.begins_with("Pincushion") or label.begins_with("Sedge"):
			beds(patch,.45,unit*.82,false)
		elif label.begins_with("Sprigs") or label.begins_with("Grit"):
			# Seedlings and grit form a ribbon beneath the landing. In the
			# old batch a view across the whole valley drew every tiny blade.
			beds(patch,.5,unit*.95,false)
		elif label.begins_with("Riverstone"):
			beds(patch,.64,unit*1.34)
		elif label.begins_with("WoodSorrel"):
			beds(patch,.66,unit*1.78)
		elif label.begins_with("Fern"):
			beds(patch,1.0,unit*2.64)
		elif label.begins_with("OuterClover") or label.begins_with("Woodrush"):
			# The tall clover and reeds belong on the skyline even from
			# far away. Give the renderer local bounds with no range cut.
			beds(patch,1.05,0.0)
