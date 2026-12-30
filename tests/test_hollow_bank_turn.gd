extends "res://tests/sandboxed_test.gd"
## Sample the actual clothed actor between the cuts, including both locked
## contacts, and check that the marks on the ground belong to this fall.

const OPEN := preload("res://levels/act_i/opening.tscn")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	var scene := OPEN.instantiate()
	scene.automatic = false
	scene.continue_story = false
	root.add_child(scene)
	for i in 4: await process_frame
	scene._on_ride_finished()
	scene.gear.pick(&"trainers")
	scene.gear.pick(&"scarf")
	scene.gear.advance(scene.gear.GOGGLES_SECONDS + 1.25, scene.player_position())
	scene.trail._set_dirt()
	scene._start_bank()
	var bank = scene.bank
	var rig: Skeleton3D = bank._rig
	var palm := POSE.station_palm_offset(rig, &"hand_r")
	var sole := POSE._sole_offset_for_bone(rig, &"foot_l")
	var hand := rig.find_bone("hand_r")
	var shoulder := rig.find_bone("upperarm_r")
	var elbow := rig.find_bone("lowerarm_r")
	var spine := rig.find_bone("spine_02")
	var spine_rest := rig.get_bone_global_rest(spine).basis.orthonormalized()
	var side := signf(rig.get_bone_global_rest(shoulder).origin.x - rig.get_bone_global_rest(spine).origin.x)
	var sweep := Vector2(INF, -INF)
	var wrist_travel := Vector2(INF, -INF)
	var shoe := rig.find_bone("foot_l")
	var grip: Vector3 = scene.trail.mini_point(-120, 0, 58)
	var mark: Vector3 = scene.trail.mini_point(-60, 0, 20.6)
	var grip_error := 0.
	var mark_error := 0.
	var skid := Vector2(INF, -INF)
	var heel := Vector2(INF, -INF)
	var turn := Vector2(INF, -INF)
	var push_off := Vector2(INF, -INF)
	var settle := Vector2(INF, -INF)
	var leading := Vector2(INF, -INF)
	var second := Vector2(INF, -INF)
	var recoil := Vector2.ZERO
	var traces := 0
	for i in range(1, 434):
		scene.advance(1. / 60.)
		var t := float(bank.elapsed)
		var size := rig.global_basis.get_scale().x
		if t >= .42 and t <= 1.3:
			var a := rig.get_bone_global_pose(shoulder).origin
			var b := rig.get_bone_global_pose(elbow).origin
			var c := rig.get_bone_global_pose(hand).origin
			var upright := spine_rest * rig.get_bone_global_pose(spine).basis.orthonormalized().inverse()
			var wrist := upright * (c - a) / (a.distance_to(b) + b.distance_to(c))
			sweep = Vector2(minf(sweep.x, side * wrist.x), maxf(sweep.y, side * wrist.x))
			wrist_travel = Vector2(minf(wrist_travel.x, wrist.z), maxf(wrist_travel.y, wrist.z))
		if i >= 108 and i <= 156:
			var contact := rig.global_transform * rig.get_bone_global_pose(hand) * palm
			grip_error = maxf(grip_error, grip.distance_to(contact.origin) / size)
		if i >= 203 and i <= 209:
			var step := rig.global_transform * rig.get_bone_global_pose(shoe) * sole
			mark_error = maxf(mark_error, mark.distance_to(step.origin) / size)
		var floor_frame: Transform3D = bank._bank_ground.global_transform
		var gap := float(bank._contact.support(floor_frame, bank._contact_height).gap) / size
		if t >= .15 and t <= 1.33:
			skid = Vector2(minf(skid.x, gap), maxf(skid.y, gap))
		if t >= .66 and t <= 1.29:
			for foot: Dictionary in bank._contact._shoes:
				if foot.bone != shoe:
					continue
				var actual: float = bank._contact._sole(foot, floor_frame,
					floor_frame.affine_inverse(), bank._contact_height).gap / size
				heel = Vector2(minf(heel.x, actual), maxf(heel.y, actual))
		if t >= 2.25 and t < 3.31:
			turn = Vector2(minf(turn.x, gap), maxf(turn.y, gap))
		if t >= 3.49 and t <= 3.85:
			push_off = Vector2(minf(push_off.x, gap), maxf(push_off.y, gap))
		if t >= 5.20 and t <= 6.09:
			settle = Vector2(minf(settle.x, gap), maxf(settle.y, gap))
		if t >= 5.32 and t < 6.40:
			for foot: Dictionary in bank._contact._shoes:
				var actual: float = bank._contact._sole(foot, floor_frame,
					floor_frame.affine_inverse(), bank._contact_height).gap / size
				if t < 5.45:
					if foot.bone == shoe: recoil.x = maxf(recoil.x, actual)
					else: recoil.y = maxf(recoil.y, actual)
				if foot.bone != shoe and t >= 5.67 and t < 6.36:
					leading = Vector2(minf(leading.x, actual), maxf(leading.y, actual))
				if foot.bone == shoe and t >= 6.15 and t < 6.36:
					second = Vector2(minf(second.x, actual), maxf(second.y, actual))
		traces = maxi(traces, bank._earth._stamps)
	print("Skin envelope ranges skid ", skid, " turn ", turn, " settle ", settle,
		" palm error ", grip_error, " sole error ", mark_error, " traces ", traces)
	_check(bank.phase == &"sit_up", "The landing flows into recovery")
	print("Sliding wrist outside the shoulder ", sweep, " forward ", wrist_travel)
	_check(sweep.x > .32 and sweep.y > .70, "The near hand stays clear of her coat as she slides")
	_check(wrist_travel.x < -.10 and wrist_travel.y > .30, "She sweeps her hand down and out before catching the root")
	_check(grip_error < .001, "Palm planted through the whole turn")
	_check(mark_error < .001, "Left sole seated on the carved leaf")
	_check(skid.x > -.024 and skid.y < .041, "Skid stays close to the slope")
	print("Sliding heel range ", heel)
	_check(heel.x > -.012 and heel.y < .030, "The reaching heel skims the incline")
	_check(turn.x > -.03, "Knees keep the trainers clear of the ground")
	print("Step release ", push_off)
	_check(push_off.x >= -.002 and push_off.y < .045, "The leading toe releases into a low heel turn above the bank")
	_check(settle.x > -.028 and settle.y < .044, "Hair and scarf settle into the moss")
	print("Rebound ", recoil, " leading heel ", leading, " trailing heel ", second)
	_check(recoil.x > 0.10 and recoil.y > 0.06, "The shoes lift with the rebound")
	_check(leading.x >= -.01 and leading.y <= .035, "The right heel lands after the shoulders")
	_check(second.x >= -.01 and second.y <= .035, "Both heels take weight as she sits up")
	_check(traces > 3 and traces <= bank._earth.MAX_STAMPS, "A bounded trail follows the contact")
	bank.reset()
	_check(bank._earth._stamps == 0 and bank._earth._flying.is_empty(), "Replay clears the trace")
	scene.free()
	for i in 3: await process_frame
	print("HOLLOW BANK TURN ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
