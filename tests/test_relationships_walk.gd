extends "res://tests/test_glen_walk.gd"
## Walk the real dawn meadow. The inherited fixture stages only the end of
## Act I and supplies the same sandbox, movement, reload and cleanup as the
## other meadow walks. No player, actor or encounter is moved by this test.

const VISIT := preload("res://features/hollow/relationships/nest_visit.gd")
# Change this one mark to compare another view from the walking camera.
const MARK := Vector2(14.55, 30.48)
const BEND := Vector2(13.65, 29.67)
const NEST := Vector3(15.88, 2.20, -32.10)
const GATE := Vector2(22.89, 31.10)
const WEST := Vector2(11.81, 32.39)


func _stride(points: Array) -> bool:
	# Do not stop at intermediate points. This distinguishes walking past the
	# nest from the quiet pause that asks for an invitation.
	var prior: Vector3 = path.local_feet
	for point: Vector2 in points:
		var goal := Vector3(point.x, 2.20, -point.y)
		var arrived := false
		for tick in ceili(8.0 / dt):
			await physics_frame
			scene.advance(dt)
			var feet: Vector3 = path.local_feet
			if feet.distance_to(prior) > 0.45 or absf(feet.y - 2.20) > 0.16:
				player.set_touch_move(Vector2.ZERO)
				return _check(false, "Continuous ground on the way to %s at %s" % [goal, feet])
			prior = feet
			var step := goal - feet
			step.y = 0.0
			if step.length() < 0.14:
				arrived = true
				break
			var move := step.normalized().rotated(Vector3.UP, -player._camera_yaw)
			player.set_touch_move(Vector2(move.x, move.z) * clampf(step.length(), 0.38, 0.89))
		if not arrived:
			player.set_touch_move(Vector2.ZERO)
			return _check(false, "Walk stalled at %s on the way to %s" % [path.local_feet, goal])
	player.set_touch_move(Vector2.ZERO)
	return true


