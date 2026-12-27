class_name BuildView
extends Node

## The overhead arranging view, with The Sims' camera habits: free pan, orbit,
## tilt and zoom, walls up / cutaway / down, and a top-down toggle. A level calls
## `setup`, then `enter`. Keyboard, mouse, Mac trackpad,
## gamepad (BuildPad) and touch (BuildTouch).

signal entered
## Emitted as the player leaves, before the camera drops back.
signal leaving
signal exited

enum Walls { DOWN, CUTAWAY, UP }

const FONT := preload("res://ui/menu/berry_journal_font.tres")
const SafeArea := preload("res://ui/layout/safe_area.gd")
const MenuTouchPointer := preload("res://ui/hud/menu_touch_pointer.gd")
const FIRST_YAW := PI * 0.25 # From the south-east, looking north-west.
const FIRST_PITCH := deg_to_rad(55.0)
const MIN_PITCH := deg_to_rad(25.0)
const TOP_PITCH := deg_to_rad(89.5)
const LIFT_SECONDS := 0.35
## A gentle lens: enough depth that panning reads as travelling over the floor.
const VIEW_FOV := 30.0
const MIN_SIZE := 2.2
const ZOOM_STEP := 0.88
const KEY_ZOOM_RATE := 1.6 # Natural-log units per second.
const PAN_SPEED := 0.85 # Screen heights of floor per second.
## How far past the plot the middle of the view may go.
const PAN_MARGIN := 2.0
const ORBIT_PER_PIXEL := 0.008
const TILT_PER_PIXEL := 0.005
const KEY_TURN := PI * 0.25
const FOLLOW_RATE := 16.0
## A right press that moves less than this is a click, not a drag.
const CLICK_SLOP := 6.0
## Mouse travel that takes control back from a gamepad.
const MOUSE_TAKEOVER := 60.0
const BAR_HEIGHT := 168.0
const WALL_NAMES: PackedStringArray = ["Walls down", "Walls cutaway", "Walls up"]
const CONTROLS := [
	["Move", "W A S D, arrows, or hold right-click and drag"],
	["Rotate and tilt", "Hold the mouse wheel (or Ctrl + right-click) and drag"],
	["Turn the view 45°", ",  and  .  with empty hands"],
	["Zoom", "Mouse wheel, or Z / X"],
	["Walls up / down", "Home / End   (Mac laptop: Fn + ← / →)"],
	["Top-down view", "T"],
	["Pick up / set down", "Left click"],
	["Turn what you hold", ",  and  .   or press and drag"],
	["Put it back", "Right click or Esc"],
	["Grid on / off", "G, or hold Alt to place freely"],
	["Next colour", "R, or click a colour name"],
	["Look inside a cabinet", "I"],
	["Keep placing", "Shift + click"],
	["Copy (eyedropper)", "Point at something and press E"],
	["Remove what you hold", "K, Delete or Backspace"],
	["Undo / redo", "Ctrl or Cmd + Z / Y"],
	["Finish", "Esc or Done"],
]
const PAD_CONTROLS := [
	["Move the cursor", "Left stick (the view follows at the edges)"],
	["Rotate and tilt", "Right stick"],
	["Zoom", "Triggers"],
	["Pick up / set down", "South"],
	["Put it back, or finish", "East"],
	["Turn what you hold", "Shoulders (with empty hands they turn the view)"],
	["Catalogue and buttons", "North with empty hands"],
	["Next colour", "North while holding"],
	["Copy / remove", "West: copy with empty hands, remove while holding"],
	["Undo / redo", "D-pad left / right"],
	["Walls up / down", "D-pad up / down"],
	["Grid on / off", "Left stick click"],
	["Top-down view", "Right stick click"],
	["Look inside a cabinet", "View button"],
	["This card", "Menu button"],
]
const TOUCH_CONTROLS := [
	["Pick something up", "Tap it, or tap a card below"],
	["Move what you hold", "Drag it, or tap where it should go"],
	["Set it down", "Place"],
	["Turn, copy, grid", "The buttons above the bar"],
	["Put it back", "Cancel"],
	["Move the view", "Drag with one finger"],
	["Zoom", "Pinch"],
	["Rotate the view", "Twist two fingers"],
	["Tilt the view", "Slide two fingers up or down"],
	["Finish", "Done"],
]

