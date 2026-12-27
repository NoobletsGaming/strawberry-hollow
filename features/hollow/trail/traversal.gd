extends Node3D
## A walk north from the meeting. All heights and distances are in the
## enlarged clearing frame. The opening's Chibi remains the motion authority.

signal vine_reached
signal vine_ready
signal crossed(kind: StringName)
signal missed(kind: StringName)
signal arrived

const BRANCH := preload("res://features/stations/balance/beam/parkour_balance_beam.tscn")
const VINE := preload("res://features/stations/swing/parkour_rope_swing.tscn")
const STREAM := preload("res://features/water/water_body_3d.tscn")
const WOOD := preload("res://features/hollow/trail/motion/living_bridge.gd")
const SHELF_HEIGHT := 2.20
const WATERLINE := 0.48
const OPEN_TIME := 0.74
const ANCHOR := Vector3(0.0, 5.30, -22.45)
const CHECKPOINTS := [
	Vector3(0.0, 0.045, 0.0), Vector3(0.0, 2.24, -8.24),
	Vector3(0.0, 2.24, -16.15), Vector3(0.0, 2.24, -28.5)
]


## A paused Journal suspends physics. Tight fingers should resume where they
## were. Normal scripted handoffs release the entire contact.
class TrailStations extends ChibiStationInteractor:
	var hud: TouchControlsHUD
	var can_reach := false
	var on_deck := false
	var grip_armed := false

	# A tap on the near bank frees the right thumb for Jump. Holding Grip
	# still works as in the Gym. A catch, miss, retry or pause ends the tap.
	func _input(event: InputEvent) -> void:
		super._input(event)
		if can_reach and event.is_pressed() and not event.is_echo():
			if event is InputEventKey and event.location == KEY_LOCATION_LEFT \
					and (event.physical_keycode == KEY_SHIFT or event.keycode == KEY_SHIFT):
				grip_armed = true
			elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_SHOULDER:
				grip_armed = true

	func set_touch_perch_hold(held: bool) -> void:
		super.set_touch_perch_hold(held)
		if held and can_reach:
			grip_armed = true

	func is_grip_hold_pressed() -> bool:
		return not on_deck and (grip_armed or super.is_grip_hold_pressed())

	func _clear_adapter_input() -> void:
		super._clear_adapter_input()
		grip_armed = false

	func set_controls_enabled(active: bool) -> void:
		if not active and is_instance_valid(hud) and hud.menu_open:
			_clear_input()
			set_process_input(false)
			return
		super.set_controls_enabled(active)


var local_feet := Vector3.ZERO
var distance_along := 0.0
var grounded := false
var on_shore := false
var vine_free := false
var has_climbed := false
var has_balanced := false
var has_swung := false
var misses := 0
var retry_enabled := true
var bridge_ready := false
var swing: ParkourRopeSwing
var stations: TrailStations
var beam: ParkourBalanceBeam
var water: WaterBody3D

var _opening: Node
var _player: ChibiPlayer
var _body: ShCharacter3D
var _hud: TouchControlsHUD
var _traversal: ShTraversalController
var _adapter: ChibiWaterAdapter
var _wood: WOOD
var _old_priority: NodePath
var _old_limit: CollisionShape3D
var _edges: StaticBody3D
var _hearth: CollisionShape3D
var _east: CollisionShape3D
var east_open := false
var bend_open := false
var _bend: CollisionShape3D
var east_waypoint := Vector3.ZERO
var _walking := false
var _checkpoint := 0
var _unwind := -1.0
var _reached := false
var _at_tree := false
var _mantling := false
var _on_beam := false
var _in_swing := false
var _last_miss := &""
var _camera_rest := Basis.IDENTITY
var _shoulder := 0.0
var _profile := 0.0
var _beside := 0.0
# The garden shares the same spring arm. The camera can look round the
# hood while the player remains free to turn, zoom or leave the patch.
var plant_mark := Vector3.INF
var _tending := 0.0
var _side_by_side := 1.0


