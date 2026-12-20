class_name BuildLayout
extends RefCounted

## The arrangement as plain data: what exists, what it rests on, and where on
## that support. Scene nodes only display this. Also owns the placement rules, so
## a preview and a commit always get the same answer.
##
## A placement is {id, def, owner, surface, at, yaw, finish}. `owner` is the
## supporting item's id, or LEVEL. `at` and `yaw` are in the support surface's own
## axes. `id` 0 means an item that does not exist yet; `finish` may be left out.

signal changed

const LEVEL := 0
## Faces closer than this are touching, not overlapping.
const TOLERANCE := 0.002
## Furniture this close to a wall or the fence slides up against it.
const EDGE_CATCH := 0.13
const SAVE_VERSION := 1
const HISTORY_LIMIT := 200
const HOLDS_THINGS := "Move the items off this surface first"
## How near the pointer must come to a peg or hollow.
const SOCKET_REACH := 0.12
const SOCKET_KINDS: Array[StringName] = [&"picture_hook", &"plant_socket"]

var revision := 0
## A physics-backed layout supplies its own ground instead of a flat level plane.
var dynamic_ground := false
## Looking inside cabinets: their tops are set aside for pointing.
var inside := false

var _defs: Dictionary[StringName, BuildItemDef] = {}
var _items: Dictionary[int, Dictionary] = {}
var _level_surfaces: Dictionary[StringName, BuildSurfaceDef] = {}
var _obstacles: Array[Dictionary] = []
var _protected: Array[Dictionary] = []
var _next_id := 1
## Where Chibi waits, which nothing may be put on top of. Null when unknown.
var _visitor: Variant = null
## Level mounts currently out of sight, such as pegs on a cut-away wall.
var _hidden: Dictionary[StringName, bool] = {}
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


## Floor space that must stay walkable. `flat_allowed` lets a rug lie there.
func add_protected(area: Rect2, reason: String, flat_allowed := false) -> void:
	_protected.append({"box": _box(area.get_center(), area.size, 0.0, 0.0, 0.0),
			"reason": reason, "flat_allowed": flat_allowed})


func set_hidden(surface_id: StringName, hidden: bool) -> void:
	_hidden[surface_id] = hidden


## Out of sight: hung on something cut away, or under a lid being looked past.
func is_hidden(id: int) -> bool:
	var record := _items[id]
	if record.owner == LEVEL:
		return _hidden.get(record.surface, false)
	if inside and surface(record.owner, record.surface).clearance == 0.0 \
			and _enclosed_surface(record.owner) != null:
		return true
	return is_hidden(record.owner)


## An item's shelf with a lid over it, or null.
func _enclosed_surface(id: int) -> BuildSurfaceDef:
	for each in def(_items[id].def).surfaces:
		if each.clearance > 0.0:
			return each
	return null


## The finish a placement shows, falling back to the item's first.
func finish_of(placement: Dictionary) -> BuildFinishDef:
	var finishes := def(placement.def).finishes
	for each in finishes:
		if each.id == placement.get("finish", &""):
			return each
	return null if finishes.is_empty() else finishes[0]


## Whether a thing of this kind only ever goes on pegs or in hollows.
func mounted(def_id: StringName) -> bool:
	return _socket_only(def(def_id))


## Whether anything placed has a lidded shelf to look into.
func has_enclosure() -> bool:
	return _items.keys().any(func(id: int) -> bool: return _enclosed_surface(id) != null)


## Where to show a mounted thing that has no mount under the pointer: level with
## the nearest mount's wall or soil, or else wherever the ray lands.
func loose_pose(def_id: StringName, from: Vector3, direction: Vector3, moving: Array[int]) -> Variant:
	var best: Variant = null
	var best_miss := INF
	for mount in sockets_for(def_id, moving):
		var frame: Transform3D = mount.frame
		var normal := frame.basis.z if mount.fixed else Vector3.UP
		var facing := direction.dot(normal)
		if absf(facing) < 0.0001:
			continue
		var distance := (frame.origin - from).dot(normal) / facing
		var point := from + direction * distance
		if distance < 0.0 or point.distance_to(frame.origin) >= best_miss:
			continue
		best_miss = point.distance_to(frame.origin)
		var centre := Vector3.UP * def(def_id).size.y * 0.5 if mount.fixed else Vector3.ZERO
		best = Transform3D(frame.basis, point - centre)
	if best == null:
		var hit := _cast(from, direction, moving, true)
		if not hit.is_empty():
			best = Transform3D(Basis.IDENTITY, hit.point)
	return best