var active := false
var focus := Vector3.ZERO
var view_size := 10.0
var yaw := FIRST_YAW
var pitch := FIRST_PITCH
var walls := Walls.CUTAWAY
## Optional handler for objects (a Builder). Offered input before the camera.
var tool: Builder

var _runner: Node3D
var _touch_hud: TouchControlsHUD
var _bounds := Rect2()
var _cutaway_root: Node
var _camera: Camera3D
var _return_camera: Camera3D
var _ui: CanvasLayer
var _walls_button: Button
var _help: Control
var _help_grid: GridContainer
var _hint: HudInputHint
var _pad: BuildPad
var _touch: BuildTouch
var _bar: PanelContainer
var _lift := 0.0
var _lift_target := 0.0
var _shown_yaw := FIRST_YAW
var _shown_pitch := FIRST_PITCH
var _pitch_before_top := FIRST_PITCH
var _framed := false
var _orbiting := false
var _panning := false
var _right_travel := 0.0
var _mouse_travel := 0.0
var _shelf_slot: MarginContainer
var _edit_column: VBoxContainer


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "BuildCamera"
	_camera.far = 600.0
	add_child(_camera)
	_hint = HudInputHint.new()
	_hint.name = "InputHint"
	add_child(_hint)
	_build_ui()
	_pad = BuildPad.new()
	_pad.name = "Pad"
	add_child(_pad)
	_pad.setup(self)
	_touch = BuildTouch.new()
	_touch.name = "Touch"
	add_child(_touch)
	_touch.setup(self)
	_hint.mode_changed.connect(_fill_help)
	set_process(false)
	set_process_input(false)


func setup(runner: Node3D, touch_hud: TouchControlsHUD,
		bounds: Rect2, cutaway_root: Node) -> void:
	_runner = runner
	_touch_hud = touch_hud
	_bounds = bounds
	_cutaway_root = cutaway_root


## Start the view around a point in a large world, at its actual elevation.
func focus_on(point: Vector3) -> void:
	_bounds = Rect2(Vector2(point.x, point.z) - Vector2(24, 24), Vector2(48, 48))
	focus = point
	view_size = 8.0
	_framed = true


func is_settled() -> bool:
	return active and _lift >= 1.0


func camera() -> Camera3D:
	return _camera


func help_open() -> bool:
	return _help.visible


## A resting mouse must not count while a gamepad or finger is in charge.
func over_ui() -> bool:
	return not using_pad() and not using_touch() and get_viewport().gui_get_hovered_control() != null


## True while the last input was a finger on the screen.
func using_touch() -> bool:
	return _hint.mode == HudInputHint.Mode.TOUCH


## Whether a finger here is on the bar or a button, not on the room.
func over_buttons(at: Vector2) -> bool:
	if _bar.get_global_rect().has_point(at):
		return true
	if _help.visible and _help.get_global_rect().has_point(at):
		return true
	return bar_buttons().any(func(button: Button) -> bool: return button.get_global_rect().has_point(at))


## Bring a new item from the catalogue into sight.
func present_item() -> void:
	if using_touch():
		_touch.present()


## How far the screen's usable area is in from each edge: left, top, right, bottom.
func safe_insets() -> Vector4:
	var screen := get_viewport().get_visible_rect()
	var safe := SafeArea.view_bounds(get_viewport())
	return Vector4(maxf(safe.position.x - screen.position.x, 0.0), maxf(safe.position.y - screen.position.y, 0.0),
			maxf(screen.end.x - safe.end.x, 0.0), maxf(screen.end.y - safe.end.y, 0.0))


## True while the last input came from a gamepad.
func using_pad() -> bool:
	return _hint.mode == HudInputHint.Mode.CONTROLLER


## Gamepad hints, naming the buttons of the player's own controller setup.
func pad_text(text: String) -> String:
	return _hint.pad_text(text)


func browsing() -> bool:
	return _pad.browsing


## Where the gamepad cursor is.
func pad_cursor() -> Vector2:
	return _pad.cursor


func toggle_help() -> void:
	_help.visible = not _help.visible


## Every button a gamepad or finger can reach: the bar and any floating above it.
func bar_buttons() -> Array[Button]:
	var found: Array[Button] = []
	var layers: Array[Node] = [_ui]
	if tool != null:
		layers.append(tool.ui())
	for layer in layers:
		for node in layer.find_children("*", "Button", true, false):
			var button := node as Button
			if button.is_visible_in_tree() and not button.disabled:
				found.append(button)
	return found