func setup(opening: Node) -> void:
	_opening = opening
	_player = opening.adaptive_actor.player
	# Compose the shot after ChibiPlayer has applied the player's look.
	process_priority = _player.process_priority + 1
	_body = _player.chibi
	_hud = opening.adaptive_actor.hud
	_traversal = _body.get_node("TraversalController") as ShTraversalController
	global_transform = Transform3D(Basis.IDENTITY, opening.meeting._seat)
	_build_banks()
	beam = BRANCH.instantiate() as ParkourBalanceBeam
	beam.name = "MossCrossing"
	beam.position = Vector3(0, SHELF_HEIGHT, -10)
	beam.beam_length = 5.5
	beam.beam_radius = 0.14
	beam.show_default_mesh = false
	add_child(beam)
	swing = VINE.instantiate() as ParkourRopeSwing
	swing.name = "Honeysuckle"
	swing.position = ANCHOR
	swing.enabled = false
	swing.hide()
	add_child(swing)
	_wood = WOOD.new()
	add_child(_wood)
	_wood.setup(beam, swing)
	_build_water()


func enable() -> void:
	if _walking:
		return
	_walking = true
	# Open only the north wall of the original study. Its mesh and all other
	# planted boundaries stay in place for the return view.
	for child in _opening.bank._limits.get_children():
		var wall := child as CollisionShape3D
		if wall and not wall.disabled and absf(to_local(wall.global_position).z + 14.0) < 0.05:
			_old_limit = wall
			wall.disabled = true
			break
	var controls := TrailStations.new()
	controls.name = "StationInteractor"
	controls.hud = _hud
	controls.character_path = NodePath("../Chibi")
	_player.add_child(controls)
	stations = controls
	stations.station_entered.connect(_station_entered)
	_old_priority = _traversal.external_priority_owner_path
	_traversal.external_priority_owner_path = _traversal.get_path_to(stations)
	_adapter = ChibiWaterAdapter.new()
	add_child(_adapter)
	_adapter.bind(_body, _body.get_node("AnimationPresenter") as ChibiAnimationPresenter,
		_player, _busy, _traversal)
	_player.camera_arm.add_excluded_object(_edges.get_rid())
	_camera_rest = _player.camera.basis
	_body.rotation.y = 0.0
	_opening._enable_runner()
	_hud.set_touch_visible(_hud.touch_visible)
	_player.orient_camera_to(global_transform)
	_read_feet()


func _busy() -> bool:
	return stations.has_active_station() or _traversal.is_traversal_active()


func _station_entered(mode: ParkourStationOffer.Mode, _support: ParkourStationSupport) -> void:
	if mode == ParkourStationOffer.Mode.BALANCE_BEAM:
		_on_beam = true
	elif mode == ParkourStationOffer.Mode.ROPE_SWING:
		_in_swing = true
		stations.grip_armed = false


func _read_feet() -> void:
	local_feet = to_local(_body.global_position)
	distance_along = -local_feet.z
	grounded = _body.is_on_floor() and not _body.is_external_control_active()
	on_shore = grounded and distance_along >= 26.70 and local_feet.y >= 2.15


