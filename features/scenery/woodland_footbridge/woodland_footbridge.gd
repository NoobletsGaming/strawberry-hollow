@tool
extends StaticBody3D

@export_range(4.0, 30.0, 0.1, "or_greater") var span_m := 15.3:
	set(value):
		span_m = maxf(4.0, value)
		_rebuild_bridge()

@export_range(1.6, 4.5, 0.05, "or_greater") var width_m := 2.35:
	set(value):
		width_m = maxf(1.6, value)
		_rebuild_bridge()

const VISUALS_NAME := "BridgeVisuals"
const DECK_THICKNESS := 0.12
const RAIL_HEIGHT := 0.84
const POST_WIDTH := 0.12
const PLANK_PITCH := 0.48
const PLANK_GAP := 0.012
const END_SETBACK := 0.16
const POST_PITCH := 1.65

var _rebuilding := false


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	_rebuild_bridge()


func _rebuild_bridge() -> void:
	if _rebuilding or not is_inside_tree():
		return
	_rebuilding = true
	var old_visuals := get_node_or_null(VISUALS_NAME)
	if old_visuals:
		remove_child(old_visuals)
		old_visuals.free()

	var visuals := Node3D.new()
	visuals.name = VISUALS_NAME
	add_child(visuals)
	_add_deck(visuals)
	_add_rails(visuals)
	_update_collision()
	_rebuilding = false


func _update_collision() -> void:
	var collision := get_node_or_null("DeckCollision") as CollisionShape3D
	if collision == null:
		collision = CollisionShape3D.new()
		collision.name = "DeckCollision"
		add_child(collision)
	collision.position = Vector3(0.0, -DECK_THICKNESS * 0.5, 0.0)
	var box := BoxShape3D.new()
	box.size = Vector3(span_m, DECK_THICKNESS, width_m)
	collision.shape = box


func _add_deck(parent: Node3D) -> void:
	var plank_count := maxi(2, ceili(span_m / PLANK_PITCH))
	var plank_length := span_m / float(plank_count) - PLANK_GAP
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(plank_length, DECK_THICKNESS, width_m)
	plank_mesh.material = _make_timber_material(Color(0.48, 0.29, 0.16))
	var planks := _make_multimesh("DeckPlanks", plank_mesh, plank_count, parent)
	for index in plank_count:
		var x := -span_m * 0.5 + (float(index) + 0.5) * span_m / float(plank_count)
		planks.multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x, -DECK_THICKNESS * 0.5, 0.0)))


func _add_rails(parent: Node3D) -> void:
	var rail_material := _make_timber_material(Color(0.36, 0.205, 0.115))
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(span_m - END_SETBACK, 0.12, 0.11)
	rail_mesh.material = rail_material
	var rails := _make_multimesh("SideRails", rail_mesh, 2, parent)
	var rail_z := width_m * 0.5 - 0.13
	for side in 2:
		var z := -rail_z if side == 0 else rail_z
		rails.multimesh.set_instance_transform(side, Transform3D(Basis.IDENTITY, Vector3(0.0, RAIL_HEIGHT, z)))

	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(POST_WIDTH, RAIL_HEIGHT + 0.08, POST_WIDTH)
	post_mesh.material = rail_material
	var post_intervals := maxi(2, ceili((span_m - 2.0 * END_SETBACK) / POST_PITCH))
	var post_count := (post_intervals + 1) * 2
	var posts := _make_multimesh("RailPosts", post_mesh, post_count, parent)
	var post_index := 0
	for along in post_intervals + 1:
		var t := float(along) / float(post_intervals)
		var x := lerpf(-span_m * 0.5 + END_SETBACK, span_m * 0.5 - END_SETBACK, t)
		for side in 2:
			var z := -rail_z if side == 0 else rail_z
			posts.multimesh.set_instance_transform(post_index, Transform3D(
				Basis.IDENTITY, Vector3(x, (RAIL_HEIGHT + 0.08) * 0.5, z)))
			post_index += 1


func _make_multimesh(node_name: String, mesh: Mesh, count: int, parent: Node3D) -> MultiMeshInstance3D:
	var multi_mesh := MultiMesh.new()
	multi_mesh.transform_format = MultiMesh.TRANSFORM_3D
	multi_mesh.mesh = mesh
	multi_mesh.instance_count = count
	var instance_node := MultiMeshInstance3D.new()
	instance_node.name = node_name
	instance_node.multimesh = multi_mesh
	instance_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance_node)
	return instance_node


func _make_timber_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.86
	return material
