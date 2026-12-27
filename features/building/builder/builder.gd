class_name Builder
extends Node

## Handling things in the arranging view, the way The Sims does: click to pick
## up, move, turn with , and . or by dragging, click to set down, right-click to
## put it back, with remove, undo, keep placing and copy. The BuildView passes
## input here before using it for the camera. A gamepad drives the same actions
## through BuildPad, and touch through BuildTouch.

const FONT := preload("res://ui/menu/berry_journal_font.tres")
const SOUNDS := {
	&"pick_up": preload("res://assets/temp_placeholder/kenney_interface_sounds/pick_up.ogg"),
	&"turn": preload("res://assets/temp_placeholder/kenney_interface_sounds/turn.ogg"),
	&"place": preload("res://assets/temp_placeholder/kenney_interface_sounds/place.ogg"),
	&"reject": preload("res://assets/temp_placeholder/kenney_interface_sounds/reject.ogg"),
	&"cancel": preload("res://assets/temp_placeholder/kenney_interface_sounds/cancel.ogg"),
	&"remove": preload("res://assets/temp_placeholder/kenney_interface_sounds/remove.ogg"),
}
const NOTICE_SECONDS := 2.5
const LIFT := 0.09
const LIFT_RATE := 18.0
const TURN_RATE := 22.0
const SETTLE_SECONDS := 0.24
## A left press dragged this far turns the held item.
const TURN_DRAG := 14.0
const GOOD := Color("6fbf52")
const BAD := Color("d8503f")

## Empty when nothing is held: {id, def, yaw, grab, grid, finish}.
var held := {}
## Where the held item would go, and why it cannot (empty if it can).
var placement := {}
var reason := ""
## The item under the pointer while nothing is held.
var hovered := 0
## A standing problem to show, such as a save that failed.
var warning := ""
## Set something down and keep another in hand, without holding Shift.
var keep_placing := false
## A short-lived message, such as why something cannot be removed.
var notice := ""

var _layout: BuildLayout
var _world: BuildWorld
var _view: BuildView
var _pointer := Vector2.ZERO
var _ghost: Node3D
var _lift := 0.0
var _spin := 0.0
var _press := Vector2.INF
var _turning := false
var _turn_pointer := Vector2.ZERO
var _footprint: MeshInstance3D
var _grid_lines: MeshInstance3D
var _grid_key := ""
var _ui: CanvasLayer
var _tag: PanelContainer
var _tag_label: Label
var _strip: Label
var _tints: Dictionary[Color, StandardMaterial3D] = {}
var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _notice_left := 0.0
var _undo_button: Button
var _redo_button: Button
var _remove_button: Button
var _catalogue: BuildCatalogue
var _swatches: HBoxContainer
var _inside_button: Button
var _keep_button: Button
var _touch_row: HBoxContainer
var _mounts: MeshInstance3D


func setup(layout: BuildLayout, world: BuildWorld, view: BuildView, offered: Array[StringName]) -> void:
	_layout = layout
	_world = world
	_view = view
	view.tool = self
	view.entered.connect(_on_entered)
	view.leaving.connect(_on_leaving)
	var defs: Array[BuildItemDef] = []
	for def_id in offered:
		defs.append(layout.def(def_id))
	_catalogue = BuildCatalogue.new()
	_catalogue.name = "Catalogue"
	view.set_shelf(_catalogue)
	_catalogue.setup(defs)
	_catalogue.chosen.connect(func(def_id: StringName) -> void:
		take(def_id)
		_view.present_item())
	_undo_button = view.add_edit_button("Undo", undo)
	_redo_button = view.add_edit_button("Redo", redo)
	_remove_button = view.add_edit_button("Remove", remove_held)
	layout.changed.connect(_update_buttons)
	_update_buttons()


func _ready() -> void:
	_footprint = _flat_mesh("Footprint")
	_grid_lines = _flat_mesh("GridLines")
	_mounts = _flat_mesh("Mounts")
	for key: StringName in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = SOUNDS[key]
		player.bus = &"SFX"
		player.volume_db = -6.0
		add_child(player)
		_players[key] = player
	_build_ui()
	set_process(false)


func holding() -> bool:
	return not held.is_empty()


func ui() -> CanvasLayer:
	return _ui


## Where the pointer or gamepad cursor is, in screen pixels.
func point_at(screen: Vector2) -> void:
	_pointer = screen


func pointer() -> Vector2:
	return _pointer


## Whether a screen point is on the item in hand.
func touches_held(screen: Vector2) -> bool:
	if not holding() or placement.is_empty():
		return false
	var camera := _view.camera()
	var from := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var pose: Transform3D = _layout.trial_poses(placement)[held.id]
	var size := _layout.def(held.def).size
	var box := AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size).grow(0.05)
	var back := pose.affine_inverse()
	return box.intersects_ray(back * from, back.basis * direction) != null


