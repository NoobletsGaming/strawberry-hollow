class_name ShPlacementTransform
extends RefCounted

## Shared transform helpers for world placement tools. Values are Godot-native
## transforms and never include a game catalog or scene path.

static func snap_position(position: Vector3, step: Vector3,
		origin: Vector3 = Vector3.ZERO) -> Vector3:
	return Vector3(
		_snap_component(position.x, step.x, origin.x),
		_snap_component(position.y, step.y, origin.y),
		_snap_component(position.z, step.z, origin.z)
	)


static func rotate_y(rotation: Quaternion, degrees: float) -> Quaternion:
	if not is_finite(degrees) or not _quaternion_is_valid(rotation):
		return rotation.normalized() if _quaternion_is_valid(rotation) else Quaternion.IDENTITY
	var yaw := Quaternion(Vector3.UP, deg_to_rad(degrees))
	return (yaw * rotation.normalized()).normalized()


static func scale_from_original(original: Vector3, percent: float,
		minimum_percent: float = 1.0, maximum_percent: float = 10000.0) -> Vector3:
	if not original.is_finite() or not is_finite(percent) \
			or not is_finite(minimum_percent) or not is_finite(maximum_percent) \
			or minimum_percent <= 0.0 or maximum_percent < minimum_percent:
		return Vector3.ZERO
	var factor := clampf(percent, minimum_percent, maximum_percent) * 0.01
	return original * factor


static func translate_group(transforms: Array[Transform3D], offset: Vector3) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if not offset.is_finite():
		return transforms.duplicate()
	for value: Transform3D in transforms:
		var next := value
		next.origin += offset
		result.append(next)
	return result


static func align_group(transforms: Array[Transform3D], axis: int,
		mode: StringName = &"first") -> Array[Transform3D]:
	var result := transforms.duplicate()
	if result.size() < 2 or axis < 0 or axis > 2:
		return result
	var target := _axis_value(result[0].origin, axis)
	match mode:
		&"last":
			target = _axis_value(result[-1].origin, axis)
		&"min":
			target = INF
			for value: Transform3D in result:
				target = minf(target, _axis_value(value.origin, axis))
		&"max":
			target = -INF
			for value: Transform3D in result:
				target = maxf(target, _axis_value(value.origin, axis))
		&"center":
			var minimum := INF
			var maximum := -INF
			for value: Transform3D in result:
				var coordinate := _axis_value(value.origin, axis)
				minimum = minf(minimum, coordinate)
				maximum = maxf(maximum, coordinate)
			target = (minimum + maximum) * 0.5
	for index in result.size():
		var next: Transform3D = result[index]
		next.origin = _with_axis(next.origin, axis, target)
		result[index] = next
	return result


static func space_group(transforms: Array[Transform3D], axis: int) -> Array[Transform3D]:
	var result := transforms.duplicate()
	if result.size() < 3 or axis < 0 or axis > 2:
		return result
	var ordered: Array[int] = []
	for index in result.size():
		ordered.append(index)
	ordered.sort_custom(func(left: int, right: int) -> bool:
			return _axis_value(result[left].origin, axis) < _axis_value(result[right].origin, axis)
	)
	var start := _axis_value(result[ordered[0]].origin, axis)
	var finish := _axis_value(result[ordered[-1]].origin, axis)
	for rank in range(1, ordered.size() - 1):
		var index := ordered[rank]
		var next: Transform3D = result[index]
		var fraction := float(rank) / float(ordered.size() - 1)
		next.origin = _with_axis(next.origin, axis, lerpf(start, finish, fraction))
		result[index] = next
	return result


static func _snap_component(value: float, step: float, origin: float) -> float:
	if not is_finite(value) or not is_finite(step) or not is_finite(origin) or step <= 0.0:
		return value
	return origin + roundf((value - origin) / step) * step


static func _axis_value(value: Vector3, axis: int) -> float:
	return value.x if axis == 0 else value.y if axis == 1 else value.z


static func _with_axis(value: Vector3, axis: int, coordinate: float) -> Vector3:
	if axis == 0:
		value.x = coordinate
	elif axis == 1:
		value.y = coordinate
	else:
		value.z = coordinate
	return value


static func _quaternion_is_valid(value: Quaternion) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z) \
		and is_finite(value.w) and not is_zero_approx(value.length_squared())
