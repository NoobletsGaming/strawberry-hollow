class_name BuildLayout
extends RefCounted

## The arrangement as plain data: what exists, what it rests on, and where on
## that support. Scene nodes only display this. Also owns the placement rules, so
## a preview and a commit always get the same answer.
##
## A placement is {id, def, owner, surface, at, yaw}. `owner` is the supporting
## item's id, or LEVEL. `at` and `yaw` are in the support surface's own axes.
## `id` 0 means an item that does not exist yet.

signal changed

const LEVEL := 0
## Faces closer than this are touching, not overlapping.
const TOLERANCE := 0.002
## Furniture this close to a wall or the fence slides up against it.
const EDGE_CATCH := 0.13
const SAVE_VERSION := 1
const HISTORY_LIMIT := 200
const HOLDS_THINGS := "Move the items off this surface first"

var revision := 0

var _defs: Dictionary[StringName, BuildItemDef] = {}
var _items: Dictionary[int, Dictionary] = {}
var _level_surfaces: Dictionary[StringName, BuildSurfaceDef] = {}
var _obstacles: Array[Dictionary] = []
var _protected: Array[Dictionary] = []
var _next_id := 1
## Where Chibi waits, which nothing may be put on top of. Null when unknown.
var _visitor: Variant = null
## Each entry is one confirmed edit of one item: {id, before, after}, where an
## empty record means the item did not exist. Contents follow their support, so
## moving a loaded desk is still one entry.
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []


func add_def(def: BuildItemDef) -> void:
	_defs[def.id] = def


func def(def_id: StringName) -> BuildItemDef:
	return _defs.get(def_id)


## A floor or lawn. Its area and height are in world coordinates.
func add_level_surface(surface: BuildSurfaceDef) -> void:
	_level_surfaces[surface.id] = surface


## Fixed scenery that placed things may not enter.
func add_obstacle(label: String, centre: Vector2, size: Vector2, height: float, yaw := 0.0, bottom := 0.0) -> void:
	_obstacles.append({"label": label, "box": _box(centre, size, yaw, bottom, bottom + height)})


## Floor space that must stay walkable.
func add_protected(area: Rect2, reason: String) -> void:
	_protected.append({"box": _box(area.get_center(), area.size, 0.0, 0.0, 0.0), "reason": reason})


## Keep Chibi's standing spot free while arranging. Pass null to release it.
func set_visitor(position: Variant) -> void:
	_visitor = null
	if position != null:
		_visitor = _box(Vector2(position.x, position.z), Vector2(0.45, 0.45), 0.0, 0.0, 1.0)


func ids() -> Array[int]:
	var result: Array[int] = []
	result.assign(_items.keys())
	return result


func item(id: int) -> Dictionary:
	return (_items.get(id, {}) as Dictionary).duplicate()


## The item and everything resting on it, supports before what they hold.
func subtree(id: int) -> Array[int]:
	var result: Array[int] = [id]
	var index := 0
	while index < result.size():
		for other: int in _items:
			if _items[other].owner == result[index]:
				result.append(other)
		index += 1
	return result


func surface(owner: int, surface_id: StringName) -> BuildSurfaceDef:
	if owner == LEVEL:
		return _level_surfaces.get(surface_id)
	for candidate in def(_items[owner].def).surfaces:
		if candidate.id == surface_id:
			return candidate
	return null


## World transform of a support surface's frame. `moved` supplies trial poses.
func surface_frame(owner: int, surface_id: StringName, moved: Dictionary = {}) -> Transform3D:
	var base := Transform3D.IDENTITY
	if owner != LEVEL:
		base = moved[owner] if moved.has(owner) else world_of(owner)
	return base * Transform3D(Basis.IDENTITY, Vector3(0.0, surface(owner, surface_id).height, 0.0))


func world_of(id: int) -> Transform3D:
	return _pose(_items[id])


func _pose(placement: Dictionary, moved: Dictionary = {}) -> Transform3D:
	var at: Vector2 = placement.at
	return surface_frame(placement.owner, placement.surface, moved) \
			* Transform3D(Basis(Vector3.UP, placement.yaw), Vector3(at.x, 0.0, at.y))