## The point in the room that puts the held item under a screen point: where
## the ray reaches the height it is being held at.
func spot_under(screen: Vector2) -> Vector3:
	var camera := _view.camera()
	var from := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var height := 0.0
	if holding() and not placement.is_empty():
		height = (_layout.trial_poses(placement)[held.id] as Transform3D).origin.y + (held.grab as Vector3).y
	if absf(direction.y) < 0.001:
		return from + direction
	var along := (height - from.y) / direction.y
	return from + direction * (along if along > 0.0 else 3.0)


## The one-button version of a click: pick up what is pointed at, or set down.
func act() -> void:
	if holding():
		confirm(keep_placing)
		return
	var camera := _view.camera()
	var hit := _layout.pick(camera.project_ray_origin(_pointer), camera.project_ray_normal(_pointer))
	if not hit.is_empty():
		pick_up(hit.id, hit.point)


func toggle_inside() -> void:
	if _layout.has_enclosure() or _layout.inside:
		set_inside(not _layout.inside)


## Hold a new item from the shelf.
func take(def_id: StringName, yaw := 0.0, grid := -1, quietly := false, finish: StringName = &"") -> void:
	cancel(true)
	held = {"id": 0, "def": def_id, "yaw": yaw, "grab": Vector3.ZERO, "grid": grid, "finish": finish}
	_ghost = _world.make_node(_layout.def(def_id), true)
	_ghost.visible = false
	_begin_hold(quietly)


## The eyedropper: hold a new one like an item already placed, facing the same way.
func copy(id: int) -> void:
	if id != 0:
		take(_layout.item(id).def, _layout.world_of(id).basis.get_euler().y, -1, false,
				_layout.item(id).get("finish", &""))


## Swap what is in hand for a new one like it, putting the first back.
func copy_held() -> void:
	if not holding():
		return
	var like := held.duplicate()
	take(like.def, like.yaw, like.grid, false, like.finish)


## Remove what is in hand. Something holding other things stays in hand.
func remove_held() -> void:
	if not holding():
		return
	var id: int = held.id
	if id == 0:
		cancel(true)
	elif _layout.subtree(id).size() > 1:
		_say(BuildLayout.HOLDS_THINGS)
		_play(&"reject")
		return
	else:
		_release()
		_layout.remove(id)
	_play(&"remove")
	_update_buttons()


## Undo while holding only puts the item back; the next undo reverses an edit.
func undo() -> void:
	if holding():
		cancel()
	else:
		_replay(_layout.undo())


func redo() -> void:
	if holding():
		cancel()
	else:
		_replay(_layout.redo())


## Pick up something already placed, keeping hold of the point clicked.
func pick_up(id: int, point: Vector3) -> void:
	cancel(true)
	var pose := _layout.world_of(id)
	held = {"id": id, "def": _layout.item(id).def, "yaw": pose.basis.get_euler().y,
			"grab": pose.affine_inverse() * point, "grid": -1, "finish": _layout.item(id).get("finish", &"")}
	_begin_hold()


## Turn by one step: 45° on the floor and grass, 15° on furniture.
func turn(steps: int) -> void:
	if not holding() or _hung():
		return
	var change := steps * _layout.turn_step(placement)
	held.yaw = wrapf(held.yaw + change, -PI, PI)
	_spin -= change
	_play(&"turn")
	refresh()


## Choose a colour or picture for what is in hand. It is kept when set down.
func set_finish(finish_id: StringName) -> void:
	if not holding():
		return
	var finishes := _layout.def(held.def).finishes
	held.finish = &"" if finishes.is_empty() or finishes[0].id == finish_id else finish_id
	_paint_held()
	_update_swatches()
	_play(&"turn")
	refresh()


func next_finish() -> void:
	if not holding():
		return
	var finishes := _layout.def(held.def).finishes
	if finishes.size() > 1:
		set_finish(finishes[(finishes.find(_layout.finish_of(held)) + 1) % finishes.size()].id)


## A swatch click on something already placed recolours it where it stands, as
## one edit. For something new it only changes what is in hand.
func choose_swatch(finish_id: StringName) -> void:
	if not holding():
		return
	var id: int = held.id
	set_finish(finish_id)
	if id == 0:
		return
	var record := _layout.item(id)
	record.finish = held.finish
	_release()
	if _layout.commit(record) == 0:
		_world.sync()
		return
	_settle(_world.node_of(id))
	_play(&"place")
	_update_buttons()


## Look past a cabinet's top to the shelf inside, or back again.
func set_inside(on: bool) -> void:
	_layout.inside = on and _layout.has_enclosure()
	_world.show_hidden()
	_tint_all(null)
	_label_inside()
	refresh()