## What to say when a held item has nowhere at all under the pointer.
func missing_reason(def_id: StringName) -> String:
	var fits := def(def_id).fits_on
	if fits.has(&"picture_hook"):
		return "Try an empty picture peg"
	if fits.has(&"plant_socket"):
		return "Try an empty planting hollow"
	return "Point at a place to put it"


## Every mount that takes this item, as {owner, surface, frame, taken}.
func sockets_for(def_id: StringName, moving: Array[int] = []) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var fits := def(def_id).fits_on
	var mounts: Array = []
	for surface_id: StringName in _level_surfaces:
		if not _hidden.get(surface_id, false):
			mounts.append([LEVEL, _level_surfaces[surface_id]])
	for id: int in _items:
		if not id in moving and not is_hidden(id):
			for each in def(_items[id].def).surfaces:
				mounts.append([id, each])
	for mount: Array in mounts:
		var each: BuildSurfaceDef = mount[1]
		if each.socket and each.kind in fits:
			found.append({"owner": mount[0], "surface": each.id, "frame": surface_frame(mount[0], each.id),
					"fixed": each.fixed_facing, "taken": _occupied(mount[0], each.id, moving)})
	return found


func _occupied(owner: int, surface_id: StringName, ignoring: Array[int]) -> bool:
	for id: int in _items:
		if not id in ignoring and _items[id].owner == owner and _items[id].surface == surface_id:
			return true
	return false


## Keep Chibi's standing spot free while arranging. Pass null to release it.
func set_visitor(position: Variant) -> void:
	_visitor = null
	if position != null:
		_visitor = _box(Vector2(position.x, position.z), Vector2(0.6, 0.6), 0.0, position.y, position.y + 1.2)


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
	var each := surface(owner, surface_id)
	var middle := each.area.get_center() if each.socket else Vector2.ZERO
	return base * Transform3D(Basis.IDENTITY, Vector3(middle.x, each.height, middle.y))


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
## in a stable order: support or mount, protected route, edge or headroom,
## self-support or stack height, overlap.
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
	if support.socket and _occupied(placement.owner, placement.surface, moving):
		return missing_reason(placement.def)

	var poses := trial_poses(placement)
	var boxes := {}
	for id: int in poses:
		var each := item_def if id == placement.id else def(_items[id].def)
		boxes[id] = _solid(each, poses[id])
	for zone in _protected:
		if item_def.overlay and zone.flat_allowed:
			continue
		for id: int in boxes:
			if _footprints_overlap(boxes[id], zone.box):
				return zone.reason

	if not support.socket:
		# On furniture the base must be supported; on the floor the whole thing
		# must clear the walls, handles and all.
		var contact := Vector2(item_def.size.x, item_def.size.z)
		if placement.owner != LEVEL and item_def.base != Vector2.ZERO:
			contact = item_def.base
		for corner in _corners(_box(placement.at, contact, placement.yaw, 0.0, 0.0)):
			if not _supports(support, corner):
				return "Keep the whole %s on the %s" % [item_def.noun, support.label]

	var supports: Array[int] = []
	var below: int = placement.owner
	var shelf: StringName = placement.surface
	while below != LEVEL:
		supports.append(below)
		var lid := surface(below, shelf).clearance
		if lid > 0.0:
			var ceiling := surface_frame(below, shelf).origin.y + lid
			for id: int in boxes:
				if boxes[id].high > ceiling + TOLERANCE:
					return "This shelf is too low"
		shelf = _items[below].surface
		below = _items[below].owner

	if item_def.stack_limit > 0:
		var under := 0
		for id in supports:
			if _items[id].def != placement.def:
				break
			under += 1
		if under + _stack_height(placement.id, placement.def) > item_def.stack_limit:
			return "Two %ss is the highest stack" % item_def.noun

	if item_def.overlay and not _showing(boxes[placement.id], moving):
		return "Leave part of the %s showing" % item_def.noun
	for id: int in boxes:
		var flat := item_def.overlay if id == placement.id else def(_items[id].def).overlay
		if not flat:
			if _visitor != null and _solids_overlap(boxes[id], _visitor):
				return "Chibi is standing there"
			for obstacle in _obstacles:
				if _solids_overlap(boxes[id], obstacle.box):
					return "The %s is in the way" % obstacle.label
		for other: int in _items:
			if other in moving or other in supports:
				continue
			var other_def := def(_items[other].def)
			# Rugs only get in the way of rugs.
			if other_def.overlay == flat and _solids_overlap(boxes[id], _solid(other_def, world_of(other))):
				return "The %s is in the way" % other_def.noun
	return ""