func _process(delta: float) -> void:
	if not _walking or _opening._is_paused() or not _player.camera.current:
		return
	# The attachment stays on the runner. The arm itself takes the new
	# sightline, so its normal collision sweep and player zoom still apply.
	# Only the displayed orbit changes. Forward remains the player's heading.
	var d := distance_along
	var bank := smoothstep(0.58, 2.02, local_feet.y)
	bank *= 1.0 - smoothstep(1.33, 2.30, absf(local_feet.x))
	var approach := smoothstep(10.6, 14.65, d) * (1.0 - smoothstep(25.2, 30.65, d))
	var arc := 1.0 if _in_swing else smoothstep(16.65, 21.25, d)
	var weight := 1.0 - exp(-8.5 * delta)
	_shoulder = lerpf(_shoulder, approach * bank, weight)
	_profile = lerpf(_profile, approach * bank * arc, weight)
	# Near the little shelter, see round the edge of Chibi’s hood.
	# The user can look either way, and walking back clears this bias.
	var shelter := Vector2(15.88 - local_feet.x, -32.1 - local_feet.z)
	var align := absf(angle_difference(_player._display_yaw, atan2(-shelter.x, -shelter.y)))
	var see_bed := (1.0 - smoothstep(1.55, 3.69, shelter.length())) * smoothstep(0.50, 1.05, shelter.x)
	see_bed *= (1.0 - smoothstep(0.30, 0.84, align)) * smoothstep(-0.91, -0.32, _player._display_pitch)
	_beside = lerpf(_beside, see_bed, weight)
	var nearby := 0.0
	if plant_mark.is_finite() and grounded:
		var roots := plant_mark - local_feet
		roots.y = 0.0
		var offset := angle_difference(_player._display_yaw, atan2(-roots.x, -roots.z))
		if _tending < 0.035:
			_side_by_side = -1.0 if offset > 0.15 else 1.0
		nearby = (1.0-smoothstep(0.93,1.69,roots.length())) * (1.0-smoothstep(0.12,0.91,absf(offset)))
		nearby *= smoothstep(-1.16,-0.75,_player._display_pitch) * (1.0-smoothstep(0.02,0.52,_player._display_pitch))
	_tending = lerpf(_tending,nearby,1.0-exp(-5.8*delta))
	if _shoulder < 0.0001 and _beside < 0.0001 and _tending < 0.0001:
		_player.camera.basis = _camera_rest
		return

	var yaw := _player._display_yaw
	var pitch := _player._display_pitch
	# Keep the trail in view as Pip unties the knot. On the arc, open up
	# to see both the grip and the space ahead of the release. Widen the
	# falloff with the orbit so manual look never reverses direction.
	var orbit := deg_to_rad(22.0) * _shoulder + deg_to_rad(44.0) * _profile
	var facing := 1.0 - smoothstep(0.0, 1.32 + orbit, absf(yaw))
	facing *= 1.0 - smoothstep(0.22, 0.90, absf(pitch + 0.22))
	orbit *= facing
	var lift := deg_to_rad(2.5) * (_shoulder - _profile) * facing
	var lead := deg_to_rad(6.0) * _shoulder * facing
	orbit += deg_to_rad(31.5) * _beside
	lead += deg_to_rad(6.1) * _beside
	lift -= deg_to_rad(2.9) * _beside
	orbit += deg_to_rad(48.5) * _tending * _side_by_side
	lead += deg_to_rad(7.25) * _tending * _side_by_side
	lift -= deg_to_rad(9.5) * _tending
	var arm := _player.camera_arm
	arm.global_rotation = Vector3(pitch + lift, yaw + orbit, 0.0)
	var view := Basis.from_euler(Vector3(pitch + lift, yaw + orbit - lead, 0.0))
	_player.camera.basis = arm.global_basis.inverse() * view * _camera_rest


func _clear_view() -> void:
	_shoulder = 0.0
	_profile = 0.0
	_beside = 0.0
	_tending = 0.0
	plant_mark = Vector3.INF
	_player.camera.basis = _camera_rest
	_player.camera_arm.global_rotation = Vector3(_player._display_pitch, _player._display_yaw, 0.0)


func free_vine() -> void:
	if not vine_free and _unwind < 0.0:
		_unwind = 0.0


func vine_grip() -> Vector3:
	return swing.get_connector_world() if vine_free else _wood.knot_position()