func toggle_grid() -> void:
	if holding():
		held.grid = 0 if _grid_on() else 1
		refresh()


## Set the held item down. Returns false, still holding, if it does not fit.
## With `keep`, another of the same is in hand straight away.
func confirm(keep := false) -> bool:
	if not holding():
		return false
	refresh()
	var id := _layout.commit(placement) if reason.is_empty() else 0
	if id == 0:
		_play(&"reject")
		return false
	var moved := _layout.subtree(id)
	var again := held.duplicate()
	var shelf := _layout.surface(placement.owner, placement.surface)
	_release()
	if _layout.inside and shelf.clearance == 0.0:
		set_inside(false)
	for each in moved:
		_settle(_world.node_of(each))
	_play(&"place")
	if keep:
		take(again.def, again.yaw, again.grid, true, again.finish)
	return true


## Put the held item back where it was, or drop a new one.
func cancel(quietly := false) -> void:
	if not holding():
		return
	var was: Array[int] = []
	if held.id != 0:
		was = _layout.subtree(held.id)
	_release()
	_world.sync()
	for each in was:
		_visual(_world.node_of(each)).position.y = 0.0
	if not quietly:
		_play(&"cancel")
		if _layout.inside:
			set_inside(false)
	_update_buttons()


## Work out where the pointer puts the held item, and show it.
func refresh() -> void:
	if not holding():
		return
	var camera := _view.camera()
	var at := _turn_pointer if _turning else _pointer
	var grid: int = 0 if Input.is_key_pressed(KEY_ALT) else held.grid
	placement = _layout.aim(held.id, held.def, camera.project_ray_origin(at),
			camera.project_ray_normal(at), held.grab, held.yaw, grid)
	if placement.is_empty():
		reason = _layout.missing_reason(held.def)
	else:
		placement.finish = held.finish
		reason = _layout.check(placement)
	_show_preview()


## Input from the BuildView. True when it was used and must go no further.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		_pointer = (event as InputEventMouseMotion).position
		if holding() and _press != Vector2.INF:
			_drag_turn()
		return false
	if event is InputEventMouseButton:
		return _button_input(event as InputEventMouseButton)
	if event is InputEventKey:
		return _key_input(event as InputEventKey)
	return false


func _key_input(key: InputEventKey) -> bool:
	if not key.pressed:
		return false
	if key.ctrl_pressed or key.meta_pressed:
		# Ctrl or Cmd: Z undoes, Y or Shift+Z redoes.
		if key.keycode != KEY_Z and key.keycode != KEY_Y:
			return false
		if not key.echo:
			if key.keycode == KEY_Y or key.shift_pressed:
				redo()
			else:
				undo()
		return true
	if key.physical_keycode == KEY_E:
		if not key.echo:
			copy(held.id if holding() else hovered)
		return true
	if key.physical_keycode == KEY_I and (_layout.has_enclosure() or _layout.inside):
		if not key.echo:
			set_inside(not _layout.inside)
		return true
	if not holding():
		return false
	match key.physical_keycode:
		KEY_COMMA:
			turn(-1)
		KEY_PERIOD:
			turn(1)
		KEY_R:
			if not key.echo:
				next_finish()
		KEY_G:
			if not key.echo:
				toggle_grid()
		KEY_K, KEY_DELETE, KEY_BACKSPACE:
			if not key.echo:
				remove_held()
		_:
			return false
	return true


func _button_input(button: InputEventMouseButton) -> bool:
	if button.button_index != MOUSE_BUTTON_LEFT:
		return false
	_pointer = button.position
	if button.pressed:
		if _view.over_ui() or not _view.is_settled():
			return false
		if holding():
			_press = button.position
		else:
			act()
		return true
	# The release of the click that picked something up does nothing.
	if _press == Vector2.INF:
		return false
	_press = Vector2.INF
	confirm(button.shift_pressed or keep_placing)
	_turning = false
	return true


## The item turns to face where the pointer is dragged.
func _drag_turn() -> void:
	if placement.is_empty() or _hung() or (not _turning and _pointer.distance_to(_press) < TURN_DRAG):
		return
	var camera := _view.camera()
	var centre: Vector3 = _layout.trial_poses(placement)[held.id].origin
	if not _turning:
		_turning = true
		# From here the item turns about its middle and stays put.
		held.grab = Vector3(0.0, held.grab.y, 0.0)
		_turn_pointer = camera.unproject_position(centre + Vector3.UP * held.grab.y)
	var from := camera.project_ray_origin(_pointer)
	var direction := camera.project_ray_normal(_pointer)
	if absf(direction.y) < 0.001:
		return
	var toward := from + direction * ((centre.y - from.y) / direction.y) - centre
	if Vector2(toward.x, toward.z).length() < 0.02:
		return
	var step := _layout.turn_step(placement)
	var heading := snappedf(atan2(toward.x, toward.z), step)
	if absf(angle_difference(held.yaw, heading)) > 0.001:
		_spin -= angle_difference(held.yaw, heading)
		held.yaw = heading
		_play(&"turn")


