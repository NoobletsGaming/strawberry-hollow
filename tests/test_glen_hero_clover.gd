extends "res://tests/sandboxed_test.gd"
## The Reach clover keeps its silhouette and stays within the batch budget.

const HERO := preload("res://features/hollow/glen/land/hero_clover.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _triangles(mesh: Mesh) -> int:
	var result := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		result += (indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return result

func _run() -> void:
	var root_at := Vector3(72.8, 8.0, -40.9)
	var tint := Color("94a83e").srgb_to_linear()
	var high := SCULPT.new()
	var drops := SCULPT.Surface.new()
	HERO.append(high, drops, root_at, 1.24, 2.1, tint, true)
	_check(high.herbs.count > 0 and high.foliage.count > 0 and drops.count > 0, "hero has stems, leaves and dew")
	var high_leaf := high.foliage.finish(HERO.material())
	var high_stem := high.herbs.finish(HERO.material(true))
	var high_dew := drops.finish(HERO.material(false, true, true))
	var high_count := _triangles(high_leaf) + _triangles(high_stem) + _triangles(high_dew)
	_check(high_count <= 900, "hero is at most 900 triangles")
	var bounds := high_leaf.get_aabb().merge(high_stem.get_aabb()).merge(high_dew.get_aabb())
	_check(bounds.position.is_finite() and bounds.size.is_finite(), "finite bounds")
	_check(bounds.end.y > root_at.y + 1.5 * 1.24, "canopy rises over the curved stem")
	_check(bounds.size.x < 3.0 * 1.24 and bounds.size.z < 3.0 * 1.24, "canopy stays near its root")
	for mesh: Mesh in [high_leaf, high_stem, high_dew]:
		for i in mesh.get_surface_count():
			var verts: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for p: Vector3 in verts:
				_check(p.is_finite(), "finite vertex")
	var low := SCULPT.new()
	var low_drops := SCULPT.Surface.new()
	HERO.append(low, low_drops, root_at, 1.24, 2.1, tint, false)
	_check(low_drops.count == 0, "low form has no dew geometry")
	var low_count := _triangles(low.foliage.finish(HERO.material(false, false))) + \
		_triangles(low.herbs.finish(HERO.material(true, false)))
	_check(low_count < high_count * 0.40, "low form uses under forty percent of hero triangles")
	var mat := HERO.material()
	_check(not mat.get_shader_parameter("stem_mode") and mat.get_shader_parameter("fine_detail"), "leaf material mode")
	_check(float(mat.get_shader_parameter("near_hide")) < float(mat.get_shader_parameter("near_full")), "ordered near fade")
	var batch := SCULPT.new()
	var batch_drops := SCULPT.Surface.new()
	for i in 8:
		HERO.append(batch, batch_drops, root_at + Vector3(float(i) * 3.0, 0, 0), 1.24, float(i), tint, true)
	var parent := Node3D.new()
	root.add_child(parent)
	var group := HERO.mount(parent, batch, batch_drops)
	_check(group.get_child_count() == 3, "one draw per material for eight plants")
	_check(group.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision")
	_check(not group.is_processing() and not group.is_physics_processing(), "no frame processing")
	for node: Node in group.get_children():
		if node is MeshInstance3D:
			_check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no extra shadow pass")
	parent.free()
	print("Hero clover checks ", checks, " with ", failures, " failures. Hero ", high_count, " triangles, low ", low_count)
	quit(1 if failures else 0)