func advance(delta: float) -> void:
	if not _walking or delta <= 0.0 or _opening._is_paused():
		return
	_read_feet()
	# Walking the new deck never engages the midstream vine. A jump or
	# leaving it returns normal grip control without an old latched tap.
	stations.on_deck = bridge_ready and grounded and local_feet.y > 2.12 \
		and absf(local_feet.x+1.28) < 0.64 and distance_along >= 18.5 and distance_along <= 27.15
	stations.can_reach = not stations.on_deck and distance_along >= 15.30 and distance_along < 23.4 \
		and local_feet.y > 1.35 and not stations.has_active_station()
	if not stations.can_reach:
		stations.grip_armed = false
	# A full-speed approach needs Pip's whole turn and tug before the lip.
	# Starting on the last half of the branch gives her nearly two seconds.
	if not _reached and _on_beam and stations.has_balance_footing() and distance_along >= 12.45:
		_reached = true
		vine_reached.emit()
	if _unwind >= 0.0 and not vine_free:
		_unwind += delta
		_wood.unwind(clampf(_unwind / OPEN_TIME, 0.0, 1.0))
		if _unwind >= OPEN_TIME:
			swing.reset_fixture()
			swing.enabled = true
			swing.show()
			vine_free = true
			vine_ready.emit()
	# Catch an actual escape from the world. Ordinary misses are playable:
	# Chibi lands in moss or wades up a side bank to try again.
	var east := east_open and local_feet.x > 4.75 and local_feet.x <= 18.55 \
		and distance_along >= 28.50 and distance_along <= 36.5
	var by_home := bend_open and local_feet.x > 17.5 and local_feet.x < 32.0 \
		and distance_along >= 29.15 and distance_along < 46.1 \
		and (distance_along <= 32.88 or local_feet.x >= 23.42)
	if local_feet.y < -1.0 or (absf(local_feet.x) > 6.3 and not east and not by_home) \
			or distance_along < -5.0 or (distance_along > 38.0 and not by_home):
		recover()
		return
	if _traversal.get_state_key() == &"mantling" and distance_along < 9.8:
		_mantling = true
	if not grounded:
		return
	var d := distance_along
	if by_home and local_feet.y > 2.14:
		if local_feet.x > 23.78 and d >= 32.18:
			east_waypoint = Vector3(26.92, 2.24, -33.60)
		else:
			east_waypoint = Vector3(20.64, 2.24, -31.0)
		return
	if east and local_feet.y > 2.14:
		if local_feet.x >= 10.2:
			east_waypoint = Vector3(11.2, 2.24, -32.12)
		elif local_feet.x >= 5.45:
			east_waypoint = Vector3(5.56, 2.24, -32.7)
		return
	if local_feet.x < 4.71:
		east_waypoint = Vector3.ZERO
	if local_feet.y < 0.55:
		if d > 18.96 and d < 26.77:
			_miss(&"swing")
		elif d > 9.9 and d < 15.6:
			_miss(&"balance")
		return
	if local_feet.y < 2.15 or (d < 30.50 and absf(local_feet.x) > 2.36):
		return
	if d >= 7.0 and d < 9.95:
		_checkpoint = 1
		_last_miss = &""
		if _mantling and not has_climbed:
			has_climbed = true
			crossed.emit(&"climb")
	elif d >= 15.42 and d <= 19.05:
		_checkpoint = 2
		_last_miss = &""
		if _on_beam and not has_balanced:
			has_balanced = true
			crossed.emit(&"balance")
		if not _reached:
			_reached = true
			vine_reached.emit()
	elif on_shore:
		_checkpoint = 3
		_last_miss = &""
		if _in_swing and not has_swung:
			has_swung = true
			crossed.emit(&"swing")
		if d >= 31.0 and not _at_tree:
			_at_tree = true
			arrived.emit()


func _miss(kind: StringName) -> void:
	if _last_miss == kind:
		return
	_last_miss = kind
	misses += 1
	if kind == &"swing":
		_in_swing = false
		water.emit_ripple(_body.global_position, 1.30)
	else:
		_on_beam = false
	missed.emit(kind)


func _input(event: InputEvent) -> void:
	if not _walking or not retry_enabled or _opening._is_paused() or _hud.is_console_open():
		return
	var retry: bool = event is InputEventKey and event.pressed and not event.echo \
		and (event.keycode == KEY_R or event.physical_keycode == KEY_R)
	if retry or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK):
		get_viewport().set_input_as_handled()
		recover()