## Put the catalogue in the middle of the bar.
func set_shelf(shelf: Control) -> void:
	_shelf_slot.add_child(shelf)


func add_edit_button(caption: String, pressed: Callable) -> Button:
	var button := _button(_edit_column, caption, Color("8a7a9c"))
	button.pressed.connect(pressed)
	return button


func enter() -> void:
	if active or _runner == null:
		return
	_return_camera = get_viewport().get_camera_3d()
	if _return_camera == null:
		return
	active = true
	_lift = 0.0
	_lift_target = 1.0
	_release_drags()
	_pad.release()
	_pad.centre()
	_touch.stop()
	_fit_screen()
	_shown_yaw = yaw
	_shown_pitch = pitch
	if not _framed:
		frame_plot()
		_framed = true
	_set_runner_modal(true)
	_apply_cutaway(true)
	_apply_camera()
	_camera.make_current()
	_ui.visible = true
	set_process(true)
	set_process_input(true)
	entered.emit()


func leave() -> void:
	if not active or _lift_target <= 0.0:
		return
	_lift_target = 0.0
	_release_drags()
	_pad.stop()
	_touch.stop()
	leaving.emit()
	_ui.visible = false
	_apply_cutaway(false)


func turn(radians: float) -> void:
	yaw = wrapf(yaw + radians, -PI, PI)


func orbit(pixels: Vector2) -> void:
	turn(-pixels.x * ORBIT_PER_PIXEL)
	pitch = clampf(pitch + pixels.y * TILT_PER_PIXEL, MIN_PITCH, TOP_PITCH)


func toggle_top_down() -> void:
	if pitch >= TOP_PITCH - 0.01:
		pitch = _pitch_before_top
	else:
		_pitch_before_top = pitch
		pitch = TOP_PITCH


func set_walls(mode: int) -> void:
	walls = clampi(mode, Walls.DOWN, Walls.UP) as Walls
	_walls_button.text = WALL_NAMES[walls]
	_apply_cutaway(active and _lift_target > 0.0)


## Centre the whole plot above the bottom bar.
func frame_plot() -> void:
	var seen := _seen_extents()
	view_size = _fit_size()
	var centre := seen.get_center()
	var right := _basis_for(yaw, pitch).x
	var forward := Vector3.UP.cross(right)
	# Looking a little below the plot's middle lifts it clear of the bar.
	var up := centre.y - view_size * _bar_fraction() * 0.5
	focus = right * centre.x + forward * (up / sin(pitch))
	_apply_camera()


func zoom_by(factor: float, screen_point: Vector2) -> void:
	var before := _ground_point(screen_point)
	view_size = clampf(view_size * factor, MIN_SIZE, _fit_size() * 1.15)
	_apply_camera()
	_move_focus(before - _ground_point(screen_point))


## Move the view so the ground appears to slide against `pixels`, as a drag does.
func pan_screen(pixels: Vector2) -> void:
	_pan(pixels, 1.0 / sin(_shown_pitch))


## Move across the floor by the same distance in every direction, as keys do.
func pan_floor(pixels: Vector2) -> void:
	_pan(pixels, 1.0)


func _pan(pixels: Vector2, depth: float) -> void:
	var per_pixel := view_size / get_viewport().get_visible_rect().size.y
	var right := _basis_for(_shown_yaw, _shown_pitch).x
	var forward := Vector3.UP.cross(right)
	_move_focus((right * pixels.x - forward * pixels.y * depth) * per_pixel)


## Stops at the limit without changing heading: clamping each axis alone would
## slide the view along the edge, off the line the player asked for.
func _move_focus(delta: Vector3) -> void:
	var limit := _bounds.grow(PAN_MARGIN)
	var share := minf(_share(focus.x, delta.x, limit.position.x, limit.end.x),
			_share(focus.z, delta.z, limit.position.y, limit.end.y))
	focus += Vector3(delta.x, 0.0, delta.z) * share
	_apply_camera()


## The fraction of `step` that fits between `from` and the limit it heads for.
func _share(from: float, step: float, low: float, high: float) -> float:
	if is_zero_approx(step):
		return 1.0
	return clampf(((high if step > 0.0 else low) - from) / step, 0.0, 1.0)


