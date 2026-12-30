extends "res://tests/sandboxed_test.gd"
## Check the actual perch transforms and cottage offers without a scene or clock.
const S := preload("res://features/hollow/glen/sites.gd")
const G := S.G
const WREN := preload("res://features/hollow/homemaking/wren_placement.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const HOME := preload("res://features/hollow/glen/visitors/mouse/house.gd")
const HOMEWARD := preload("res://features/hollow/glen/visitors/mouse/homeward.gd")
const GLEN := preload("res://features/hollow/glen/glen.gd")
const GATHER := preload("res://features/hollow/glen/blooms/gather_craft.gd")
const R := preload("res://features/hollow/glen/record.gd")

var failures := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		push_error(label)


func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _pile_radius(site: int, mesh: ArrayMesh) -> float:
	# The pile stays in the unturned frame even when the cottage turns. This
	# matches cottage.gd's largest stack and gather_bundle.gd's .60 bulk.
	var origin := S.design_frame(site,0) * Vector3(.54,.135,.36)
	var scale := Vector3(.82,.51+.115*2,.82) * lerpf(.34,1.0,.60)
	var pile := Transform3D(Basis.from_scale(scale),origin)
	var radius := 0.0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			radius = maxf(radius,_xz(pile*vertex-origin).length())
	return radius


func _geometry() -> void:
	var leaves := GATHER.bundle("leaves")
	_check(leaves != null and leaves.get_surface_count() > 0,"The real leaf bundle has geometry")
	if leaves == null:
		return
	var poses := 0
	var nearest_pile := INF
	var nearest_mouse := INF
	var nearest_bed := INF
	for site in 2:
		var pile := S.design_frame(site,0) * Vector3(.54,.135,.36)
		var pile_radius := _pile_radius(site,leaves)
		# Include a little room for the leaf shader's movement.
		_check(pile_radius > .1 and pile_radius < .365,"Largest pile has a bounded footprint %s" % site)
		for turn in range(-2,3):
			var frame := S.design_frame(site,turn)
			var route := HOMEWARD.new()
			route.plan({"site":site, "turn":turn, "moss":1},GLEN.HEDGE.PLACE+GLEN.HEDGE.PAWS,0)
			for side: String in ["left","right"]:
				poses += 1
				var pose := WREN.pose(frame,side)
				var local := frame.affine_inverse() * pose.origin
				var expected_x := -1.12 if side == "left" else 1.12
				var tag := "%s / %s / %s" % [site,turn,side]
				_check(absf(local.x-expected_x) < .001 and absf(local.z+.24) < .001 \
					and absf(pose.origin.y-GROUND.render_height(pose.origin.x,pose.origin.z)) < .001,
					"Perch is on the ground " + tag)
				var supported := true
				for i in 16:
					var angle := TAU*i/16.0
					var rim := pose.origin + Vector3(cos(angle),0,sin(angle))*WREN.RADIUS
					supported = supported and absf(GROUND.render_height(rim.x,rim.z)-pose.origin.y) < .015
				_check(supported,"The full cushion is supported " + tag)
				var path := _xz(frame*Vector3(0,0,.64)-pose.origin).normalized()
				var bill := _xz(pose.basis.x).normalized()
				_check(bill.dot(path) > .90,"The bill faces inward toward the path " + tag)
				var center := _xz(pose.origin)
				var clear := _xz(local).length() > .483+WREN.RADIUS+.02
				for anchor: Vector3 in [HOME.ENTRY,HOME.FLOWER,HOME.WINDOW]:
					clear = clear and center.distance_to(_xz(frame*anchor)) > WREN.RADIUS+.25
				for bed: Vector3 in GLEN.POINTS:
					var bed_gap := center.distance_to(_xz(bed))
					nearest_bed = minf(nearest_bed,bed_gap)
					clear = clear and bed_gap > 1.5
				var buffer := center.distance_to(_xz(pile))-pile_radius-WREN.RADIUS
				nearest_pile = minf(nearest_pile,buffer)
				clear = clear and buffer > .01
				_check(clear,"House, entry, flower, window, beds and fixed pile stay clear " + tag)
				# The rounding in her actual run can cut a corner. Sample it
				# every .01 unit, including the doorstep and the turn at the bed.
				var gap := INF
				for step in ceili(route.length*100.0)+1:
					var point := route._round(minf(route.length,step*.01))
					gap = minf(gap,center.distance_to(_xz(point)))
				nearest_mouse = minf(nearest_mouse,gap)
				_check(gap > WREN.RADIUS+.40, "The mouse keeps her whole path " + tag)
	_check(poses == 20,"Both plots, five turns and both sides were checked")
	print("WREN CLEARANCE min bed centre=",nearest_bed," mouse route=",nearest_mouse,
		" leaf gap beyond reserved radius=",nearest_pile)


func _offer_index(items: Array) -> int:
	var result := -1
	for i in items.size():
		if items[i].verb == "wren":
			if result >= 0:
				return -2
			result = i
	return result


func _home() -> Dictionary:
	var d := G.new_garden(60*8)
	G.apply(d,"arrive")
	G.apply(d,"design",0,S.M.choice(d))
	for i in 3:
		G.apply(d,"gather_patch",i)
	G.apply(d,"put_down",0)
	G.apply(d,"start_home",0,"own")
	G.apply(d,"fit_home",0,1)
	G.apply(d,"fit_home",0,2)
	return d


func _offers() -> void:
	var d := _home()
	_check(R.valid(d) and d.house.built == S.M.STAGES and d.house.resident < 0,
		"The empty cottage is a valid built fixture")
	var unfinished := G.new_garden(60*8)
	G.apply(unfinished,"arrive")
	_check(_offer_index(S.at_home(unfinished,0)) == -1,"No offer before construction")
	for occupied in [false,true]:
		if occupied:
			if d.house.site != 0:
				G.apply(d,"move_home",0)
			G.apply(d,"plant",2,"0000")
			G.apply(d,"share_seed",-1,"0000")
			G.advance(d,d.minute+G.NEST.WAIT)
			G.apply(d,"take_seed")
			G.apply(d,"invite_home",0)
			_check(R.valid(d) and d.house.resident >= 0,"The mouse occupies the cottage")
		for site in 2:
			if d.house.site != site:
				G.apply(d,"move_home",site)
			var items := S.at_home(d,site)
			var index := _offer_index(items)
			var prior := false
			for i in maxi(0,index):
				prior = prior or items[i].verb == "visit_home"
			var bill: String = str(items[index].words).to_lower() if index >= 0 else ""
			_check(d.house.site == site and R.valid(d) and index == items.size()-1 and index > 0 \
				and prior and bill.contains("bark") and bill.contains("moss"),
				"Offer follows existing choices and shows the bill %s / %s" % [site,occupied])
			_check(_offer_index(S.at_home(d,1-site)) == -1,"Wrong plot has no offer %s" % site)
			var busy := d.duplicate(true)
			busy.house.carry = true
			_check(_offer_index(S.at_home(busy,site)) == -1,"Full hands hide the offer %s" % site)
			busy = d.duplicate(true)
			busy.habitat.moving = 0
			_check(_offer_index(S.at_home(busy,site)) == -1,"A carried pot hides the offer %s" % site)
			busy = d.duplicate(true)
			busy.ferry.tray.append({"tag":9})
			_check(_offer_index(S.at_home(busy,site)) == -1,"A carried tray hides the offer %s" % site)
			busy = d.duplicate(true)
			busy.river.board = 0
			_check(_offer_index(S.at_home(busy,site)) == -1,"A carried board hides the offer %s" % site)


func _initialize() -> void:
	_geometry()
	_offers()
	quit(1 if failures else 0)
