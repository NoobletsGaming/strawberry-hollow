extends RefCounted
## Rebuild a settled moment on the original route. No simulated answers,
## skipped performances, duplicate costs or second character.
const LUNCH := preload("res://features/act_opening/lunch.gd")

static func resume(opening: Node, record: Dictionary) -> void:
	# The ride has not been instantiated. Reuse the handoff to the existing
	# stage and body, then put back the clothes and Mum's ink drawing.
	opening._on_ride_finished()
	opening._parked_car_collision.set_deferred("disabled", true)
	opening._restart.hide()
	opening._disable_runner()
	var gear = opening.gear
	gear.pick(&"trainers")
	gear.pick(&"scarf")
	gear.advance(gear.GOGGLES_SECONDS, opening.player_position())
	opening.trail._set_dirt()
	var paper := LUNCH.new()
	paper.name = "RememberedLunch"
	paper.hide()
	opening.add_child(paper)
	paper._props()
	opening._brochure = paper.get_node("Brochure")
	opening._take_map()
	opening._brochure.reparent(opening, false)
	paper.queue_free()
	opening._start_bank()
	opening.bank.phase = &"free"
	opening.bank.control_restored = true
	opening.bank._flash.hide()
	if is_instance_valid(opening.bank._fly):
		opening.bank._fly.hide()
	opening.runner.scale = Vector3.ONE
	opening.runner.rotation = Vector3.ZERO
	opening._overlay.hide()
	opening.meeting.begin()
	opening.meeting.phase = &"clearing"
	opening.meeting.finished = true
	opening._change_phase(&"hollow")
	var story = opening.hollow
	story.begin()
	story.took_dipper = record.took_dipper
	story.returned_with = record.returned_with
	story.web.restore_water(story.returned_with, record.beads)
	story._leave_clearing()
	var route = story.route
	route._walk()
	route.phase = &"tree"
	route.traversal.restore_east()
	route.guide.welcome()
	route.guide.pip.position = Vector3(-1.83, 2.62, -33.10)
	route.council.restore_workroom(record.deferred)
	route.moss.restore_work(record)
	route.day.restore(record)
	opening.gameplay_camera.make_current()