func _basis_for(view_yaw: float, view_pitch: float) -> Basis:
	return Basis(Vector3.UP, view_yaw) * Basis(Vector3.RIGHT, -view_pitch)


func _bar_fraction() -> float:
	return BAR_HEIGHT / maxf(get_viewport().get_visible_rect().size.y, 1.0)


## The plot's rectangle as the camera sees it, in metres.
func _seen_extents() -> Rect2:
	var inverse := _basis_for(yaw, pitch).inverse()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for x: float in [_bounds.position.x, _bounds.end.x]:
		for z: float in [_bounds.position.y, _bounds.end.y]:
			var tops: Array[float] = [0.0, 2.4 if z < 0.0 else 1.0]
			for y in tops:
				var seen := inverse * Vector3(x, y, z)
				low = low.min(Vector2(seen.x, seen.y))
				high = high.max(Vector2(seen.x, seen.y))
	return Rect2(low, high - low)


func _fit_size() -> float:
	var seen := _seen_extents()
	var screen := get_viewport().get_visible_rect().size
	var tall := seen.size.y / (1.0 - _bar_fraction())
	var wide := seen.size.x * screen.y / maxf(screen.x, 1.0)
	# The extra covers the near edge, which a lens with depth draws larger.
	return maxf(tall, wide) * 1.18


func _ground_point(screen_point: Vector2) -> Vector3:
	var origin := _camera.project_ray_origin(screen_point)
	var direction := _camera.project_ray_normal(screen_point)
	if absf(direction.y) < 0.001:
		return focus
	return origin - direction * ((origin.y - focus.y) / direction.y)


func _apply_camera() -> void:
	if not active:
		return
	var eased := smoothstep(0.0, 1.0, _lift)
	var basis := _basis_for(_shown_yaw, _shown_pitch)
	# Blend by what is framed (focus, height, lens) so the lift ends without a pop.
	var start := _return_camera.global_transform
	var visitor := Vector3.ZERO
	if _runner is ChibiPlayer:
		var player := _runner as ChibiPlayer
		visitor = player.get_read_view().get_world_position()
	var start_distance := maxf(start.origin.distance_to(visitor + Vector3.UP * 0.8), 0.5)
	var start_focus := start.origin - start.basis.z * start_distance
	var start_height := 2.0 * start_distance * tan(deg_to_rad(_return_camera.fov) * 0.5)
	var fov := lerpf(_return_camera.fov, VIEW_FOV, eased)
	var height := lerpf(start_height, view_size, eased)
	var turned := Basis(start.basis.get_rotation_quaternion().slerp(basis.get_rotation_quaternion(), eased))
	var distance := height / (2.0 * tan(deg_to_rad(fov) * 0.5))
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = fov
	_camera.global_transform = Transform3D(turned, start_focus.lerp(focus, eased) + turned.z * distance)


func _process(delta: float) -> void:
	_lift = move_toward(_lift, _lift_target, delta / LIFT_SECONDS)
	if _lift <= 0.0 and _lift_target <= 0.0:
		_finish_leaving()
		return
	var follow := 1.0 - exp(-FOLLOW_RATE * delta)
	_shown_yaw = lerp_angle(_shown_yaw, yaw, follow)
	_shown_pitch = lerpf(_shown_pitch, pitch, follow)
	if is_settled() and not (Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)):
		# On a gamepad the left stick moves the cursor instead.
		var move := Vector2.ZERO if using_pad() \
				else Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		if not move.is_zero_approx():
			pan_floor(move * PAN_SPEED * delta * get_viewport().get_visible_rect().size.y)
		var zoom := float(Input.is_physical_key_pressed(KEY_X)) - float(Input.is_physical_key_pressed(KEY_Z))
		if not is_zero_approx(zoom):
			zoom_by(exp(zoom * KEY_ZOOM_RATE * delta), get_viewport().get_visible_rect().size * 0.5)
	if is_settled() and _lift_target > 0.0:
		_pad.tick(delta)
		_touch.tick()
	if _lift_target > 0.0:
		_apply_cutaway(true)
	_apply_camera()


