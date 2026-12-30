extends Node3D
## A carried gatherable. Its origin is near the hands and +Z faces the viewer.
## The caller aligns the root to the actor and controls visibility.

const ART := preload("res://features/hollow/glen/blooms/gather_craft.gd")

var _kind := ""
var _visual: MeshInstance3D
var _bulk := 1.0
var _target := 1.0
var _clock := 0.0


func setup(kind: String, bulk := 1.0) -> void:
	if _visual != null or not ART.valid_kind(kind):
		return
	_kind = kind
	_bulk = clampf(bulk, 0.0, 1.0) if is_finite(bulk) else 1.0
	_target = _bulk
	_visual = MeshInstance3D.new()
	_visual.name = "CarriedGathering"
	_visual.mesh = ART.bundle(kind)
	_visual.material_override = ART.material()
	add_child(_visual)
	_apply()


func present(bulk: float) -> void:
	if is_finite(bulk):
		_target = clampf(bulk, 0.0, 1.0)
		if _visual == null:
			_bulk = _target


func advance(delta: float, _hour := 12.0) -> void:
	if _visual == null or not is_finite(delta) or delta < 0.0:
		return
	_clock = fmod(_clock + delta, 3600.0)
	_bulk = move_toward(_bulk, _target, delta * 3.0)
	_apply()


func grip() -> Transform3D:
	if _visual == null:
		return Transform3D.IDENTITY
	var contact := Vector3(0.0, -0.045, 0.028) if _kind == "leaves" else Vector3(0.0, 0.025, 0.018)
	var at := _visual.transform * contact
	return Transform3D(_visual.basis.orthonormalized(), at)


func palm_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	var spread := 0.065 if _kind == "leaves" else 0.035
	var height := -0.035 if _kind == "leaves" else 0.020
	for side in [-1.0, 1.0]:
		var p := Vector3(spread * side, height, 0.028)
		result.append(_visual.transform * p if _visual != null else p)
	return result


func front_bounds() -> AABB:
	if _visual == null or _visual.mesh == null:
		return AABB()
	# Include the small shader-driven leaf movement in the bound.
	return (_visual.transform * _visual.mesh.get_aabb()).grow(0.008)


func _apply() -> void:
	if _visual == null:
		return
	var size := lerpf(0.34, 1.0, _bulk) if _kind == "leaves" else lerpf(0.65, 1.18, _bulk)
	_visual.scale = Vector3.ONE * size
	_visual.rotation = Vector3(0.005 * sin(_clock * 2.1), 0.0, 0.008 * sin(_clock * 2.8))
