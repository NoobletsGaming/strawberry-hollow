extends RefCounted
## Shapes the forward walk on the actor's local animation copy.
## The shared source animation remains unchanged.

const ROLL_RADIANS := 0.075
const PASS_DIP_METRES := 0.006


static func fit(clip: Animation) -> void:
	for side: String in ["l", "r"]:
		var path := NodePath("Armature/Skeleton3D:foot_%s" % side)
		var track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
		if track < 0:
			continue
		var offset := 0.0 if side == "l" else 0.5
		for key in clip.track_get_key_count(track):
			var phase := fposmod(clip.track_get_key_time(track, key) / clip.length - offset, 1.0)
			# Roll during support and prepare the heel without holding the toe.
			var roll := smoothstep(0.04, 0.105, phase) * (1.0 - smoothstep(0.12, 0.205, phase))
			var heel := smoothstep(0.72, 0.82, phase) * (1.0 - smoothstep(0.86, 0.94, phase))
			var pitch := ROLL_RADIANS * roll - 0.22 * heel
			var rotation: Quaternion = clip.track_get_key_value(track, key)
			clip.track_set_key_value(track, key, Quaternion(Vector3.RIGHT, pitch) * rotation)

	var pelvis := clip.find_track(NodePath("Armature/Skeleton3D:pelvis"), Animation.TYPE_POSITION_3D)
	if pelvis < 0:
		return
	for key in clip.track_get_key_count(pelvis):
		var phase := fposmod(clip.track_get_key_time(pelvis, key), clip.length) / clip.length
		var pass_phase := fposmod(phase - 0.19, 0.5) / 0.26
		if pass_phase >= 1.0:
			continue
		var dip := pow(sin(pass_phase * PI), 2.0) * PASS_DIP_METRES
		var position: Vector3 = clip.track_get_key_value(pelvis, key)
		position.y -= dip
		clip.track_set_key_value(pelvis, key, position)