func _aim() -> void:
	# Use the same look input as the touch camera, keeping its default pitch.
	var ray: Vector3 = path.to_global(NEST + Vector3.LEFT * 0.28) - scene.player_position()
	var target_yaw := atan2(-ray.x, -ray.z)
	var turn: float = angle_difference(player._camera_yaw, target_yaw)
	player.look_by(Vector2(-turn / (ChibiPlayer.TOUCH_LOOK_SENSITIVITY * player._camera_sensitivity), 0.0))


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 3
	event.button_index = button
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _touch_at(point: Vector2, cancel := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 5
	event.position = point
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	event.canceled = cancel
	root.push_input(event, true)


func _offer(armed: bool) -> bool:
	for tick in ceili(10.0 / dt):
		if day.reply.visible and day.reply.first == "Blame the roof" \
				and day.reply.second == "Listen together" and (not armed or day.reply.armed):
			return true
		await physics_frame
		scene.advance(dt)
	return _check(false, "No nest offer at %s, phase %s, line %s" % [
		path.local_feet, day.briar_nest.visit.phase, day.reply.message])


func _line(fragment: String) -> bool:
	for tick in ceili(10.0 / dt):
		if day.reply.visible and day.reply.message.to_lower().contains(fragment.to_lower()):
			return true
		await physics_frame
		scene.advance(dt)
	return _check(false, "Missing line '%s' at %s, phase %s, line %s" % [
		fragment, path.local_feet, day.briar_nest.visit.phase, day.reply.message])


func _finished() -> bool:
	for tick in ceili(6.0 / dt):
		if day.briar_nest.visit.phase == VISIT.Phase.FINISHED:
			return true
		await physics_frame
		scene.advance(dt)
	return _check(false, "The reply did not finish at %s" % path.local_feet)


func _shot(name: String) -> bool:
	var output := OS.get_environment("HOLLOW_REVIEW").replace("\\", "/").simplify_path()
	if DisplayServer.get_name() == "headless" or OS.get_environment("HOLLOW_REVIEW").is_empty():
		return true
	# Only explicit review subdirectories of this private copy may receive
	# captures. A mistaken environment value must not overwrite other files.
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var review := project.get_base_dir().path_join("review").simplify_path()
	if not _check(output.is_absolute_path() and output.get_base_dir() == review \
			and DirAccess.dir_exists_absolute(output),
			"Capture directory is a private review subdirectory"):
		return false
	await _wait(0.38)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return _check(image != null and not image.is_empty() \
		and image.save_png(output.path_join(name + ".png")) == OK, "Capture " + name)


func _approach() -> bool:
	# Finish by walking toward the mouse. Moving the camera alone should
	# never turn Chibi's body or start a chat behind her back.
	if not await _stride([BEND, MARK]):
		return false
	_aim()
	return true


func _outside() -> bool:
	return await _walk([GATE])


func _no_offer(memory: Dictionary, detail: String) -> bool:
	await _wait(4.2)
	return _check(day.briar_nest.visit.phase == VISIT.Phase.OUTSIDE \
		and not (day.reply.visible and day.reply.first == "Blame the roof") \
		and scene.trip.briar_nest() == memory, detail)


func _sleep() -> bool:
	if not await _walk([Vector2(26.75, 31.16)] + BED):
		return false
	if not _check(day.armed and day._at_pillow() and day.reply.first == "Sleep till dawn",
			"The ordinary bedside invitation is still available"):
		return false
	var today: int = clock.day
	_tap(KEY_Q)
	await _wait(0.35)
	if not _check(day._later and clock.day == today and player._controls_enabled,
			"Staying up leaves the day and controls alone"):
		return false
	if not await _walk([Vector2(27, 36.7)] + BED):
		return false
	# Advance the test clock through an unwatched afternoon, then choose the
	# actual bed prompt. The sleep transition owns the next morning.
	var evening := today * 1440.0 + 19.0 * 60.0
	if clock.world_minutes < evening:
		clock.advance_minutes(evening - clock.world_minutes)
	if not _check(day.garden.sim.sync() and day.armed and day._at_pillow(), "An evening at the pillow"):
		return false
	_tap(KEY_E)
	if not _check(day.beat == &"down" and not player._controls_enabled, "Sleep parks the real motor"):
		return false
	# The sleep performance has three successive beats, each advanced by the
	# normal scene update. Stop as soon as control returns.
	for tick in ceili(15.0 / dt):
		if day.beat == &"morning":
			break
		await physics_frame
		scene.advance(dt)
	await _wait(0.35)
	return _check(day.beat == &"morning" and day.awake and clock.day == today + 1 \
		and player._controls_enabled and path.grounded, "Wake at the next day's bedside")


func _visit() -> bool:
	var lan := root.get_node("ColonyLan")
	if not _check(lan.hosting_state == &"solo" and lan.connection_state == &"disconnected",
			"The adventure is offline"):
		return false
	if not _fixture() or not await _reload():
		return false
	if not _check(scene.trip.briar_nest().is_empty() and scene.trip.read().delegated,
			"The legacy home has no visit and Briar tied the last knot"):
		return false
	if not await _walk(OUT + [Vector2(26.75, 31.16), GATE]):
		return false
	if not await _stride([MARK, Vector2(13.92, 31.23), WEST]):
		return false
	await _wait(0.45)
	if not _check(scene.trip.briar_nest().is_empty() and day.briar_nest.visit.phase == VISIT.Phase.OUTSIDE,
			"Passing the nest without stopping writes nothing"):
		return false
	if not await _walk([Vector2(13.92, 30.7), GATE]):
		return false
	if not await _stride([MARK]):
		return false
	_aim()
	await _wait(1.5)
	if not _check(not day.briar_nest.busy() and scene.trip.briar_nest().is_empty(),
			"Turning only the camera while facing away does not start a visit"):
		return false
	if not await _outside():
		return false
	# Hold E before entering the catchment. A held button cannot answer the
	# new offer, even after the dialogue has had time to appear.
	_key(KEY_E, true)
	if not await _approach():
		_key(KEY_E, false)
		return false
	if not await _line("My knot’s still holding") or not await _offer(false):
		_key(KEY_E, false)
		return false
	var held_ok := _check(not day.reply.armed and scene.trip.briar_nest().is_empty(),
		"A held E cannot answer the offer")
	_key(KEY_E, false)
	if not held_ok or not await _offer(true):
		return false
	# Leave an offer unanswered. A fresh approach remains available today.
	if not await _outside() or not _check(scene.trip.briar_nest().is_empty(),
			"Walking away from an offer leaves the memory empty"):
		return false
	if not await _approach() or not await _offer(true) or not await _shot("first_offer"):
		return false
	var first_day: int = clock.day
	_pad(JOY_BUTTON_X)
	var roof := {"last_day": first_day, "response": "roof"}
	if not _check(scene.trip.briar_nest() == roof, "A fresh pad press remembers the roof"):
		return false
	if not await _line("I think it’s the roof") or not await _shot("shared_joke") or not await _finished():
		return false
	# Save at the nest. Restore at that same position without creating a
	# second encounter, then make a real same-day approach from outside.
	if not _check(scene.album.slots.manual(1, "Beside the nest"), "Bookmark the roof answer"):
		return false
	if not _check(scene.album.slots.activate(1), "Open that bookmark") or not await _reload():
		return false
	if not _check(path.local_feet.distance_to(Vector3(MARK.x, 2.20, -MARK.y)) < 0.40 \
			and scene.trip.briar_nest() == roof, "Restore the same place and roof memory"):
		return false
	if not await _no_offer(roof, "Restore at the nest does not begin a visit"):
		return false
	if not await _outside() or not await _approach() or not await _no_offer(roof,
			"A fresh approach on the same day stays quiet"):
		return false
	if not await _sleep():
		return false
	if not await _walk(OUT + [Vector2(26.75, 31.16), GATE]) or not await _approach():
		return false
	if not await _line("I asked the roof") or not await _shot("first_return") or not await _offer(true):
		return false
	# A cancelled touch must leave the offer intact. Q then chooses the
	# second answer through the same prompt used by desktop and touch.
	_touch_at(Vector2(10, 10))
	_touch_at(day.reply._take.get_global_rect().get_center(), true)
	await _wait(0.25)
	if not _check(scene.trip.briar_nest() == roof and day.reply.visible and day.reply.armed,
			"A cancelled touch does not answer"):
		return false
	_tap(KEY_Q)
	var listen := {"last_day": int(clock.day), "response": "listen"}
	if not _check(scene.trip.briar_nest() == listen, "Q switches to listening on a later day") \
			or not await _finished() or not await _outside():
		return false
	if not await _approach() or not await _no_offer(listen, "Listening also stays quiet on the same day"):
		return false
	if not await _outside():
		return false
	# Skip an unwatched day only in this test. The clock and the meadow use
	# their ordinary catch-up interfaces before the next fresh approach.
	var next_morning := (int(clock.day) + 1) * 1440.0 + 420.0
	clock.advance_minutes(next_morning - float(clock.world_minutes))
	if not _check(day.garden.sim.sync(), "Catch up the meadow for the next visit"):
		return false
	await _wait(0.35)
	if not await _approach() or not await _line("Remember the little snore?") \
			or not await _shot("quiet_return") or not await _offer(true):
		return false
	_touch_at(Vector2(10, 10))
	_touch_at(day.reply._take.get_global_rect().get_center())
	var switched := {"last_day": int(clock.day), "response": "roof"}
	if not _check(scene.trip.briar_nest() == switched, "A fresh touch switches back to the roof") \
			or not await _finished() or not await _outside():
		return false
	return _check(player._controls_enabled and path.grounded and scene.gameplay_camera.current,
		"Walk away with the original controls and camera")