## Where the item and everything on it would be if `placement` were committed.
## A new item appears under id 0.
func trial_poses(placement: Dictionary) -> Dictionary:
	var poses := {placement.id: _pose(placement)}
	if placement.id != 0:
		for child in subtree(placement.id).slice(1):
			poses[child] = _pose(_items[child], poses)
	return poses


## An empty string means the placement is allowed. Otherwise one reason, chosen
## in a stable order: support, protected route, edge, self-support, overlap.
func check(placement: Dictionary) -> String:
	if placement.is_empty():
		return "Point at a place to put it"
	var item_def := def(placement.def)
	var moving: Array[int] = []
	if placement.id != 0:
		moving = subtree(placement.id)
	if placement.owner != LEVEL and placement.owner in moving:
		return "It can't rest on itself"
	var support := surface(placement.owner, placement.surface)
	if not support.kind in item_def.fits_on:
		return "The %s doesn't go on the %s" % [item_def.noun, support.label]

	var poses := trial_poses(placement)
	var boxes := {}
	for id: int in poses:
		var each := item_def if id == placement.id else def(_items[id].def)
		boxes[id] = _solid(each, poses[id])
	for zone in _protected:
		for id: int in boxes:
			if _footprints_overlap(boxes[id], zone.box):
				return zone.reason

	# On furniture the base must be supported; on the floor the whole thing must
	# clear the walls, handles and all.
	var contact := Vector2(item_def.size.x, item_def.size.z)
	if placement.owner != LEVEL and item_def.base != Vector2.ZERO:
		contact = item_def.base
	var local := _box(placement.at, contact, placement.yaw, 0.0, 0.0)
	for corner in _corners(local):
		if not _supports(support, corner):
			return "Keep the whole %s on the %s" % [item_def.noun, support.label]

	var supports: Array[int] = []
	var below: int = placement.owner
	while below != LEVEL:
		supports.append(below)
		below = _items[below].owner
	for id: int in boxes:
		if _visitor != null and _solids_overlap(boxes[id], _visitor):
			return "Chibi is standing there"
		for obstacle in _obstacles:
			if _solids_overlap(boxes[id], obstacle.box):
				return "The %s is in the way" % obstacle.label
		for other: int in _items:
			if other in moving or other in supports:
				continue
			var other_def := def(_items[other].def)
			if _solids_overlap(boxes[id], _solid(other_def, world_of(other))):
				return "The %s is in the way" % other_def.noun
	return ""


## Accept a placement. Returns the item's id, or 0 with nothing changed.
func commit(placement: Dictionary) -> int:
	if not check(placement).is_empty():
		return 0
	var record := placement.duplicate()
	var before := {}
	if record.id == 0:
		record.id = _next_id
		_next_id += 1
	else:
		before = item(record.id)
		if _same_place(before, record):
			return record.id
	_record(record.id, before, record)
	return record.id


## Take an item away. Returns why not, or an empty string once it is gone.
func remove(id: int) -> String:
	if subtree(id).size() > 1:
		return HOLDS_THINGS
	_record(id, item(id), {})
	return ""


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## Reverse the last edit. Returns the item concerned, or 0 if there was none.
func undo() -> int:
	if _undo.is_empty():
		return 0
	var edit: Dictionary = _undo.pop_back()
	_redo.append(edit)
	_apply(edit.id, edit.before)
	return edit.id


func redo() -> int:
	if _redo.is_empty():
		return 0
	var edit: Dictionary = _redo.pop_back()
	_undo.append(edit)
	_apply(edit.id, edit.after)
	return edit.id


## Forget history, for example after a level has set out its starting things.
func clear_history() -> void:
	_undo.clear()
	_redo.clear()


## The arrangement as JSON-safe data.
func to_data() -> Dictionary:
	var saved := []
	for id: int in _items:
		var record := _items[id]
		saved.append({"id": id, "def": String(record.def), "owner": record.owner,
				"surface": String(record.surface), "at": [record.at.x, record.at.y], "yaw": record.yaw})
	return {"version": SAVE_VERSION, "next_id": _next_id, "items": saved}