func _begin_hold(quietly := false) -> void:
	hovered = 0
	_tint_all(null)
	_lift = 0.0
	_spin = 0.0
	_press = Vector2.INF
	_turning = false
	notice = ""
	if held.id != 0:
		_world.in_hand = _layout.subtree(held.id)
	if not quietly:
		_play(&"pick_up")
	_paint_held()
	_update_swatches()
	_update_buttons()
	refresh()


func _release() -> void:
	_tint_all(null)
	held = {}
	placement = {}
	reason = ""
	_press = Vector2.INF
	_turning = false
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	_footprint.visible = false
	_grid_lines.visible = false
	_mounts.visible = false
	_tag.visible = false
	_world.in_hand = []
	_update_swatches()


## Hanging on a peg, which decides which way it faces.
func _hung() -> bool:
	return not placement.is_empty() and _layout.surface(placement.owner, placement.surface).fixed_facing


func _paint_held() -> void:
	var node := _ghost if held.id == 0 else _world.node_of(held.id)
	var def := _layout.def(held.def)
	BuildWorld.paint(_visual(node), def, _layout.finish_of(held))


func _grid_on() -> bool:
	if Input.is_key_pressed(KEY_ALT):
		return false
	return held.grid == 1 or (held.grid == -1 and placement.get("owner", BuildLayout.LEVEL) == BuildLayout.LEVEL)


func _held_nodes() -> Dictionary:
	if held.id == 0:
		return {0: _ghost}
	var nodes := {}
	for id in _layout.subtree(held.id):
		nodes[id] = _world.node_of(id)
	return nodes


func _show_preview() -> void:
	_draw_mounts()
	if placement.is_empty():
		_footprint.visible = false
		_grid_lines.visible = false
		if _layout.mounted(held.def):
			_show_adrift()
		return
	var poses := _layout.trial_poses(placement)
	var root: Transform3D = poses[held.id]
	var turning := Transform3D(Basis(Vector3.UP, _spin), root.origin) * Transform3D(Basis.IDENTITY, -root.origin)
	var nodes := _held_nodes()
	var tint: Material = null if reason.is_empty() else _tint(Color(BAD, 0.45))
	for id: int in nodes:
		var node: Node3D = nodes[id]
		node.visible = true
		node.global_transform = turning * (poses[id] as Transform3D)
		_visual(node).position.y = _lift
		_tint_node(node, tint)
	if _layout.surface(placement.owner, placement.surface).socket:
		# The dot marks the spot; a peg or hollow has no floor space to show.
		_footprint.visible = false
		_grid_lines.visible = false
		return
	var size := _layout.def(held.def).size
	_draw_footprint(turning * root, Vector2(size.x, size.z), reason.is_empty())
	_draw_grid()


## Something for a peg or hollow, with none under the pointer: show it in red
## where it is being carried.
func _show_adrift() -> void:
	var camera := _view.camera()
	var moving: Array[int] = []
	if held.id != 0:
		moving = _layout.subtree(held.id)
	var pose: Variant = _layout.loose_pose(held.def, camera.project_ray_origin(_pointer),
			camera.project_ray_normal(_pointer), moving)
	if pose == null:
		return
	var node: Node3D = _ghost if held.id == 0 else _world.node_of(held.id)
	node.visible = true
	node.global_transform = pose
	_visual(node).position.y = _lift
	_tint_node(node, _tint(Color(BAD, 0.45)))


## A dot on every empty peg or hollow that would take what is in hand, and a
## brighter ring on the one chosen.
func _draw_mounts() -> void:
	var mesh := _mounts.mesh as ImmediateMesh
	mesh.clear_surfaces()
	_mounts.visible = false
	if not _layout.mounted(held.def):
		return
	var moving: Array[int] = []
	if held.id != 0:
		moving = _layout.subtree(held.id)
	var size := _layout.def(held.def).size
	var open := _layout.sockets_for(held.def, moving).filter(
			func(mount: Dictionary) -> bool: return not mount.taken)
	if open.is_empty():
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for mount: Dictionary in open:
		var frame: Transform3D = mount.frame
		var across := frame.basis.x
		var up := frame.basis.y if mount.fixed else frame.basis.z
		var centre := frame.origin + (frame.basis.y * size.y * 0.5 + frame.basis.z * 0.03
				if mount.fixed else Vector3.UP * 0.01)
		var chosen: bool = not placement.is_empty() and placement.owner == mount.owner \
				and placement.surface == mount.surface
		var color := Color(GOOD, 0.95) if chosen else Color(1.0, 0.95, 0.75, 0.85)
		var inner := 0.07 if chosen else 0.0
		var outer := 0.1 if chosen else 0.045
		for index in 20:
			var a := TAU * index / 20.0
			var b := TAU * (index + 1) / 20.0
			var first := across * cos(a) + up * sin(a)
			var second := across * cos(b) + up * sin(b)
			mesh.surface_set_color(color)
			for point: Vector3 in [first * inner, first * outer, second * outer,
					first * inner, second * outer, second * inner]:
				mesh.surface_add_vertex(centre + point)
	mesh.surface_end()
	_mounts.global_transform = Transform3D.IDENTITY
	_mounts.visible = true


