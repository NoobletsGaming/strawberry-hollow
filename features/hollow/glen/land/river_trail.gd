extends RefCounted
## One walking route joins the old winding bank, both independently
## restored bridges and the clearing. Never return an unreachable island.
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const ROUTE := preload("res://features/hollow/glen/land/reach_signs.gd")
const BOOK := preload("res://features/hollow/glen/river_book.gd")
const SIGNS := preload("res://features/hollow/glen/land/trail_signs.gd")

static func contains(d: Dictionary, feet: Vector3) -> bool:
	if feet.x < MAP.ENTRY.x-.04 or d.restoration < 2 or not feet.is_finite():
		return false
	var q := Vector2(feet.x,feet.z)
	if not BOOK.can_cross(d) and q.x > MAP.stream_x(q.y):
		return false
	return MAP.contains(feet,true,d.river.timber >= 0,d.river.living >= 0)

static func safe(d: Dictionary, feet: Vector3) -> Vector3:
	if d.restoration < 2 or not feet.is_finite():
		return MAP.entry()
	var timber: bool = d.river.timber >= 0
	var live: bool = d.river.living >= 0
	var spot := MAP.safe_point(feet,true,timber,live)
	if not timber and not live and spot.x > MAP.stream_x(spot.z):
		# A page can be rewound across construction. Stay across from
		# the old location on the near shore, clear of the closed gate.
		var z := clampf(spot.z,MAP.Z_MIN+.6,MAP.Z_MAX-.6)
		spot = MAP.position_on(Vector2(MAP.stream_x(z)-MAP.stream_width(z)-1.01,z),false,false)
	var q := Vector2(spot.x,spot.z)
	if ROUTE._endpoint_clear(q,timber,live):
		return spot
	# An old shoulder save on the inside of a tree or a curved lip
	# is moved only the minimum distance needed for the body.
	for radius: float in [.025,.07,.13,.22,.34,.47,.65,.93,1.3,1.9]:
		for i in 16:
			var p := q + Vector2.LEFT.rotated(i*TAU/16.0)*radius
			if ROUTE._endpoint_clear(p,timber,live) and contains(d,Vector3(p.x,0,p.y)):
				return MAP.position_on(p,timber,live)
	return MAP.entry()

static func points(d: Dictionary, a: Vector3, b: Vector3, solids: Array, posts: Array) -> PackedVector3Array:
	var here := a.x >= MAP.ENTRY.x
	var there := b.x >= MAP.ENTRY.x
	if not here and not there:
		return SIGNS.points(a,b,d.restoration,solids,posts)
	var none := PackedVector3Array()
	if d.restoration < 2 or not a.is_finite() or not b.is_finite():
		return none
	var start := a if here else MAP.entry()
	var goal := b if there else MAP.entry()
	if not contains(d,start) or not contains(d,goal):
		return none
	var timber: bool = d.river.timber >= 0
	var live: bool = d.river.living >= 0
	var east := ROUTE.points(start,goal,true,timber,live)
	if east.is_empty():
		# The player can stand very close to the rim on a jump.
		# The goal itself must remain a safe, real waypoint.
		var source := safe(d,start)
		if source.distance_to(start) > .54 and Vector2(source.x-start.x,source.z-start.z).length() > .25:
			return none
		east = ROUTE.points(source,goal,true,timber,live)
		if east.is_empty():
			return none
	if here and there:
		return east
	var west := SIGNS.points(MAP.entry() if here else a,b if here else MAP.entry(),d.restoration,solids,posts)
	if west.is_empty():
		return none
	var result := east if here else west
	var join := MAP.entry()
	if result.size() == 1 and Vector2(a.x-join.x,a.z-join.z).length() < .34:
		result.clear()
	result.append_array(west if here else east)
	return result
