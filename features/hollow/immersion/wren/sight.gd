extends RefCounted
## The spring arm can pass inside a wren on the way round to the workshop.
## Hide only the render rig. Keep the visitor visible to other birds, the
## clock, and the animation that will put it back at exactly the right pose.
const BANK := preload("res://features/hollow/immersion/rise.gd")
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const YOUNG := preload("res://features/hollow/immersion/family/young.gd")
const MARGIN := 0.115

var cut := 0
var _wisp_layers := 0
var _bead_layers := 0


static func _crosses(at: Vector3, eye: Vector3, end: Vector3, radius: float) -> bool:
	var closest := Geometry3D.get_closest_point_to_segment(at,eye,end)
	return at.distance_squared_to(closest) < radius*radius


# A bird can still be behind Chibi when the camera itself is clear.
# Measure the room for its feet and breast against the top of her scarf
# and goggles. Both points and all distances use walking-route space.
static func room(eye: Vector3, feet: Vector3, seat: Vector3) -> float:
	var glasses := feet + Vector3.UP*1.24
	var breast := seat + Vector3.UP*.60
	var upper := Geometry3D.get_closest_point_to_segment(glasses,eye,breast)
	var lower := Geometry3D.get_closest_point_to_segment(glasses,eye,seat)
	return sqrt(minf(glasses.distance_squared_to(upper),glasses.distance_squared_to(lower)))


static func clearer(eye: Vector3, feet: Vector3, near_seat: Vector3, far_seat: Vector3) -> bool:
	if not eye.is_finite() or not feet.is_finite() or not near_seat.is_finite() or not far_seat.is_finite():
		return false
	var preferred := room(eye,feet,near_seat)
	return preferred < .47 and room(eye,feet,far_seat) > maxf(.51,preferred+.15)


static func _adult(bird: WREN, eye: Vector3, end: Vector3, extra: float) -> bool:
	var body := bird.transform*bird._rig.transform*bird._body.transform
	if not _crosses(body.origin,eye,end,1.78+extra):
		return false
	if _crosses(body.origin,eye,end,.69+extra) or _crosses(bird.position,eye,end,.35+extra):
		return true
	if _crosses(body*(bird._head.transform*Vector3(0,.14,-.23)),eye,end,.51+extra):
		return true
	if _crosses(body*(bird._tail.transform*Vector3(0,.19,.34)),eye,end,.46+extra):
		return true
	for wing in bird._wings:
		# Follow both the inner wing in the rain and the two flight poses.
		var shoulder := body*wing.transform
		if _crosses(shoulder*Vector3(0,-.08,.39),eye,end,.41+extra) \
				or _crosses(shoulder*Vector3(0,-.14,.706),eye,end,.35+extra):
			return true
	return false


static func _young(bird: YOUNG, eye: Vector3, end: Vector3, extra: float) -> bool:
	var radius := bird._body.scale.y
	return _crosses(bird.transform*bird._body.position,eye,end,1.15*radius+.13+extra)


## The endpoints and rig poses use the same local frame as the walking route.
func frame(eye: Vector3, focus: Vector3, birds: Array[WREN], young: YOUNG) -> int:
	var near := eye.is_finite() and focus.is_finite() and eye.distance_squared_to(BANK.MARK)<60.0
	if not near and cut==0:
		return 0
	var end := eye.lerp(focus,.86) if near else eye
	var last := cut
	cut = 0
	for i in birds.size():
		var bird := birds[i]
		var bit := 1 << i
		if near and bird.visible and _adult(bird,eye,end,MARGIN if (last & bit) else 0.):
			cut |= bit
		if (cut ^ last) & bit:
			bird._rig.visible = not (cut & bit)
	if young and young._rig:
		if near and young.visible and _young(young,eye,end,MARGIN if (last & 4) else 0.):
			cut |= 4
		if (cut ^ last) & 4:
			young._rig.visible = not (cut & 4)
	return cut


## Keep the presentation of a carried item with its carrier. A released
## drop continues its ordinary journey to the plant.
func props(wisp: GeometryInstance3D, carrying: bool, bead: GeometryInstance3D, wing: int) -> void:
	if wisp:
		if carrying and (cut & 2):
			if wisp.layers:
				_wisp_layers = wisp.layers
				wisp.layers = 0
		elif _wisp_layers:
			if wisp.layers == 0:
				wisp.layers = _wisp_layers
			_wisp_layers = 0
	if bead:
		if wing >= 0 and (cut & (1 << wing)):
			if bead.layers:
				_bead_layers = bead.layers
				bead.layers = 0
		elif _bead_layers:
			if bead.layers == 0:
				bead.layers = _bead_layers
			_bead_layers = 0