## Replace the arrangement with saved data. Returns false, changing nothing, if
## anything in it does not make sense.
func load_data(data: Variant) -> bool:
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION or not data.get("items") is Array:
		return false
	var waiting: Array[Dictionary] = []
	for entry: Variant in data["items"]:
		if not entry is Dictionary or not entry.get("at") is Array or entry["at"].size() != 2 \
				or def(StringName(str(entry.get("def")))) == null or int(entry.get("id", 0)) <= 0:
			return false
		waiting.append({"id": int(entry["id"]), "def": StringName(str(entry["def"])),
				"owner": int(entry.get("owner", -1)), "surface": StringName(str(entry.get("surface"))),
				"at": Vector2(entry["at"][0], entry["at"][1]), "yaw": float(entry.get("yaw", 0.0))})
	var previous := _items
	_items = {}
	# Supports first: an item loads once whatever holds it has loaded.
	while not waiting.is_empty():
		var loaded := 0
		for record in waiting.duplicate():
			if record.owner != LEVEL and not _items.has(record.owner):
				continue
			if _items.has(record.id) or surface(record.owner, record.surface) == null:
				_items = previous
				return false
			_items[record.id] = record
			waiting.erase(record)
			loaded += 1
		if loaded == 0:
			_items = previous
			return false
	_next_id = int(data.get("next_id", 1))
	for id: int in _items:
		_next_id = maxi(_next_id, id + 1)
	clear_history()
	revision += 1
	changed.emit()
	return true


func _record(id: int, before: Dictionary, after: Dictionary) -> void:
	_undo.append({"id": id, "before": before, "after": after.duplicate()})
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_apply(id, after)


func _apply(id: int, record: Dictionary) -> void:
	if record.is_empty():
		_items.erase(id)
	else:
		_items[id] = record.duplicate()
	revision += 1
	changed.emit()


static func _same_place(a: Dictionary, b: Dictionary) -> bool:
	return a.owner == b.owner and a.surface == b.surface and (a.at as Vector2).is_equal_approx(b.at) \
			and absf(angle_difference(a.yaw, b.yaw)) < 0.0001


## The nearest item under a pointer ray, or {} when scenery or nothing is there.
func pick(from: Vector3, direction: Vector3) -> Dictionary:
	var hit := _cast(from, direction, [])
	return hit if hit.get("id", 0) != 0 else {}


## Turn a pointer ray into a placement for a held item.
##
## `grab` is the held point relative to the item's base centre, in its own axes,
## so the spot the player took hold of stays under the pointer. `yaw` is the
## world heading to keep. `grid` is 1 for on, 0 for off, -1 for the support's
## usual choice. Returns {} when the ray meets nothing.
func aim(id: int, def_id: StringName, from: Vector3, direction: Vector3,
		grab: Vector3, yaw: float, grid: int) -> Dictionary:
	var item_def := def(def_id)
	var moving: Array[int] = []
	if id != 0:
		moving = subtree(id)
	var owner := LEVEL
	var surface_id: StringName = &""
	if _level_only(item_def):
		# Furniture follows the floor beneath it, whatever else is in view.
		var spot: Variant = _on_height(from, direction, grab.y)
		if spot == null:
			return {}
		surface_id = _level_surface_at(_centre_for(spot, grab, yaw), item_def)
	else:
		var hit := _cast(from, direction, moving)
		if hit.is_empty():
			return {}
		var target: int = hit.get("id", 0)
		if target != 0 and not def(_items[target].def).surfaces.is_empty():
			owner = target
			surface_id = def(_items[target].def).surfaces[0].id
		elif target != 0:
			owner = _items[target].owner
			surface_id = _items[target].surface
		else:
			surface_id = _level_surface_at(Vector2(hit.point.x, hit.point.z), item_def)

	var support := surface(owner, surface_id)
	var frame := surface_frame(owner, surface_id)
	var point: Variant = _on_height(from, direction, frame.origin.y + grab.y)
	if point == null:
		return {}
	var centre := _centre_for(point, grab, yaw)
	var local := frame.affine_inverse() * Vector3(centre.x, frame.origin.y, centre.y)
	var at := Vector2(local.x, local.z)
	var local_yaw := wrapf(yaw - frame.basis.get_euler().y, -PI, PI)
	if grid == 1 or (grid == -1 and owner == LEVEL):
		var step := grid_step(owner)
		at = at.snapped(Vector2(step, step))
	if owner == LEVEL:
		at = _caught(at, item_def, local_yaw, support.area)
	return {"id": id, "def": def_id, "owner": owner, "surface": surface_id, "at": at, "yaw": local_yaw}