func _process(delta: float) -> void:
	if not _view.is_settled():
		return
	_notice_left -= delta
	if _notice_left <= 0.0:
		notice = ""
	if holding():
		_lift = lerpf(_lift, LIFT, 1.0 - exp(-LIFT_RATE * delta))
		_spin = lerpf(_spin, 0.0, 1.0 - exp(-TURN_RATE * delta))
		refresh()
	else:
		_update_hover()
	_update_labels()
	# The controls card covers this line's place.
	_strip.visible = not _view.help_open()
	_swatches.visible = holding() and _swatches.get_child_count() > 0 and not _view.help_open()
	_inside_button.visible = _layout.has_enclosure() and not _view.help_open()
	_label_inside()
	_keep_button.visible = not _view.help_open()
	_touch_row.visible = _view.using_touch() and holding() and not _view.help_open()
	_catalogue.set_touch(_view.using_touch())
	if _layout.inside and not _layout.has_enclosure():
		set_inside(false)


func _update_hover() -> void:
	var found := 0
	# A finger has no hover.
	if not _view.over_ui() and not _view.using_touch():
		var camera := _view.camera()
		found = _layout.pick(camera.project_ray_origin(_pointer), camera.project_ray_normal(_pointer)).get("id", 0)
	if found == hovered:
		return
	_tint_all(null)
	hovered = found
	if hovered != 0:
		_tint_node(_world.node_of(hovered), _tint(Color(1.0, 0.93, 0.7, 0.28)))


func _update_labels() -> void:
	var pad := _view.using_pad()
	if _view.using_touch():
		_touch_labels()
		return
	if not holding():
		_tag.visible = false
		if hovered == 0:
			_strip.text = _view.pad_text("South picks things up  ·  North opens the catalogue") if pad \
					else "Click something to pick it up, or choose below"
		else:
			var pointed := _layout.def(_layout.item(hovered).def).display_name
			_strip.text = (_view.pad_text("%s  ·  South to pick up  ·  West to copy") if pad \
					else "%s  ·  click to pick up  ·  E to copy") % pointed
			if not _layout.inside and _has_shelf(hovered):
				_strip.text += "  ·  View to look inside" if pad else "  ·  I to look inside"
		if _view.browsing():
			_strip.text = _view.pad_text("South to choose  ·  shoulders change tab  ·  East to close")
		_add_messages()
		return
	var where := ""
	if not placement.is_empty():
		var support := _layout.surface(placement.owner, placement.surface)
		where = "  ·  %s the %s" % ["in" if support.kind == &"plant_socket" else "on", support.label]
	var def := _layout.def(held.def)
	var parts: PackedStringArray = [def.display_name + where]
	if not _layout.mounted(held.def):
		parts.append("grid %s (%s)" % ["on" if _grid_on() else "off", "left stick" if pad else "G"])
	if not _hung():
		parts.append("shoulders turn" if pad else ", . or drag to turn")
	if def.finishes.size() > 1:
		parts.append(_view.pad_text("North colour") if pad else "R colour")
	if not placement.is_empty() and placement.owner != BuildLayout.LEVEL and not _layout.inside \
			and _has_shelf(placement.owner):
		parts.append("View looks inside" if pad else "I look inside")
	if pad:
		parts.append(_view.pad_text("West removes"))
	parts.append(_view.pad_text("East to cancel") if pad else "right-click to cancel")
	_strip.text = "  ·  ".join(parts)
	_tag.visible = not _view.over_ui()
	var place_hint := _view.pad_text("South to place") if pad else "Click to place"
	_tag_label.text = place_hint if reason.is_empty() else reason
	_show_tag(Vector2(22, 22))
	_add_messages()