func _input(event: InputEvent) -> void:
	# All gamepad input belongs to the pad, so no menu action also sees it.
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		var pushed := event is InputEventJoypadMotion \
				and absf((event as InputEventJoypadMotion).axis_value) > BuildPad.DEADZONE
		if pushed:
			_hint.use(HudInputHint.Mode.CONTROLLER)
		if pushed or event is InputEventJoypadButton:
			_mouse_travel = 0.0
		if _lift_target > 0.0:
			_pad.handle(event)
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		# The project also makes touches out of mouse clicks; those are the mouse's.
		if event.device != InputEvent.DEVICE_ID_EMULATION and _lift_target > 0.0:
			get_viewport().set_input_as_handled()
			_touch.handle(event)
		return
	# A finger on a button arrives again as a stand-in mouse; only the button wants it.
	if event is InputEventMouse and (event.device == InputEvent.DEVICE_ID_EMULATION \
			or MenuTouchPointer.is_forwarded_event(event)):
		return
	# Taking up the mouse again hands control back to it. A bump or a cursor
	# jump is one event, so it takes several to count.
	if event is InputEventMouseMotion and using_pad():
		_mouse_travel += minf((event as InputEventMouseMotion).relative.length(), MOUSE_TAKEOVER / 3.0)
		if _mouse_travel >= MOUSE_TAKEOVER:
			_hint.use(HudInputHint.Mode.KEYBOARD)
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_back()
		return
	if _lift_target <= 0.0:
		return
	if tool != null and tool.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		_key_input(event as InputEventKey)
	elif event is InputEventMouseButton:
		_button_input(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_right_travel += motion.relative.length()
		if _orbiting:
			orbit(motion.relative)
		elif _panning and is_settled():
			pan_screen(-motion.relative)
	elif event is InputEventMagnifyGesture and is_settled():
		var pinch := event as InputEventMagnifyGesture
		zoom_by(1.0 / maxf(pinch.factor, 0.01), pinch.position)
	elif event is InputEventPanGesture and is_settled():
		pan_screen((event as InputEventPanGesture).delta * 18.0)


## Esc, or a phone's Back: close the card, put the item back, then finish.
func _back() -> void:
	if _help.visible:
		_help.visible = false
	elif tool != null and tool.holding():
		tool.cancel()
	else:
		leave()


func _key_input(key: InputEventKey) -> void:
	if not key.pressed or key.ctrl_pressed or key.meta_pressed:
		return
	var handled := true
	match key.physical_keycode:
		KEY_HOME:
			set_walls(walls + 1)
		KEY_END:
			set_walls(walls - 1)
		KEY_T:
			if not key.echo:
				toggle_top_down()
		KEY_COMMA:
			turn(-KEY_TURN)
		KEY_PERIOD:
			turn(KEY_TURN)
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _button_input(button: InputEventMouseButton) -> void:
	# Releases always end a drag, even over the bar.
	if button.button_index == MOUSE_BUTTON_MIDDLE:
		_orbiting = button.pressed and not over_ui()
		return
	if button.button_index == MOUSE_BUTTON_RIGHT:
		if not button.pressed:
			# A right click that did not drag puts the held item back.
			if (_panning or _orbiting) and _right_travel < CLICK_SLOP and tool != null:
				tool.cancel()
			_release_drags()
		elif not over_ui():
			_right_travel = 0.0
			_orbiting = button.ctrl_pressed
			_panning = not button.ctrl_pressed
		return
	if button.pressed and is_settled() and not over_ui() \
			and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		get_viewport().set_input_as_handled()
		zoom_by(ZOOM_STEP if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP, button.position)


func _release_drags() -> void:
	_orbiting = false
	_panning = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _pad != null:
		_release_drags()
		_pad.release()
		_touch.release()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and active:
		_back()


func _finish_leaving() -> void:
	active = false
	set_process(false)
	set_process_input(false)
	if is_instance_valid(_return_camera):
		_return_camera.make_current()
	_set_runner_modal(false)
	exited.emit()


func _set_runner_modal(modal: bool) -> void:
	if is_instance_valid(_touch_hud):
		_touch_hud.set_world_modal(modal, true)
	elif _runner is ChibiPlayer:
		(_runner as ChibiPlayer).set_controls_enabled(not modal)


## The roof always clears while building. Walls follow the chosen mode, and in
## cutaway the ones facing the camera drop. Collision is untouched.
func _apply_cutaway(building: bool) -> void:
	if _cutaway_root == null:
		return
	var toward_camera := Vector3(sin(yaw), 0.0, cos(yaw))
	for node in get_tree().get_nodes_in_group(&"build_cutaway"):
		if not _cutaway_root.is_ancestor_of(node):
			continue
		var outward: Vector3 = node.get_meta(&"outward", Vector3.ZERO)
		var full := node.get_node_or_null("Full") as Node3D
		if full == null:
			(node as Node3D).visible = not building
			continue
		var cut := building and (walls == Walls.DOWN \
				or (walls == Walls.CUTAWAY and outward.dot(toward_camera) > 0.1))
		full.visible = not cut
		(node.get_node("Stub") as Node3D).visible = cut


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 21
	_ui.visible = false
	add_child(_ui)
	var panel := PanelContainer.new()
	_bar = panel
	panel.name = "Bar"
	panel.add_theme_stylebox_override("panel", _paper(Color("f6ecd6"), 0))
	_ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -BAR_HEIGHT
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	margin.add_child(row)
	panel.add_child(margin)
	# Editing on the left, the catalogue in the middle, the view on the right.
	_edit_column = _column(row)
	row.add_child(VSeparator.new())
	_shelf_slot = MarginContainer.new()
	_shelf_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shelf_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_shelf_slot)
	row.add_child(VSeparator.new())
	var view_column := _column(row)
	var controls := _button(view_column, "Controls", Color("7a8f6a"))
	controls.pressed.connect(toggle_help)
	_walls_button = _button(view_column, WALL_NAMES[walls], Color("9d7350"))
	_walls_button.pressed.connect(func() -> void: set_walls((walls + 1) % WALL_NAMES.size()))
	_button(view_column, "Done", Color("a84e64")).pressed.connect(leave)
	_help = _build_help()