static func grid_step(owner: int) -> float:
	return 0.25 if owner == LEVEL else 0.05


static func turn_step(owner: int) -> float:
	return PI / 4.0 if owner == LEVEL else PI / 12.0


func _level_only(item_def: BuildItemDef) -> bool:
	return item_def.fits_on.all(func(kind: StringName) -> bool:
		return kind == &"floor" or kind == &"ground")


## The level surface under a point, or the closest one, preferring one the item
## is allowed on when the point is outside them all.
func _level_surface_at(point: Vector2, item_def: BuildItemDef) -> StringName:
	var best: StringName = &""
	var best_score := INF
	for surface_id: StringName in _level_surfaces:
		var each := _level_surfaces[surface_id]
		var nearest := point.clamp(each.area.position, each.area.end)
		var score := point.distance_to(nearest)
		if score > 0.0 and not each.kind in item_def.fits_on:
			score += 0.5
		if score < best_score:
			best = surface_id
			best_score = score
	return best


func _centre_for(point: Vector3, grab: Vector3, yaw: float) -> Vector2:
	var offset := Basis(Vector3.UP, yaw) * Vector3(grab.x, 0.0, grab.z)
	return Vector2(point.x - offset.x, point.z - offset.z)


func _caught(at: Vector2, item_def: BuildItemDef, yaw: float, area: Rect2) -> Vector2:
	var corners := _corners(_box(at, Vector2(item_def.size.x, item_def.size.z), yaw, 0.0, 0.0))
	var low := corners[0]
	var high := corners[0]
	for corner in corners:
		low = low.min(corner)
		high = high.max(corner)
	for axis in 2:
		var under := area.position[axis] - low[axis]
		var over := high[axis] - area.end[axis]
		if under > 0.0 and under <= EDGE_CATCH:
			at[axis] += under
		elif over > 0.0 and over <= EDGE_CATCH:
			at[axis] -= over
	return at


## Where a ray crosses a height, or null if it never does going forwards.
static func _on_height(from: Vector3, direction: Vector3, height: float) -> Variant:
	if absf(direction.y) < 0.0001:
		return null
	var distance := (height - from.y) / direction.y
	return from + direction * distance if distance >= 0.0 else null


## Nearest hit among items, standing scenery and the level surfaces.
func _cast(from: Vector3, direction: Vector3, skip: Array[int]) -> Dictionary:
	var best := {}
	var best_distance := INF
	for id: int in _items:
		if id in skip:
			continue
		var item_def := def(_items[id].def)
		var tall := item_def.pick_height if item_def.pick_height > 0.0 else item_def.size.y
		var distance := _ray_box(from, direction, world_of(id),
				Vector3(item_def.size.x, tall, item_def.size.z))
		if item_def.back_depth > 0.0:
			var back := world_of(id) * Transform3D(Basis.IDENTITY,
					Vector3(0.0, tall, (item_def.back_depth - item_def.size.z) * 0.5))
			distance = minf(distance, _ray_box(from, direction, back,
					Vector3(item_def.size.x, item_def.size.y - tall, item_def.back_depth)))
		if distance < best_distance:
			best_distance = distance
			best = {"id": id, "point": from + direction * distance}
	for obstacle in _obstacles:
		var box: Dictionary = obstacle.box
		var pose := Transform3D(Basis(Vector3.UP, box.yaw), Vector3(box.centre.x, box.low, box.centre.y))
		var distance := _ray_box(from, direction, pose,
				Vector3(box.half.x * 2.0, box.high - box.low, box.half.y * 2.0))
		if distance < best_distance:
			best_distance = distance
			best = {"id": 0, "point": from + direction * distance}
	for surface_id: StringName in _level_surfaces:
		var spot: Variant = _on_height(from, direction, _level_surfaces[surface_id].height)
		if spot != null and from.distance_to(spot) < best_distance:
			best_distance = from.distance_to(spot)
			best = {"id": 0, "point": spot}
	return best


