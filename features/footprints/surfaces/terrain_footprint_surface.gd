class_name TerrainFootprintSurface
extends FootprintSurface
## Footprints on a painted Terrain3D. The paint under a foot picks the print:
## grass slots press shallow prints and throw tufts, dirt slots press deeper
## prints and puff dust, and moss ripples and stays pressed under a loaded foot.
## Other paint takes no print. Add it as a child of the `Terrain3D`, or set
## `terrain`, before the level's session starts:
##
##     var prints := TerrainFootprintSurface.new()
##     prints.grass_slots = [0, 4]
##     prints.dirt_slots = [1, 2]
##     prints.moss_slot = 3
##     terrain.add_child(prints)
##
## Prints and moss need the terrain material to include
## `footprint_stamps.gdshaderinc` (and the moss ripple uniforms); with
## `impressions` off a step only throws its tufts or dust.

const DIRT_PUFF := preload("res://features/footprints/footstep_dirt_puff.tscn")
const GRASS_TUFTS := preload("res://features/footprints/footstep_grass_tufts.tscn")
const MOSS_RIPPLE_CAPACITY := 4
const MOSS_RIPPLE_DURATION := 0.4
## Below this much moss paint a foot leaves no moss press or ripple.
const MOSS_MIN_WEIGHT := 0.04

## The terrain; the parent when left empty.
@export var terrain: Terrain3D
## Paint slots that take grass prints.
@export var grass_slots: PackedInt32Array = PackedInt32Array()
## Paint slots that take dirt prints.
@export var dirt_slots: PackedInt32Array = PackedInt32Array()
## The moss paint slot, or -1 for none.
@export var moss_slot := -1
@export var grass_depth := 0.022
@export var dirt_depth := 0.030
## Publish prints and moss to the terrain shader. Off: effects only.
@export var impressions := true
## Throw tufts and dust; off when headless.
@export var particles := true

var _trail: FootprintTrail
var _ripple_count: int = 0
var _ripple_events: PackedVector4Array = PackedVector4Array([
	Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
])
var _moss_buffer: SubViewport
var _moss_was_drawn := false


func _ready() -> void:
	if terrain == null:
		terrain = get_parent() as Terrain3D
	if DisplayServer.get_name() == "headless":
		particles = false
	if terrain != null and impressions:
		# Terrain3D 1.1 redraws this buffer only when its clipmap target moves.
		_moss_buffer = terrain.get_node_or_null("DBufferViewport") as SubViewport
		_trail = FootprintTrail.new()
		_trail.name = "FootprintTrail"
		add_child(_trail)
		_trail.setup(_apply_footprints)
		_publish_moss_ripples()
	set_process(false)


func takes(support_rid: RID) -> bool:
	return terrain != null and terrain.collision != null and support_rid == terrain.collision.get_rid()


func step(maker: FootprintMaker, side: StringName, position: Vector3, normal: Vector3, forward: Vector3) -> void:
	var paint := terrain.data.get_texture_id(position)
	if not paint.is_finite():
		return
	if _trail != null:
		var moss_strength := _moss_weight(paint)
		if moss_strength > MOSS_MIN_WEIGHT:
			_add_moss_ripple(position, moss_strength)
			_press_moss(maker, side, position, forward)
	var slot := int(paint.y if paint.z >= 0.5 else paint.x)
	var grass := grass_slots.has(slot)
	if not grass and not dirt_slots.has(slot):
		return
	if _trail != null:
		_trail.stamp(position, forward, side, (grass_depth if grass else dirt_depth) * maker.depth_scale, grass)
	if particles:
		var burst := (GRASS_TUFTS if grass else DIRT_PUFF).instantiate() as Node3D
		var basis := Basis(normal.cross(-forward), normal, -forward)
		# A surface is a plain Node, so the burst's transform is in world space.
		burst.transform = Transform3D(basis, position + normal * 0.025)
		add_child(burst)