func recover() -> void:
	if not _walking or not retry_enabled:
		return
	_clear_view()
	_adapter.reset()
	stations.grip_armed = false
	stations.release_active_station(&"reset")
	_traversal.cancel_traversal(&"reset")
	_hud.chibi_input.clear_touch_input()
	var waypoint := Transform3D(Basis.IDENTITY, to_global(CHECKPOINTS[_checkpoint]))
	if not east_waypoint.is_zero_approx():
		var yaw := 0.0 if east_waypoint.x > 24 else -PI * 0.5
		waypoint = Transform3D(Basis(Vector3.UP, yaw), to_global(east_waypoint))
	_player.travel_to(waypoint)
	_player.orient_camera_to(waypoint)
	if vine_free:
		swing.reset_fixture()
	_on_beam = false
	_in_swing = false
	_last_miss = &""
	_read_feet()


func reset() -> void:
	if not _walking:
		return
	_clear_view()
	_walking = false
	_adapter.unbind()
	_traversal.external_priority_owner_path = _old_priority
	stations.set_controls_enabled(false)
	_player.remove_child(stations)
	stations.queue_free()
	_player.camera_arm.remove_excluded_object(_edges.get_rid())
	if is_instance_valid(_old_limit):
		_old_limit.disabled = not _opening.bank.is_miniature
	_hud.set_touch_visible(_hud.touch_visible)


func _build_banks() -> void:
	# Levels stay flat under the moss lips. Probe geometry is independent of
	# the small twig and stone details, including at the fingers' contact.
	_shelf("FirstStep", -2.15, 2.15, 4.0, 7.0, 1.10)
	_shelf("HighStep", -1.8, 1.8, 7.0, 9.95, SHELF_HEIGHT)
	_shelf("Launch", -1.8, 1.8, 15.55, 19.0, SHELF_HEIGHT)
	_shelf("Landing", -2.35, 2.35, 26.75, 30.50, SHELF_HEIGHT)
	_shelf("OakPorch", -4.8, 4.8, 30.50, 36.0, SHELF_HEIGHT)
	_shelf("StreamBed", -4.95, 4.95, 14.95, 30.50, 0.02)
	_shelf("BranchPath", 1.8, 4.2, 7.25, 9.0, SHELF_HEIGHT)
	_shelf("CreekPath", 1.8, 4.2, 15.60, 17.0, SHELF_HEIGHT)
	_ramp("MossSlope", 9.0, 14.0)
	_ramp("RiverSlope", 17.0, 23.0)
	_edges = StaticBody3D.new()
	_edges.name = "UnderstoryEdges"
	add_child(_edges)
	_box(_edges, Vector3(-5.09, 3, -16), Vector3(0.4, 10, 41))
	_box(_edges, Vector3(5.09, 3, -13.325), Vector3(0.4, 10, 35.65))
	_box(_edges, Vector3(5.09, 3, -35.425), Vector3(0.4, 10, 2.15))
	_box(_edges, Vector3(5.09, 3, -32.75), Vector3(0.4, 10, 3.20))
	_east = _edges.get_child(-1) as CollisionShape3D
	_shelf("HazelWalk", 4.8, 10.0, 31.15, 34.35, SHELF_HEIGHT)
	_shelf("NestMeadow", 10, 18, 29.0, 36.0, SHELF_HEIGHT)
	for z: float in [-30.95, -34.55]:
		_box(_edges, Vector3(7.42, 3, z), Vector3(5.5, 10, 0.40))
	for z: float in [-28.8, -36.2]:
		_box(_edges, Vector3(14, 3, z), Vector3(8.55, 10, 0.4))
	_box(_edges, Vector3(9.8, 3, -30.0), Vector3(0.4, 10, 2.3))
	_box(_edges, Vector3(9.8, 3, -35.25), Vector3(0.4, 10, 1.8))
	_box(_edges, Vector3(18.2, 3, -29.28), Vector3(0.4, 10, 0.84))
	_box(_edges, Vector3(18.2, 3, -34.25), Vector3(0.4, 10, 3.9))
	_box(_edges, Vector3(18.2, 3, -31.0), Vector3(0.4, 10, 2.6))
	_bend = _edges.get_child(-1) as CollisionShape3D
	_shelf("UnderTheWillow", 18.0, 24.0, 29.7, 32.3, SHELF_HEIGHT)
	_shelf("Sunrise", 24.0, 31.5, 29.7, 45.5, SHELF_HEIGHT)
	_box(_edges, Vector3(24.75, 3, -29.5), Vector3(13.7, 10, 0.4))
	_box(_edges, Vector3(21.0, 3, -32.5), Vector3(6.0, 10, 0.4))
	_box(_edges, Vector3(23.8, 3, -39.0), Vector3(0.4, 10, 13.4))
	_box(_edges, Vector3(27.75, 3, -45.7), Vector3(7.6, 10, 0.4))
	_box(_edges, Vector3(31.7, 3, -37.6), Vector3(0.4, 10, 16.2))
	# Leave a little room between the last stride and the workbench.
	# This stops a running jump from landing on a speaker's mark.
	_box(_edges, Vector3(0, 3, -32.20), Vector3(10, 10, 0.40))
	_hearth = _edges.get_child(-1) as CollisionShape3D
	for z in [3.7, -36.15]:
		_box(_edges, Vector3(0, 3, z), Vector3(10, 10, 0.4))


