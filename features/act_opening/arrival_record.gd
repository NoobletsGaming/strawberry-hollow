extends RefCounted
## Safe checkpoints for moving day. Poses, cameras and exact positions are
## deliberately absent. The owner stores the photo separately.

const VERSION := 2
const CHECKPOINTS := [&"home", &"bedroom", &"quiet", &"ready", &"porch", &"park"]
const POSES := [&"smile", &"bunny", &"silly"]
const LUNCH := preload("res://features/act_opening/lunch.gd")

static func capture(opening: Node) -> Dictionary:
	var checkpoint: StringName = &""
	match opening.phase:
		&"inside":
			checkpoint = &"bedroom" if opening.home.revealed else &"home"
		&"box":
			checkpoint = &"home"
		&"lunch":
			checkpoint = &"bedroom"
		&"home_complete":
			checkpoint = &"ready" if opening.gear.ready_to_leave() else &"quiet"
		&"porch":
			checkpoint = &"porch"
		&"departed", &"log_climb":
			checkpoint = &"park"
	if checkpoint == &"":
		return {}
	return {"version": VERSION, "checkpoint": str(checkpoint),
		"window_seen": bool(opening.home.window_seen),
		"photo_pose": str(opening.photo_pose), "map_taken": bool(opening.map_taken),
		"invited": bool(opening.trail.invited),
		"trainers": bool(opening.gear.has_item(&"trainers")),
		"scarf": bool(opening.gear.has_item(&"scarf")),
		"goggles": bool(opening.gear.goggles_worn)}

static func valid(record: Dictionary) -> bool:
	var version = record.get("version")
	if not (version is int or version is float):
		return false
	if version != 1 and version != VERSION:
		return false
	var checkpoint := StringName(str(record.get("checkpoint", "")))
	var pose := StringName(str(record.get("photo_pose", "")))
	if checkpoint not in CHECKPOINTS or (version == 1 and checkpoint == &"porch") or pose not in POSES:
		return false
	if not (record.get("window_seen") is bool and record.get("map_taken") is bool
			and record.get("invited") is bool):
		return false
	# Older records did not track individual items or the porch handoff.
	if version == 1:
		return true
	if not (record.get("trainers") is bool and record.get("scarf") is bool
			and record.get("goggles") is bool):
		return false
	var trainers: bool = record.trainers
	var scarf: bool = record.scarf
	var goggles: bool = record.goggles
	if goggles and not (trainers and scarf):
		return false
	if checkpoint in [&"home", &"bedroom"] and (trainers or scarf or goggles):
		return false
	if checkpoint in [&"ready", &"porch", &"park"] and not (trainers and scarf and goggles):
		return false
	if checkpoint == &"quiet" and goggles:
		return false
	if checkpoint in [&"porch", &"park"] and not record.map_taken:
		return false
	if checkpoint != &"park" and record.invited:
		return false
	return true

## Call after the opening is ready and _on_ride_finished() has exposed the
## world. The caller owns the photo and disk, and the opening owns its actors.
static func restore(opening: Node, record: Dictionary) -> bool:
	if not valid(record):
		return false
	# The brochure is attached to the door after lunch, outside the lunch node.
	if is_instance_valid(opening._brochure):
		opening._brochure.hide()
		opening._brochure.queue_free()
	opening._brochure = null
	if is_instance_valid(opening.lunch):
		opening.lunch.queue_free()
		opening.remove_child(opening.lunch)
		opening.lunch = null
	var checkpoint := StringName(record.checkpoint)
	var legacy: bool = record.version == 1
	var ready := checkpoint in [&"ready", &"porch", &"park"]
	var trainers: bool = ready if legacy else record.trainers
	var scarf: bool = ready if legacy else record.scarf
	var goggles: bool = ready if legacy else record.goggles
	var map_taken: bool = bool(record.map_taken) or checkpoint in [&"porch", &"park"]
	opening.photo_pose = StringName(record.photo_pose)
	opening.photo_ready = true
	opening.map_taken = map_taken
	opening.home.reset()
	opening.home.enter()
	opening.home.entry_time = 6.0
	opening.home.window_seen = bool(record.window_seen)
	opening.gear.reset()
	opening.trail.reset()
	opening.departure.reset()
	opening.stage.set_ride_mode(false)
	opening.stage.arrival_ball.hide()
	if checkpoint != &"home":
		opening.home.restore_discovered()
	if checkpoint in [&"quiet", &"ready", &"porch", &"park"]:
		opening.home.leave_for_lunch()
		for item in [opening.stage.mother, opening.stage.father, opening.stage.mover,
				opening.stage.second_mover, opening.stage.car, opening.stage.truck,
				opening.stage.dog, opening.stage.walker, opening.stage.trolley, opening.stage.camera_prop]:
			item.hide()
		opening._parked_car_collision.set_deferred("disabled", true)
		# The folded map normally appears during lunch. Recreate its door prop
		# when resuming directly in the quiet house or outdoors.
		var lunch := LUNCH.new()
		lunch.name = "Lunch"
		opening.add_child(lunch)
		opening.lunch = lunch
		opening._brochure = lunch.restore_brochure(opening, map_taken)
	opening.gear.set_map_carried(map_taken)
	if checkpoint == &"porch":
		opening.departure.begin()
		opening.departure.door_amount = 0.0
		opening.stage.close_door(0.0)
	elif checkpoint == &"park":
		opening.departure.departed_once = true
		opening.stage.close_door(1.0)
		if bool(record.invited):
			opening.trail.restore_invited()
	var mark := Vector3(3, 0.12, -1.4)
	if checkpoint == &"bedroom":
		mark = Vector3(1.65, 3.10, -1.68)
	elif checkpoint in [&"quiet", &"ready"]:
		mark = Vector3(3, 0.12, -1.0)
	elif checkpoint == &"porch":
		mark = Vector3(3, 0.12, 1.15)
	elif checkpoint == &"park":
		mark = Vector3(3, 0.12, 3.1)
	opening.set_player_position(mark)
	opening.gear.restore_items(trainers, scarf, goggles)
	opening._change_phase(&"departed" if checkpoint == &"park" else
		&"porch" if checkpoint == &"porch" else
		&"home_complete" if checkpoint in [&"quiet", &"ready"] else &"inside")
	opening._enable_runner()
	return true
