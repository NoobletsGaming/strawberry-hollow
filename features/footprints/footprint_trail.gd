class_name FootprintTrail
extends Node
## The newest footprints on one surface, fading out: up to 16 world-space stamps
## that a surface publishes to its shader (`footprint_stamps.gdshaderinc`).
## A moss press is held, not fading, until the foot that made it lifts.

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
# Which maker foot holds each press: maker instance ID * 2 + side index.
var _holders := PackedInt64Array()
var _count := 0


func _ready() -> void:
	_poses.resize(MAX_STAMPS)
	_styles.resize(MAX_STAMPS)
	_ages.resize(MAX_STAMPS)
	_held.resize(MAX_STAMPS)
	_holders.resize(MAX_STAMPS)
	set_process(false)


## `publish(count, poses, styles)` is called whenever the stamps change.
func setup(publish: Callable) -> void:
	_publish = publish
	_update_receiver()


func stamp(position: Vector3, forward: Vector3, side: StringName, depth: float = 0.0, is_grass: bool = false) -> void:
	_add_stamp(position, forward, side, depth, 1.0 if is_grass else 0.0, 0)


## Hold a moss press under `holder`'s foot until `release_moss(holder)`.
func press_moss(position: Vector3, forward: Vector3, side: StringName, holder: int = 0) -> void:
	release_moss(side, holder)
	_add_stamp(position, forward, side, 0.0, MOSS_STYLE, _holder_key(side, holder))


func release_moss(side: StringName, holder: int = 0) -> void:
	var key := _holder_key(side, holder)
	for i in _count:
		if _held[i] != 0 and _holders[i] == key:
			_held[i] = 0


func clear() -> void:
	_count = 0
	set_process(false)
	_update_receiver()


func _add_stamp(position: Vector3, forward: Vector3, side: StringName, depth: float, surface: float, holder: int) -> void:
	var heading := Vector2(forward.x, forward.z).normalized()
	if heading.is_zero_approx():
		return
	if _count == MAX_STAMPS:
		for i in _count:
			if _held[i] == 0:
				_remove_stamp(i)
				break
	if _count == MAX_STAMPS:
		return
	_poses[_count] = Vector4(position.x, position.z, heading.x, heading.y)
	_styles[_count] = Vector4(1.0, depth, -1.0 if side == &"foot_l" else 1.0, surface)
	_ages[_count] = 0.0
	_held[_count] = int(surface == MOSS_STYLE)
	_holders[_count] = holder
	_count += 1
	set_process(true)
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
		_holders[i - 1] = _holders[i]
	_count -= 1


func _update_receiver() -> void:
	if _publish.is_valid():
		_publish.call(_count, _poses, _styles)


static func _holder_key(side: StringName, holder: int) -> int:
	return holder * 2 + (0 if side == &"foot_l" else 1)
