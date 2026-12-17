extends "res://tests/sandboxed_test.gd"

const Contacts := preload("res://features/stations/interactor/parkour_station_contacts.gd")
const LEFT := ShSupportTarget.SLOT_LEFT_FOOT
const RIGHT := ShSupportTarget.SLOT_RIGHT_HAND

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", description)


func _run() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var support := Node3D.new()
	var other_support := Node3D.new()
	fixture.add_child(support)
	fixture.add_child(other_support)
	var first := ShPoseReceiver.new()
	var second := ShPoseReceiver.new()
	var a := Contacts.new()
	var b := Contacts.new()
	a.set_receiver(first)
	b.set_receiver(second)
	a.set_target(LEFT, support, Transform3D.IDENTITY)
	b.set_target(LEFT, other_support, Transform3D.IDENTITY)
	var first_token := first.slot_token(LEFT)
	var second_token := second.slot_token(LEFT)
	_check(first_token > 0 and second_token > 0, "both actors acquire independently")
	var moved := Transform3D(Basis.IDENTITY, Vector3.RIGHT)
	a.set_target(LEFT, support, moved)
	_check(first.slot_token(LEFT) == first_token and first.slot_target(LEFT).local_transform == moved,
		"same support updates without replacing token")
	a.set_target(RIGHT, support, moved, 0.4, ShSupportTarget.Intent.SOFT_BRACE)
	var hand_token := first.slot_token(RIGHT)
	a.set_target(RIGHT, support, moved, 0.9, ShSupportTarget.Intent.LOCKED)
	_check(first.slot_token(RIGHT) == hand_token and first.slot_target(RIGHT).intent == ShSupportTarget.Intent.LOCKED \
		and is_equal_approx(first.slot_target(RIGHT).weight, 0.9), "hand intent and weight update")
	a.set_target(LEFT, other_support, moved)
	_check(first.slot_token(LEFT) != first_token and a.owns(LEFT, other_support),
		"new support gets a new token")
	var external := ShSupportTarget.new(LEFT, support)
	var external_token := first.acquire(external)
	a.release_all()
	_check(first.slot_token(LEFT) == external_token, "stale release preserves replacement")
	_check(second.slot_token(LEFT) == second_token and b.owns(LEFT, other_support),
		"releasing one actor leaves the other untouched")
	var replacement := ShPoseReceiver.new()
	b.set_receiver(replacement)
	_check(second.slot_token(LEFT) == 0, "receiver replacement releases old targets")
	b.set_target(LEFT, support, moved)
	_check(b.owns(LEFT, support), "new receiver can acquire")
	fixture.remove_child(support)
	b.set_target(LEFT, support, moved)
	_check(replacement.slot_token(LEFT) == 0, "removed support releases target")
	support.free()
	b.release_all()
	first.clear_all()
	fixture.queue_free()
	print("Station contact checks: ", failures, " failures")
	quit(1 if failures else 0)