## The tag sits clear of the finger, above the item.
func _touch_labels() -> void:
	if not holding():
		_tag.visible = false
		_strip.text = "Tap something to pick it up, or choose below"
	else:
		var where := ""
		if not placement.is_empty():
			var support := _layout.surface(placement.owner, placement.surface)
			where = "  ·  %s the %s" % ["in" if support.kind == &"plant_socket" else "on", support.label]
		_strip.text = _layout.def(held.def).display_name + where + "  ·  drag to move"
		_tag.visible = true
		_tag_label.text = "Tap Place" if reason.is_empty() else reason
		_tag.reset_size()
		_show_tag(Vector2(-_tag.size.x * 0.5, -80.0))
	_add_messages()


func _show_tag(offset: Vector2) -> void:
	_tag_label.add_theme_color_override("font_color", Color("3f6b2c") if reason.is_empty() else Color("a3352b"))
	_tag.reset_size()
	var screen := get_viewport().get_visible_rect().size
	_tag.position = (_pointer + offset).clamp(Vector2.ZERO, screen - _tag.size)


func _label_inside() -> void:
	var caption := "Show tops" if _layout.inside else "Look inside"
	if _view.using_touch():
		_inside_button.text = caption
	else:
		_inside_button.text = "%s (%s)" % [caption, "View" if _view.using_pad() else "I"]


func _has_shelf(id: int) -> bool:
	return _layout.def(_layout.item(id).def).surfaces.any(
			func(each: BuildSurfaceDef) -> bool: return each.clearance > 0.0)


## Named colour buttons for what is in hand, with the current one marked.
func _update_swatches() -> void:
	for child in _swatches.get_children():
		_swatches.remove_child(child)
		child.queue_free()
	if not holding() or _layout.def(held.def).finishes.size() < 2:
		_swatches.visible = false
		return
	var current := _layout.finish_of(held)
	for finish in _layout.def(held.def).finishes:
		var button := Button.new()
		button.name = "Swatch_" + String(finish.id)
		button.text = finish.label
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", FONT)
		button.add_theme_font_size_override("font_size", 18)
		var chosen := finish == current
		for state: String in ["normal", "hover", "pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = finish.swatch.lightened(0.12) if state == "hover" else finish.swatch
			style.border_color = Color("fff6e4") if chosen else Color("7a5334")
			style.set_border_width_all(5 if chosen else 2)
			style.set_corner_radius_all(12)
			style.set_content_margin_all(9.0)
			button.add_theme_stylebox_override(state, style)
		var ink := Color("3a2417") if finish.swatch.get_luminance() > 0.55 else Color("fff6e4")
		for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(state, ink)
		button.pressed.connect(choose_swatch.bind(finish.id))
		_swatches.add_child(button)
	_swatches.visible = true


## Notices and warnings take the line above the bar.
func _add_messages() -> void:
	if not notice.is_empty():
		_strip.text = notice
	elif not warning.is_empty():
		_strip.text = warning


func _say(message: String) -> void:
	notice = message
	_notice_left = NOTICE_SECONDS


## Show the result of an undo or redo on the item it changed.
func _replay(id: int) -> void:
	if id == 0:
		return
	_tint_all(null)
	if _layout.item(id).is_empty():
		_play(&"remove")
	else:
		for each in _layout.subtree(id):
			_settle(_world.node_of(each))
		_play(&"place")


func _update_buttons() -> void:
	if _undo_button == null:
		return
	_undo_button.disabled = not holding() and not _layout.can_undo()
	_redo_button.disabled = not holding() and not _layout.can_redo()
	_remove_button.disabled = not holding()


## A soft patch under the item. A blocked spot is also crossed through.
func _draw_footprint(pose: Transform3D, size: Vector2, good: bool) -> void:
	var color := GOOD if good else BAD
	var mesh := _footprint.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var half := size * 0.5 + Vector2(0.012, 0.012)
	var corners: Array[Vector3] = [Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y),
			Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y)]
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(mesh, corners, Color(color, 0.3))
	var width := clampf(minf(size.x, size.y) * 0.07, 0.008, 0.03)
	for index in 4:
		_stroke(mesh, corners[index], corners[(index + 1) % 4], width, color)
	if not good:
		_stroke(mesh, corners[0], corners[2], width, color)
		_stroke(mesh, corners[1], corners[3], width, color)
	mesh.surface_end()
	var clear := 0.004
	if placement.owner == BuildLayout.LEVEL:
		clear = 0.016
	_footprint.global_transform = pose.translated(Vector3.UP * clear)
	_footprint.visible = true