func hold(maker: FootprintMaker, side: StringName, position: Vector3, forward: Vector3) -> bool:
	if _trail == null or terrain.tessellation_level == 0:
		return false
	if _moss_weight(terrain.data.get_texture_id(position)) <= MOSS_MIN_WEIGHT:
		return false
	_press_moss(maker, side, position, forward)
	return true


func release(maker: FootprintMaker, side: StringName) -> void:
	if _trail != null:
		_trail.release_moss(side, maker.get_instance_id())


func clear() -> void:
	if _trail != null:
		_ripple_count = 0
		_ripple_events.fill(Vector4.ZERO)
		_publish_moss_ripples()
		_trail.clear()
	set_process(false)
	for child in get_children():
		if child is GPUParticles3D:
			child.hide()
			child.queue_free()


func _process(delta: float) -> void:
	if _ripple_count <= 0:
		return
	var write_index := 0
	for read_index in _ripple_count:
		var event := _ripple_events[read_index]
		event.z += delta
		if event.z >= MOSS_RIPPLE_DURATION:
			continue
		_ripple_events[write_index] = event
		write_index += 1
	for index in range(write_index, MOSS_RIPPLE_CAPACITY):
		_ripple_events[index] = Vector4.ZERO
	_ripple_count = write_index
	if _ripple_count == 0:
		set_process(false)
	_publish_moss_ripples()


func _press_moss(maker: FootprintMaker, side: StringName, position: Vector3, forward: Vector3) -> void:
	maker.set_held(side, position)
	_trail.press_moss(position, forward, side, maker.get_instance_id())
	if terrain.tessellation_level == 0:
		# A flat terrain cannot show a held press: let it fade like a print.
		_trail.release_moss(side, maker.get_instance_id())


func _add_moss_ripple(position: Vector3, strength: float) -> void:
	if _ripple_count == MOSS_RIPPLE_CAPACITY:
		for index in range(1, MOSS_RIPPLE_CAPACITY):
			_ripple_events[index - 1] = _ripple_events[index]
		_ripple_count = MOSS_RIPPLE_CAPACITY - 1
	_ripple_events[_ripple_count] = Vector4(position.x, position.z, 0.0, clampf(strength, 0.0, 1.0))
	_ripple_count += 1
	set_process(true)
	_publish_moss_ripples()


func _publish_moss_ripples() -> void:
	if terrain == null or terrain.material == null:
		return
	var material_rid := terrain.material.get_material_rid()
	if not material_rid.is_valid():
		return
	RenderingServer.material_set_param(material_rid, &"moss_ripple_count", _ripple_count)
	RenderingServer.material_set_param(material_rid, &"moss_ripple_events", _ripple_events)


func _moss_weight(paint: Vector3) -> float:
	if not paint.is_finite() or moss_slot < 0:
		return 0.0
	return (1.0 - paint.z if int(paint.x) == moss_slot else 0.0) \
		+ (paint.z if int(paint.y) == moss_slot else 0.0)


func _apply_footprints(count: int, poses: PackedVector4Array, styles: PackedVector4Array) -> void:
	_publish_footprints(terrain.material.get_material_rid(), count, poses, styles)
	if _moss_buffer == null or terrain.tessellation_level == 0:
		return
	var moss_visible := false
	for i in count:
		if styles[i].w == FootprintTrail.MOSS_STYLE:
			moss_visible = true
			break
	if moss_visible or _moss_was_drawn:
		_publish_footprints(terrain.material.get_buffer_material_rid(), count, poses, styles)
		_moss_buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
	_moss_was_drawn = moss_visible


func _publish_footprints(material_rid: RID, count: int, poses: PackedVector4Array, styles: PackedVector4Array) -> void:
	if not material_rid.is_valid():
		return
	RenderingServer.material_set_param(material_rid, &"footprint_count", count)
	if count > 0:
		RenderingServer.material_set_param(material_rid, &"footprint_pose", poses)
		RenderingServer.material_set_param(material_rid, &"footprint_style", styles)
