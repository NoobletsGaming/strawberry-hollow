extends RefCounted
## Fits the forward jog on the actor's local copy of the UAL clip.

const TOE_LIFT_RADIANS := 0.34
const FLIGHT_DIP_METRES := 0.014
const CONTACT_LIFT_METRES := 0.022


static func fit(clip: Animation, contact_phase: float) -> void:
	for side: String in ["l", "r"]:
		var path := NodePath("Armature/Skeleton3D:foot_%s" % side)
		var track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
		if track < 0:
			continue
		var contact := contact_phase + (0.0 if side == "l" else 0.5)
		for key in clip.track_get_key_count(track):
			var phase := wrapf(clip.track_get_key_time(track, key) / clip.length - contact, -0.5, 0.5)
			# Lift the toe into contact, then let the ankle roll onto the sole.
			var lift := smoothstep(-0.20, -0.06, phase) * (1.0 - smoothstep(0.04, 0.15, phase))
			var rotation: Quaternion = clip.track_get_key_value(track, key)
			clip.track_set_key_value(track, key, Quaternion(Vector3.RIGHT, -TOE_LIFT_RADIANS * lift) * rotation)

	var pelvis := clip.find_track(NodePath("Armature/Skeleton3D:pelvis"), Animation.TYPE_POSITION_3D)
	if pelvis < 0:
		return
	for key in clip.track_get_key_count(pelvis):
		var phase := clip.track_get_key_time(pelvis, key) / clip.length - contact_phase
		# Reduce the flight apex between alternating contacts.
		var dip := (1.0 - cos(phase * 2.0 * TAU)) * 0.5 * FLIGHT_DIP_METRES
		var position: Vector3 = clip.track_get_key_value(pelvis, key)
		var contact := wrapf(phase - 0.06, -0.25, 0.25)
		var narrow_lift := 1.0 - smoothstep(0.015, 0.12, absf(contact))
		var support_phase := contact + 0.06
		var wide_lift := smoothstep(-0.05, 0.035, support_phase) * (1.0 - smoothstep(0.13, 0.23, support_phase))
		var lift := (narrow_lift + wide_lift) * 0.5
		position.y += CONTACT_LIFT_METRES * lift - dip
		clip.track_set_key_value(pelvis, key, position)