## Faint lines on the support while the grid is on.
func _draw_grid() -> void:
	if not _grid_on():
		_grid_lines.visible = false
		return
	_grid_lines.visible = true
	var frame := _layout.surface_frame(placement.owner, placement.surface)
	if _layout.dynamic_ground and placement.owner == BuildLayout.LEVEL:
		frame.origin.y = float(placement.get("ground_y", 0.0))
	_grid_lines.global_transform = frame.translated(
			Vector3.UP * (0.014 if placement.owner == BuildLayout.LEVEL else 0.002))
	var key := "%d/%s" % [placement.owner, placement.surface]
	if _layout.dynamic_ground and placement.owner == BuildLayout.LEVEL:
		key += "/%d/%d" % [floori(placement.at.x / 4.0), floori(placement.at.y / 4.0)]
	if key == _grid_key:
		return
	_grid_key = key
	var area := _layout.surface(placement.owner, placement.surface).area
	if _layout.dynamic_ground and placement.owner == BuildLayout.LEVEL:
		var centre := Vector2(floorf(placement.at.x / 4.0), floorf(placement.at.y / 4.0)) * 4.0
		area = Rect2(centre - Vector2(4, 4), Vector2(12, 12))
	var step := BuildLayout.grid_step(placement.owner)
	var mesh := _grid_lines.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_set_color(Color(1, 1, 1, 0.35))
	var x := ceilf(area.position.x / step) * step
	while x <= area.end.x + 0.0001:
		mesh.surface_add_vertex(Vector3(x, 0, area.position.y))
		mesh.surface_add_vertex(Vector3(x, 0, area.end.y))
		x += step
	var z := ceilf(area.position.y / step) * step
	while z <= area.end.y + 0.0001:
		mesh.surface_add_vertex(Vector3(area.position.x, 0, z))
		mesh.surface_add_vertex(Vector3(area.end.x, 0, z))
		z += step
	mesh.surface_end()


func _quad(mesh: ImmediateMesh, corners: Array[Vector3], color: Color) -> void:
	mesh.surface_set_color(color)
	for index: int in [0, 1, 2, 0, 2, 3]:
		mesh.surface_add_vertex(corners[index])


func _stroke(mesh: ImmediateMesh, from: Vector3, to: Vector3, width: float, color: Color) -> void:
	var side := (to - from).normalized().cross(Vector3.UP) * width * 0.5
	var up := Vector3.UP * 0.001
	_quad(mesh, [from - side + up, to - side + up, to + side + up, from + side + up], color)


func _flat_mesh(mesh_name: String) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = ImmediateMesh.new()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.top_level = true
	instance.visible = false
	add_child(instance)
	return instance


func _visual(node: Node3D) -> Node3D:
	return node.get_node("Visual") as Node3D


## The little drop and bounce when something is set down. Looks only.
func _settle(node: Node3D) -> void:
	var visual := _visual(node)
	visual.position.y = LIFT
	var tween := visual.create_tween()
	tween.tween_property(visual, "position:y", 0.0, SETTLE_SECONDS) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _tint(color: Color) -> StandardMaterial3D:
	if not _tints.has(color):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = color
		_tints[color] = material
	return _tints[color]


func _tint_node(node: Node, material: Material) -> void:
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = material


func _tint_all(material: Material) -> void:
	hovered = 0
	for id in _layout.ids():
		if _world.node_of(id) != null:
			_tint_node(_world.node_of(id), material)


func _play(key: StringName) -> void:
	_players[key].play()


func _on_entered() -> void:
	_pointer = _view.pad_cursor() if _view.using_pad() else get_viewport().get_mouse_position()
	_fit_screen()
	_catalogue.refresh_pictures()
	_ui.visible = true
	set_process(true)


func _on_leaving() -> void:
	cancel(true)
	if _layout.inside:
		set_inside(false)
	_tint_all(null)
	_ui.visible = false
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _ui != null:
		cancel(true)


