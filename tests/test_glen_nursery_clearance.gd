extends "res://tests/test_glen_reach_signs.gd"
## The bark dish shares a footprint with the map, the physical solid and the
## walking graph. This test also exercises old saves inside the new solid.

const SHAPE := preload("res://features/hollow/glen/land/nursery_shape.gd")
const BED := preload("res://features/hollow/glen/blooms/cutting_nursery.gd")
const ART := preload("res://features/hollow/glen/blooms/nursery_craft.gd")
const TRAIL := preload("res://features/hollow/glen/land/river_trail.gd")

func _run() -> void:
	var plot: Vector2 = MAP.PLOTS[0]
	var centre := SHAPE.centre(plot)
	var frame := BED.route_frame()
	var rim := SHAPE.outline(SHAPE.RADIUS)
	_check(rim.size() == 2 * (SHAPE.ARC_STEPS + 1), "Convex outline has both rounded ends")
	_check(_xz(frame.origin).distance_to(centre) < 0.001, "The dish is at the planned centre")
	_check(centre.distance_to(plot) > 0.939 and centre.distance_to(plot) < 0.941, "The shift is 0.94 m")
	_check(MAP.contains(MAP.position_on(plot),true,true,true) and SHAPE.gap(plot,plot) > SHAPE.BODY+.01,
		"The old plot remains a usable approach")
	_check(not MAP.contains(MAP.position_on(centre),true,true,true), "The dish centre is not walkable")
	var high := -INF
	var low := INF
	var outside := 0
	for i in 256:
		var local := ART._contour(TAU * float(i) / 256.0, 1.01, 0.0)
		var route := _xz(frame * local)
		# The route-space hull is the same convex outline supplied to physics.
		if not Geometry2D.is_point_in_polygon(route-centre, rim):
			outside += 1
		var height := MAP.floor_y(route) - frame.origin.y
		high = maxf(high,height)
		low = minf(low,height)
	_check(outside == 0, "Every sampled bark rim point is within the solid")
	_check(high < 0.04 and low > -0.04, "The dish sits on the gently flattened plot")
	var bed := BED.new()
	bed.setup()
	var body := bed.get_node("BarkFoot") as StaticBody3D
	var collision := body.get_child(0) as CollisionShape3D
	_check(body.collision_layer == 1 and body.collision_mask == 0 and collision.shape is ConvexPolygonShape3D,
		"The dish has a real low static collider on the player layer")
	var hull := collision.shape as ConvexPolygonShape3D
	_check(hull.points.size() == 2 * rim.size(), "The physics hull uses both caps of the outline")
	bed.free()
	var d := {"restoration":2,"river":{"timber":1,"living":-1}}
	for offset: Vector2 in [Vector2.ZERO, Vector2(.1,.1), Vector2(-.4,.3), Vector2(.2,-.8), Vector2(.55,0)]:
		var old := MAP.position_on(centre+offset)
		var recovered := TRAIL.safe(d,old)
		_check(not TRAIL.contains(d,old) and TRAIL.contains(d,recovered) and \
			SHAPE.gap(_xz(recovered),plot) >= SHAPE.BODY+.005 and _xz(recovered).distance_to(_xz(old)) < 1.0,
			"An old position is recovered locally "+str(offset))
	var a := MAP.position_on(plot)
	var b := MAP.position_on(centre+Vector2(.96,0))
	_check(not SHAPE.clear_line(_xz(a),_xz(b),plot), "Straight through the dish is blocked")
	for reverse in 2:
		var start := b if reverse else a
		var goal := a if reverse else b
		var path := SIGNS.points(start,goal,true,false,false)
		_check(not path.is_empty() and path[-1] == goal, "Same-bank route reaches the original endpoint")
		var previous := start
		for next: Vector3 in path:
			_check(SIGNS._travel_line(_xz(previous),_xz(next),false,false), "Every leg clears the solid")
			previous = next
		_walk(start,goal,false,false)
	for bridge in 2:
		var start := MAP.bridge_ends(bridge)[0]
		_walk(start,a,bridge == 0,bridge == 1)
		_walk(a,start,bridge == 0,bridge == 1)
	_check(SIGNS.points(MAP.entry(),a,false,true,true).is_empty(), "The closed lip remains closed")
	_check(SIGNS.points(MAP.entry(),a,true,false,false).is_empty(), "Closed bridges remain closed")
	print("GLEN NURSERY CLEARANCE ", "PASS" if failures == 0 else "FAIL", " checks=",checks,
		" failures=",failures," ground=",Vector2(low,high))
	quit(1 if failures else 0)
