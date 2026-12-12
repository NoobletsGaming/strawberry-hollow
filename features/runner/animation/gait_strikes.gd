class_name GaitStrikes
extends RefCounted
## Where in a gait clip each foot strikes the ground, measured from the clip's
## own bone tracks. The grounded gait times foot contacts by one shared phase
## (left strike at `ChibiAnimController.LEFT_STRIKE_PHASE`, right half a cycle
## later), so every stride clip is offset to put its strikes there.

const FEET := [&"foot_l", &"foot_r"]
const SAMPLES := 240


## The fraction of the clip (0..1) at which each foot strikes: the moment it
## starts its lowest stretch of the cycle. Returns [left, right], or [] when the
## skeleton lacks the feet or the clip has no length.
static func measure(animation: Animation, skeleton: Skeleton3D) -> PackedFloat64Array:
	if animation == null or animation.length <= 0.0:
		return PackedFloat64Array()
	var tracks := _bone_tracks(animation, skeleton)
	var result := PackedFloat64Array()
	for foot in FEET:
		var bone := skeleton.find_bone(String(foot))
		if bone < 0:
			return PackedFloat64Array()
		var heights := PackedFloat64Array()
		for i in SAMPLES:
			heights.append(_bone_global(skeleton, tracks, animation, bone, animation.length * i / SAMPLES).origin.y)
		result.append(_strike(heights))
	return result


## The timeline offset (fraction of the clip) that puts the left strike at
## `left_phase`.
static func offset_for(strikes: PackedFloat64Array, left_phase: float) -> float:
	return fposmod(strikes[0] - left_phase, 1.0) if strikes.size() == 2 else 0.0


# A strike is where the foot first gets within a small band of its lowest
# height after being clearly above it.
static func _strike(heights: PackedFloat64Array) -> float:
	var low := INF
	var high := -INF
	for h in heights:
		low = minf(low, h)
		high = maxf(high, h)
	var band := low + (high - low) * 0.12
	var n := heights.size()
	var best := -1
	var best_run := 0
	for i in n:
		if heights[i] > band or heights[(i - 1 + n) % n] <= band:
			continue
		var run := 0
		while run < n and heights[(i + run) % n] <= band:
			run += 1
		if run > best_run:
			best_run = run
			best = i
	return float(maxi(best, 0)) / n


static func _bone_tracks(animation: Animation, skeleton: Skeleton3D) -> Dictionary:
	var tracks := {}
	for t in animation.get_track_count():
		var path := animation.track_get_path(t)
		if path.get_subname_count() == 0:
			continue
		var bone := skeleton.find_bone(String(path.get_subname(0)))
		if bone < 0:
			continue
		var entry: Dictionary = tracks.get(bone, {})
		entry[animation.track_get_type(t)] = t
		tracks[bone] = entry
	return tracks


static func _bone_global(skeleton: Skeleton3D, tracks: Dictionary, animation: Animation, bone: int,
		time: float) -> Transform3D:
	var local := skeleton.get_bone_rest(bone)
	var entry: Dictionary = tracks.get(bone, {})
	var position := local.origin
	var rotation := local.basis.get_rotation_quaternion()
	var scale := local.basis.get_scale()
	if entry.has(Animation.TYPE_POSITION_3D):
		position = animation.position_track_interpolate(entry[Animation.TYPE_POSITION_3D], time)
	if entry.has(Animation.TYPE_ROTATION_3D):
		rotation = animation.rotation_track_interpolate(entry[Animation.TYPE_ROTATION_3D], time)
	if entry.has(Animation.TYPE_SCALE_3D):
		scale = animation.scale_track_interpolate(entry[Animation.TYPE_SCALE_3D], time)
	var pose := Transform3D(Basis(rotation).scaled(scale), position)
	var parent := skeleton.get_bone_parent(bone)
	return pose if parent < 0 else _bone_global(skeleton, tracks, animation, parent, time) * pose