func open_bend() -> void:
	bend_open = true
	_bend.set_deferred("disabled", true)

func open_east() -> void:
	east_open = true
	_east.set_deferred("disabled", true)


func restore_east() -> void:
	# Enter a saved side of the water. The vine stays available for the
	# return. Avoid emitting fresh victories or guessing how Chibi crossed.
	_checkpoint = 3
	_at_tree = true
	_reached = true
	_wood.unwind(1.0)
	swing.reset_fixture()
	swing.enabled = true
	swing.show()
	vine_free = true
	open_porch()
	open_east()

func at_mark(mark: Vector3, yaw := -PI * 0.5) -> void:
	var pose := Transform3D(Basis(Vector3.UP, yaw), to_global(mark))
	_player.travel_to(pose)
	_player.orient_camera_to(pose)
	_player.refresh_camera_target()
	_clear_view()
	_read_feet()

func open_porch() -> void:
	if is_instance_valid(_hearth):
		_hearth.set_deferred("disabled", true)


func _shelf(label: String, x0: float, x1: float, start: float, end: float, top: float) -> void:
	var body := StaticBody3D.new()
	body.name = label
	add_child(body)
	_box(body, Vector3((x0+x1)*0.5, (top-0.30)*0.5, -(start+end)*0.5),
		Vector3(x1-x0, top+0.30, end-start))


func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.position = at
	collision.shape = shape
	body.add_child(collision)


func _ramp(label: String, top: float, bottom: float) -> void:
	var body := StaticBody3D.new()
	body.name = label
	var points := PackedVector3Array()
	for x in [2.2, 4.2]:
		points.append(Vector3(x, SHELF_HEIGHT, -top))
		points.append(Vector3(x, 0.02, -bottom))
		points.append(Vector3(x, -0.30, -top))
		points.append(Vector3(x, -0.30, -bottom))
	var ramp := ConvexPolygonShape3D.new()
	ramp.points = points
	var shape := CollisionShape3D.new()
	shape.shape = ramp
	body.add_child(shape)
	add_child(body)


func _build_water() -> void:
	water = STREAM.instantiate() as WaterBody3D
	water.name = "CloverBrook"
	water.position.y = WATERLINE
	water.outline = PackedVector2Array([
		Vector2(-5.45, -26.75), Vector2(5.45, -26.75), Vector2(5.45, -19), Vector2(-5.45, -19)
	])
	water.max_depth = 0.60
	var look := water.profile.duplicate() as WaterProfile
	look.shallow_color = Color("7acdbd")
	look.mid_depth_color = Color("49988c")
	look.deep_color = Color("326c70")
	look.depth_band_strength = 0.72
	look.surface_opacity = 0.55
	look.vertex_wave_amplitude = 0.012
	look.shore_wave_strength = 0.46
	look.sun_sparkle_strength = 0.75
	look.foam_detail_strength = 0.35
	water.profile = look
	add_child(water)
