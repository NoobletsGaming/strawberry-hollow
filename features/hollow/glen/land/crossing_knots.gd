extends RefCounted
## The wrapping goes between boards, under the round rail and over the
## board again. The same small bundle is used in the gesture and the deck.
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const FLAX := Color("e8bd77")
const WAX := Color("b67c49")

static func tie(s: SCULPT, centre: Vector3) -> void:
	# The surface of the plank lies 9 cm above the binding's pivot.
	var straw := FLAX.srgb_to_linear()
	var brown := WAX.srgb_to_linear()
	for turn: float in [-1.0,1.0]:
		var route: Array[Vector3] = []
		var widths: Array[float] = []
		for p: Vector3 in [
				Vector3(-.125,.103,.050),Vector3(-.182,.092,.063),
				Vector3(-.199,.065,.066),Vector3(-.199,-.035,.078),
				Vector3(-.145,-.135,.079),Vector3(-.057,-.19,.026),
				Vector3(.059,-.19,-.029),Vector3(.145,-.135,-.079),
				Vector3(.199,-.035,-.078),Vector3(.199,.065,-.066),
				Vector3(.182,.092,-.063),Vector3(.125,.103,-.050),
				Vector3(.018,.11,-.009),Vector3(-.125,.103,.050)]:
			p.z *= turn
			p.y += (turn*.012)*(1.0-smoothstep(.0,.11,absf(p.x)))*smoothstep(.0,.1,p.y)
			route.append(centre+p)
			widths.append(.011)
		s.tube(s.herbs,route,widths,straw.lerp(brown,.2+turn*.16),6,2,.042)
	# A slipped end of the cord, looped over the two diagonal turns.
	var end: Array[Vector3] = []
	for p: Vector3 in [
			Vector3(.09,.101,.062),Vector3(.028,.119,.047),
			Vector3(-.019,.132,.021),Vector3(-.023,.112,-.02),
			Vector3(.011,.107,-.032),Vector3(.020,.138,-.004),
			Vector3(-.018,.132,.008),Vector3(-.055,.107,-.035),
			Vector3(-.092,.105,-.046)]:
		end.append(centre+p)
	s.tube(s.herbs,end,[.006,.009,.012,.011,.012,.011,.012,.009,.005],straw,6,2)