## How many of one kind stand on each other from this item upwards.
func _stack_height(id: int, def_id: StringName) -> int:
	var tallest := 0
	if id != 0:
		for child: int in _items:
			if _items[child].owner == id and _items[child].def == def_id:
				tallest = maxi(tallest, _stack_height(child, def_id))
	return tallest + 1


## Whether some of a rug would still be visible, and so could be picked up again.
func _showing(rug: Dictionary, moving: Array[int]) -> bool:
	var covers: Array[Dictionary] = []
	for obstacle in _obstacles:
		covers.append(obstacle.box)
	for id: int in _items:
		var each := def(_items[id].def)
		if not id in moving and _items[id].owner == LEVEL and not each.overlay:
			covers.append(_solid(each, world_of(id)))
	var axes := _axes(rug.yaw)
	for x in 9:
		for z in 7:
			var offset := Vector2(x / 8.0 - 0.5, z / 6.0 - 0.5) * 1.9 * (rug.half as Vector2)
			var point: Vector2 = rug.centre + axes[0] * offset.x + axes[1] * offset.y
			if not covers.any(func(box: Dictionary) -> bool: return _contains(box, point)):
				return true
	return false


static func _contains(box: Dictionary, point: Vector2) -> bool:
	var axes := _axes(box.yaw)
	var away: Vector2 = point - box.centre
	return absf(away.dot(axes[0])) <= box.half.x and absf(away.dot(axes[1])) <= box.half.y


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
		var entry := {"id": id, "def": String(record.def), "owner": record.owner,
				"surface": String(record.surface), "at": [record.at.x, record.at.y], "yaw": record.yaw,
				"finish": String(record.get("finish", &""))}
		if record.has("ground_y"):
			entry["ground_y"] = record.ground_y
		saved.append(entry)
	return {"version": SAVE_VERSION, "next_id": _next_id, "items": saved}


## Replace the arrangement with saved data. Returns false, changing nothing, if
## anything in it does not make sense.
func load_data(data: Variant) -> bool:
	var read: Variant = _read_items(data)
	if read == null:
		return false
	_items = read
	_next_id = int(data.get("next_id", 1))
	for id: int in _items:
		_next_id = maxi(_next_id, id + 1)
	clear_history()
	revision += 1
	changed.emit()
	return true


## Whether load_data would take this. Changes nothing.
func accepts(data: Variant) -> bool:
	return _read_items(data) != null


## The items saved data describes, or null if it does not make sense.
func _read_items(data: Variant) -> Variant:
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION or not data.get("items") is Array:
		return null
	var waiting: Array[Dictionary] = []
	for entry: Variant in data["items"]:
		if not entry is Dictionary or not entry.get("at") is Array or entry["at"].size() != 2 \
				or def(StringName(str(entry.get("def")))) == null or int(entry.get("id", 0)) <= 0:
			return null
		waiting.append({"id": int(entry["id"]), "def": StringName(str(entry["def"])),
				"owner": int(entry.get("owner", -1)), "surface": StringName(str(entry.get("surface"))),
				"at": Vector2(entry["at"][0], entry["at"][1]), "yaw": float(entry.get("yaw", 0.0)),
				"finish": StringName(str(entry.get("finish", "")))})
		if entry.has("ground_y"):
			if not (entry.ground_y is float or entry.ground_y is int) or not is_finite(float(entry.ground_y)):
				return null
			waiting.back()["ground_y"] = float(entry.ground_y)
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
				return null
			_items[record.id] = record
			waiting.erase(record)
			loaded += 1
		if loaded == 0:
			_items = previous
			return null
	var read := _items
	_items = previous
	return read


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
			and is_equal_approx(float(a.get("ground_y", 0.0)), float(b.get("ground_y", 0.0))) \
			and absf(angle_difference(a.yaw, b.yaw)) < 0.0001 and a.get("finish", &"") == b.get("finish", &"")