func _column(parent: Node) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 6)
	parent.add_child(column)
	return column


func _button(parent: Node, caption: String, color: Color) -> Button:
	var button := Button.new()
	button.name = caption.to_pascal_case()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(112, 44)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 18)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var tone := color.lightened(0.1) if state == "hover" else color
		var style := _paper(Color(tone, 0.4) if state == "disabled" else tone, 14)
		style.content_margin_left = 14.0
		style.content_margin_right = 14.0
		button.add_theme_stylebox_override(state, style)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color("fff6e4"))
	button.add_theme_color_override("font_disabled_color", Color("fff6e4"))
	parent.add_child(button)
	return button


## Keep the bar clear of notches and system bars.
func _fit_screen() -> void:
	var inset := safe_insets()
	_bar.offset_left = inset.x
	_bar.offset_right = -inset.z
	_bar.offset_top = -BAR_HEIGHT - inset.w
	_bar.offset_bottom = -inset.w


## The reminder card behind the Controls button.
func _build_help() -> Control:
	var panel := PanelContainer.new()
	panel.name = "ControlsCard"
	var style := _paper(Color("f6ecd6"), 16)
	style.set_content_margin_all(12.0)
	panel.add_theme_stylebox_override("panel", style)
	panel.visible = false
	var grid := GridContainer.new()
	_help_grid = grid
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 1)
	panel.add_child(grid)
	_ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(BAR_HEIGHT) + 12)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help = panel
	_fill_help()
	return panel


## The card lists the controls for whatever is in the player's hands.
func _fill_help() -> void:
	for child in _help_grid.get_children():
		_help_grid.remove_child(child)
		child.queue_free()
	var rows := CONTROLS
	if using_pad():
		rows = PAD_CONTROLS
	elif using_touch():
		rows = TOUCH_CONTROLS
	for row: Array in rows:
		for column in 2:
			var label := Label.new()
			label.text = pad_text(row[column]) if using_pad() else row[column]
			label.add_theme_font_override("font", FONT)
			label.add_theme_font_size_override("font_size", 17)
			label.add_theme_color_override("font_color", Color("a84e64") if column == 0 else Color("4a2f22"))
			_help_grid.add_child(label)
	# Collapse to its anchor; it grows from there to fit the new rows.
	_help.offset_left = 0.0
	_help.offset_right = 0.0
	_help.offset_top = -BAR_HEIGHT - 12.0
	_help.offset_bottom = -BAR_HEIGHT - 12.0


func _paper(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color("7a5334")
	style.set_border_width_all(3)
	style.set_corner_radius_all(radius)
	return style