## A tag beside the pointer and a line above the bar. Neither takes the mouse.
func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 22
	_ui.visible = false
	add_child(_ui)
	_tag = PanelContainer.new()
	_tag.name = "PointerTag"
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("f6ecd6")
	paper.border_color = Color("7a5334")
	paper.set_border_width_all(2)
	paper.set_corner_radius_all(10)
	paper.content_margin_left = 12.0
	paper.content_margin_right = 12.0
	paper.content_margin_top = 4.0
	paper.content_margin_bottom = 4.0
	_tag.add_theme_stylebox_override("panel", paper)
	_tag.visible = false
	_ui.add_child(_tag)
	_tag_label = Label.new()
	_tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_label.add_theme_font_override("font", FONT)
	_tag_label.add_theme_font_size_override("font_size", 20)
	_tag.add_child(_tag_label)
	_strip = Label.new()
	_strip.name = "Strip"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_strip.add_theme_font_override("font", FONT)
	_strip.add_theme_font_size_override("font_size", 19)
	_strip.add_theme_color_override("font_color", Color("fff6e4"))
	_strip.add_theme_color_override("font_outline_color", Color("3a2417"))
	_strip.add_theme_constant_override("outline_size", 6)
	_ui.add_child(_strip)
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_top = -BuildView.BAR_HEIGHT - 34.0
	_strip.offset_bottom = -BuildView.BAR_HEIGHT - 6.0
	_swatches = HBoxContainer.new()
	_swatches.name = "Swatches"
	_swatches.alignment = BoxContainer.ALIGNMENT_CENTER
	_swatches.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swatches.add_theme_constant_override("separation", 8)
	_swatches.visible = false
	_ui.add_child(_swatches)
	_swatches.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_swatches.offset_top = -BuildView.BAR_HEIGHT - 86.0
	_swatches.offset_bottom = -BuildView.BAR_HEIGHT - 40.0
	_inside_button = Button.new()
	_inside_button.name = "LookInside"
	_inside_button.text = "Look inside (I)"
	_inside_button.focus_mode = Control.FOCUS_NONE
	_inside_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_inside_button.add_theme_font_override("font", FONT)
	_inside_button.add_theme_font_size_override("font_size", 18)
	for state: String in ["normal", "hover", "pressed"]:
		var style := paper.duplicate() as StyleBoxFlat
		style.bg_color = Color("fff6e4") if state == "hover" else Color("f6ecd6")
		style.set_content_margin_all(9.0)
		_inside_button.add_theme_stylebox_override(state, style)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_inside_button.add_theme_color_override(state, Color("4a2f22"))
	_inside_button.pressed.connect(func() -> void: set_inside(not _layout.inside))
	_inside_button.visible = false
	_ui.add_child(_inside_button)
	_inside_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_inside_button.offset_left = 12.0
	_inside_button.offset_top = -BuildView.BAR_HEIGHT - 90.0
	_inside_button.offset_bottom = -BuildView.BAR_HEIGHT - 48.0
	# The same paper button, on the other side.
	_keep_button = _inside_button.duplicate(0) as Button
	_keep_button.name = "KeepPlacing"
	_keep_button.text = "Keep placing: off"
	_keep_button.toggle_mode = true
	_keep_button.visible = true
	_keep_button.toggled.connect(func(on: bool) -> void:
		keep_placing = on
		_keep_button.text = "Keep placing: on" if on else "Keep placing: off")
	_ui.add_child(_keep_button)
	_keep_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_keep_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_build_touch_row()


## Finger-sized buttons for what keys and mouse buttons do.
func _build_touch_row() -> void:
	_touch_row = HBoxContainer.new()
	_touch_row.name = "TouchActions"
	_touch_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_touch_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_row.add_theme_constant_override("separation", 12)
	_touch_row.visible = false
	_ui.add_child(_touch_row)
	_touch_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	var actions := [
		["Cancel", Color("8a7a9c"), func() -> void: cancel()],
		["Turn left", Color("9d7350"), func() -> void: turn(-1)],
		["Turn right", Color("9d7350"), func() -> void: turn(1)],
		["Copy", Color("7a8f6a"), func() -> void: copy_held()],
		["Grid", Color("7a8f6a"), toggle_grid],
		["Place", Color("5a9440"), func() -> void: confirm(keep_placing)],
	]
	for action: Array in actions:
		var button := Button.new()
		button.name = String(action[0]).to_pascal_case()
		button.text = action[0]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(124, 60)
		button.add_theme_font_override("font", FONT)
		button.add_theme_font_size_override("font_size", 22)
		for state: String in ["normal", "hover", "pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = (action[1] as Color).darkened(0.12) if state == "pressed" else action[1]
			style.border_color = Color("fff6e4")
			style.set_border_width_all(3)
			style.set_corner_radius_all(16)
			button.add_theme_stylebox_override(state, style)
		for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(state, Color("fff6e4"))
		button.pressed.connect(action[2])
		_touch_row.add_child(button)


## Everything above the bar keeps clear of notches and system bars too.
func _fit_screen() -> void:
	var inset := _view.safe_insets()
	var bar := BuildView.BAR_HEIGHT + inset.w
	_strip.offset_top = -bar - 34.0
	_strip.offset_bottom = -bar - 6.0
	_swatches.offset_top = -bar - 86.0
	_swatches.offset_bottom = -bar - 40.0
	_touch_row.offset_top = -bar - 156.0
	_touch_row.offset_bottom = -bar - 96.0
	_inside_button.offset_left = inset.x + 12.0
	_inside_button.offset_top = -bar - 90.0
	_inside_button.offset_bottom = -bar - 48.0
	_keep_button.offset_left = -inset.z - 200.0
	_keep_button.offset_right = -inset.z - 12.0
	_keep_button.offset_top = -bar - 90.0
	_keep_button.offset_bottom = -bar - 48.0