## The nearest item under a pointer ray, or {} when scenery or nothing is there.
func pick(from: Vector3, direction: Vector3) -> Dictionary:
	var hit := _cast(from, direction, [], false)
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
	if _socket_only(item_def):
		return _aim_socket(id, def_id, from, direction, moving, yaw)
	var owner := LEVEL
	var surface_id: StringName = &""
	if _level_only(item_def):
		# Furniture follows the floor beneath it, whatever else is in view.
		var spot: Variant = _on_height(from, direction, grab.y)
		if spot == null:
			return {}
		surface_id = _level_surface_at(_centre_for(spot, grab, yaw), item_def)
	else:
		var hit := _cast(from, direction, moving, true)
		if hit.is_empty():
			return {}
		var target: int = hit.get("id", 0)
		var shelf: BuildSurfaceDef = null if target == 0 else _open_surface(target)
		if shelf != null:
			owner = target
			surface_id = shelf.id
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
	elif _fills(item_def, support):
		# Something that fills its support lines up with it: a crate on a crate.
		at = support.area.get_center()
		local_yaw = snappedf(local_yaw, PI)
	return {"id": id, "def": def_id, "owner": owner, "surface": surface_id, "at": at, "yaw": local_yaw}


static func grid_step(owner: int) -> float:
	return 0.25 if owner == LEVEL else 0.05


## Whether an item covers its support, so it can only sit square on it.
func _fills(item_def: BuildItemDef, support: BuildSurfaceDef) -> bool:
	return not support.socket and item_def.size.x >= support.area.size.x - 0.01 \
			and item_def.size.z >= support.area.size.y - 0.01


## 45° on the floor, grass and mounts; 15° on furniture; end for end when it fills
## what it sits on.
func turn_step(placement: Dictionary) -> float:
	if placement.is_empty() or placement.owner == LEVEL \
			or surface(placement.owner, placement.surface).socket:
		return PI / 4.0
	if _fills(def(placement.def), surface(placement.owner, placement.surface)):
		return PI
	return PI / 12.0


## The surface of an item that a loose thing would go on, or null.
func _open_surface(id: int) -> BuildSurfaceDef:
	if inside and _enclosed_surface(id) != null:
		return _enclosed_surface(id)
	for each in def(_items[id].def).surfaces:
		if not each.socket and each.clearance == 0.0:
			return each
	return null


func _socket_only(item_def: BuildItemDef) -> bool:
	return item_def.fits_on.all(func(kind: StringName) -> bool: return kind in SOCKET_KINDS)


## The nearest matching peg or hollow to the pointer, or {} if none is close.
func _aim_socket(id: int, def_id: StringName, from: Vector3, direction: Vector3,
		moving: Array[int], yaw: float) -> Dictionary:
	var size := def(def_id).size
	var best := {}
	var best_miss := INF
	for mount in sockets_for(def_id, moving):
		var frame: Transform3D = mount.frame
		# A peg is judged on the wall's plane, a hollow on the soil's.
		var normal := frame.basis.z if mount.fixed else Vector3.UP
		var mark := frame.origin + (Vector3.UP * size.y * 0.5 if mount.fixed else Vector3.ZERO)
		var facing := direction.dot(normal)
		var miss := INF
		if absf(facing) > 0.0001:
			var distance := (mark - from).dot(normal) / facing
			if distance >= 0.0:
				miss = (from + direction * distance).distance_to(mark)
		# Pointing right at where the item would be also counts, at any zoom.
		if _ray_box(from, direction, frame, size) < INF:
			miss = minf(miss, SOCKET_REACH)
		if miss > SOCKET_REACH or miss > best_miss \
				or (miss == best_miss and String(mount.surface) > String(best.surface)):
			continue
		best_miss = miss
		var local_yaw := 0.0
		if not mount.fixed:
			local_yaw = wrapf(snappedf(yaw, PI / 4.0) - frame.basis.get_euler().y, -PI, PI)
		best = {"id": id, "def": def_id, "owner": mount.owner, "surface": mount.surface,
				"at": Vector2.ZERO, "yaw": local_yaw}
	return best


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
		if each.socket:
			continue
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
## `through_flat` looks past rugs, for putting something on the floor.
func _cast(from: Vector3, direction: Vector3, skip: Array[int], through_flat: bool) -> Dictionary:
	var best := {}
	var best_distance := INF
	for id: int in _items:
		if id in skip:
			continue
		var item_def := def(_items[id].def)
		if is_hidden(id) or (through_flat and item_def.overlay):
			continue
		var tall := item_def.pick_height if item_def.pick_height > 0.0 else item_def.size.y
		if inside and _enclosed_surface(id) != null:
			tall = _enclosed_surface(id).height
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
		if dynamic_ground:
			break
		if _level_surfaces[surface_id].socket:
			continue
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