## Distance along a ray to a base-centred box, or INF.
static func _ray_box(from: Vector3, direction: Vector3, pose: Transform3D, size: Vector3) -> float:
	var inverse := pose.affine_inverse()
	var origin := inverse * from
	var heading := inverse.basis * direction
	var low := Vector3(-size.x * 0.5, 0.0, -size.z * 0.5)
	var high := Vector3(size.x * 0.5, size.y, size.z * 0.5)
	var enter := 0.0
	var leave := INF
	for axis in 3:
		if absf(heading[axis]) < 0.000001:
			if origin[axis] < low[axis] or origin[axis] > high[axis]:
				return INF
			continue
		var first := (low[axis] - origin[axis]) / heading[axis]
		var second := (high[axis] - origin[axis]) / heading[axis]
		enter = maxf(enter, minf(first, second))
		leave = minf(leave, maxf(first, second))
	return enter if enter <= leave else INF


## An upright box: an X/Z rectangle with a heading, between two heights.
static func _box(centre: Vector2, size: Vector2, yaw: float, low: float, high: float) -> Dictionary:
	return {"centre": centre, "half": size * 0.5, "yaw": yaw, "low": low, "high": high}


static func _solid(item_def: BuildItemDef, pose: Transform3D) -> Dictionary:
	return _box(Vector2(pose.origin.x, pose.origin.z), Vector2(item_def.size.x, item_def.size.z),
			pose.basis.get_euler().y, pose.origin.y, pose.origin.y + item_def.size.y)


## X/Z axes of a heading, matching Basis(Vector3.UP, yaw).
static func _axes(yaw: float) -> PackedVector2Array:
	return [Vector2(cos(yaw), -sin(yaw)), Vector2(sin(yaw), cos(yaw))]


static func _corners(box: Dictionary) -> PackedVector2Array:
	var axes := _axes(box.yaw)
	var right: Vector2 = axes[0] * box.half.x
	var back: Vector2 = axes[1] * box.half.y
	var centre: Vector2 = box.centre
	return [centre - right - back, centre + right - back, centre + right + back, centre - right + back]


static func _supports(support: BuildSurfaceDef, point: Vector2) -> bool:
	var area := support.area.grow(TOLERANCE)
	if support.rounded:
		return ((point - area.get_center()) / (area.size * 0.5)).length_squared() <= 1.0
	return point.x >= area.position.x and point.x <= area.end.x \
			and point.y >= area.position.y and point.y <= area.end.y


static func _footprints_overlap(a: Dictionary, b: Dictionary) -> bool:
	var first := _corners(a)
	var second := _corners(b)
	for axis in _axes(a.yaw) + _axes(b.yaw):
		var a_low := INF
		var a_high := -INF
		var b_low := INF
		var b_high := -INF
		for corner in first:
			a_low = minf(a_low, axis.dot(corner))
			a_high = maxf(a_high, axis.dot(corner))
		for corner in second:
			b_low = minf(b_low, axis.dot(corner))
			b_high = maxf(b_high, axis.dot(corner))
		if minf(a_high, b_high) - maxf(a_low, b_low) <= TOLERANCE:
			return false
	return true


static func _solids_overlap(a: Dictionary, b: Dictionary) -> bool:
	if minf(a.high, b.high) - maxf(a.low, b.low) <= TOLERANCE:
		return false
	return _footprints_overlap(a, b)
