extends Node

const MAX_STAMPS := 16 # Must match footprint_stamps.gdshaderinc.
const HOLD_TIME := 0.35
const LIFETIME := 2.0
const MOSS_LIFETIME := 2.6
const MOSS_STYLE := 2.0

var _publish: Callable
var _poses := PackedVector4Array()
var _styles := PackedVector4Array()
var _ages := PackedFloat32Array()
var _held := PackedByteArray()
var _count := 0


func _ready() -> void:
	_poses.resize(MAX_STAMPS)
	_styles.resize(MAX_STAMPS)
	_ages.resize(MAX_STAMPS)
	_held.resize(MAX_STAMPS)
	set_process(false)


func setup(publish: Callable) -> void:
	_publish = publish
	_update_receiver()


func stamp(position: Vector3, forward: Vector3, side: StringName, depth: float = 0.0, is_grass: bool = false) -> void:
	_add_stamp(position, forward, side, depth, 1.0 if is_grass else 0.0)


func press_moss(position: Vector3, forward: Vector3, side: StringName) -> void:
	release_moss(side)
	_add_stamp(position, forward, side, 0.0, MOSS_STYLE)


func release_moss(side: StringName) -> void:
	var side_sign := -1.0 if side == &"foot_l" else 1.0
	for i in _count:
		if _held[i] != 0 and _styles[i].z == side_sign:
			_held[i] = 0


func _add_stamp(position: Vector3, forward: Vector3, side: StringName, depth: float, surface: float) -> void:
	var heading := Vector2(forward.x, forward.z).normalized()
	if heading.is_zero_approx():
		return
	if _count == MAX_STAMPS:
		for i in _count:
			if _held[i] == 0:
				_remove_stamp(i)
				break
	_poses[_count] = Vector4(position.x, position.z, heading.x, heading.y)
	_styles[_count] = Vector4(1.0, depth, -1.0 if side == &"foot_l" else 1.0, surface)
	_ages[_count] = 0.0
	_held[_count] = int(surface == MOSS_STYLE)
	_count += 1
	set_process(true)
	_update_receiver()


func clear() -> void:
	_count = 0
	set_process(false)
	_update_receiver()


func _process(delta: float) -> void:
	var changed := false
	for i in range(_count - 1, -1, -1):
		if _held[i] != 0:
			continue
		_ages[i] += delta
		var style := _styles[i]
		var lifetime := MOSS_LIFETIME if style.w == MOSS_STYLE else LIFETIME
		if _ages[i] >= lifetime:
			_remove_stamp(i)
			changed = true
			continue
		var opacity := 1.0 - smoothstep(HOLD_TIME, lifetime, _ages[i])
		if style.x != opacity:
			style.x = opacity
			_styles[i] = style
			changed = true
	if changed:
		_update_receiver()
	set_process(_count > 0)


func _remove_stamp(index: int) -> void:
	for i in range(index + 1, _count):
		_poses[i - 1] = _poses[i]
		_styles[i - 1] = _styles[i]
		_ages[i - 1] = _ages[i]
		_held[i - 1] = _held[i]
	_count -= 1


func _update_receiver() -> void:
	if _publish.is_valid():
		_publish.call(_count, _poses, _styles)
