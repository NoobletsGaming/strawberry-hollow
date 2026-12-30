extends "res://tests/sandboxed_test.gd"
## The extra soil is outside the wet crest and inside the existing safe margin.
## Compare the actual rendered triangles with the original bed and stone seats.

const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const PROFILE := preload("res://features/hollow/glen/rain/shape.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const STONES := preload("res://features/hollow/glen/rain/shore_stones.gd")
const LANDINGS := preload("res://features/hollow/glen/rain/landings.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			push_error("FAIL: " + detail)

func _data(mesh: Mesh) -> Dictionary:
	var a := mesh.surface_get_arrays(0)
	return {"v": a[Mesh.ARRAY_VERTEX], "i": a[Mesh.ARRAY_INDEX]}

## Vertical intersection with the actual indexed triangles, in runnels space.
func _height(data: Dictionary, p: Vector2) -> float:
	var v: PackedVector3Array = data.v
	var ids: PackedInt32Array = data.i
	var result := -INF
	for k in range(0, ids.size(), 3):
		var a := v[ids[k]]
		var b := v[ids[k+1]]
		var c := v[ids[k+2]]
		if p.x < minf(a.x,minf(b.x,c.x))-0.00001 or p.x > maxf(a.x,maxf(b.x,c.x))+0.00001 \
			or p.y < minf(a.z,minf(b.z,c.z))-0.00001 or p.y > maxf(a.z,maxf(b.z,c.z))+0.00001:
			continue
		var ab := Vector2(b.x-a.x,b.z-a.z)
		var ac := Vector2(c.x-a.x,c.z-a.z)
		var q := p-Vector2(a.x,a.z)
		var det := ab.cross(ac)
		if absf(det) < 0.0000000001:
			continue
		var u := q.cross(ac)/det
		var w := ab.cross(q)/det
		if u >= -0.00001 and w >= -0.00001 and u+w <= 1.00001:
			result = maxf(result,a.y+u*(b.y-a.y)+w*(c.y-a.y))
	return result

func _soil(p: Vector2) -> float:
	return maxf(RILL._pool_soil(p,RILL.LEFT),RILL._pool_soil(p,RILL.RIGHT))

## The blue tag selects the soil material only. Alpha blends it into the
## original bank, without asking the renderer for a transparent surface.
func _material_checks(soil_mesh: Mesh, bank_mesh: Mesh) -> void:
	var soil_colors: PackedColorArray = soil_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var bank_colors: PackedColorArray = bank_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var soft := 0
	var full := 0
	var buried := 0
	for c: Color in soil_colors:
		_check(c.b > 0.99, "Only the skirt carries the soil tag")
		_check(c.a >= 0.0 and c.a <= 1.0, "The soil blend is bounded")
		if c.a < 0.05:
			buried += 1
		elif c.a > 0.95:
			full += 1
		else:
			soft += 1
	_check(buried > 0 and soft > 0 and full > 0, "The material has a buried edge, fade and core")
	for c: Color in bank_colors:
		_check(c.b < 0.01, "The original bank retains its bark material")
	_check(is_zero_approx(RILL._soil_material_weight(0.12,0.12,0.12)), "No soil colour at the intersection")
	_check(is_zero_approx(RILL._soil_material_weight(0.20,0.0,0.0)), "No soil colour below the floor")
	_check(is_equal_approx(RILL._soil_material_weight(0.20,0.0,0.10),1.0), "Full colour above the floor")
	var previous := 0.0
	for i in 101:
		var w := RILL._soil_material_weight(float(i)*0.001,0.0,0.10)
		_check(w >= previous-0.00001, "The transition increases smoothly with separation")
		previous = w

## Match regatta's two working poses, including its temporary lateral lead.
## The full beetle, limbs and paddle tips fit within 14 cm of the pose origin.
## Separation in Z excludes the entire rendered skirt, not only the foot centre.
func _helper_checks(rill: Node3D, soil: Dictionary) -> void:
	var v: PackedVector3Array = soil.v
	var ids: PackedInt32Array = soil.i
	var edge := INF
	for id: int in ids:
		edge = minf(edge,v[id].z)
	_check(edge >= -6.45, "No skirt faces reach the beetle approach")
	var land := LANDINGS.new()
	root.add_child(land)
	land.setup(rill)
	for side: int in [LANDINGS.LEFT,LANDINGS.RIGHT]:
		for slot in 2:
			for step in 101:
				var g := float(step)/100.0
				var frame: Transform3D = land.helper_pose(side,slot,g)
				var lead := 1.0-smoothstep(.17,.80,g)
				frame.origin.x += float(side)*lead*.12*(1.0 if slot else -1.0)
				frame.origin.z += lead*(.085 if slot else -.085)
				var p := Vector2(frame.origin.x,frame.origin.z)
				var floor_y: float = land.helper_floor(side,p,g)
				_check(frame.origin.z+.14 < edge-.05, "Beetle and paddles stay clear of the skirt")
				_check(is_finite(floor_y), "The helper has a finite support height")
	land.free()

func _run() -> void:
	var rill := RILL.new()
	root.add_child(rill)
	rill.setup()
	var bank_mesh := (rill.get_node("HollowBark") as MeshInstance3D).mesh
	var soil_mesh := (rill.get_node("PoolSoil") as MeshInstance3D).mesh
	var bed := _data(bank_mesh)
	var soil := _data(soil_mesh)
	_material_checks(soil_mesh,bank_mesh)
	_helper_checks(rill,soil)
	_check(rill.find_children("*","CollisionObject3D",true,false).is_empty(), "No new collision")
	_check(not rill.is_processing() and not rill.is_physics_processing(), "No frame work")
	var vertices: PackedVector3Array = soil.v
	var indices: PackedInt32Array = soil.i
	_check(float(indices.size())/3.0 < 7000.0, "The soil adds fewer than 7,000 triangles")
	for p: Vector3 in vertices:
		var q := Vector2(p.x,p.z)
		var old := rill.surface_height(q)
		_check(p.is_finite(), "Finite soil vertices")
		if p.y > old+0.001:
			_check(PROFILE.gap(PROFILE.PLACE+q) < 0.3001, "Raised soil stays outside the walking clearance")
			_check(p.y < 0.345, "The old crest remains the highest bank")
	for k in range(0,indices.size(),3):
		var a := vertices[indices[k]]
		var b := vertices[indices[k+1]]
		var c := vertices[indices[k+2]]
		_check((b-a).cross(c-a).y > 0.0, "Soil triangles face upward")
	for side: int in [RILL.LEFT,RILL.RIGHT]:
		var centre := Vector2(float(side)*RILL.POOL_X,RILL.POOL_Z)
		# The complete water disk and all of the moving boat's channel stay fixed.
		for j in 48:
			var a := TAU*float(j)/48.0
			for r: float in [0.0,0.60,RILL.POOL_WATER_EDGE]:
				var p := centre+Vector2(cos(a),sin(a))*RILL.POOL_RADIUS*RILL._pool_wobble(a,side)*r
				_check(_soil(p) <= rill.surface_height(p)+0.0001, "Pool interior is unchanged")
		for j in 41:
			var t := lerpf(0.18,1.0,float(j)/40.0)
			var frame := RILL.channel_pose(side,t,0.5)
			for dx: float in [-0.20,0.0,0.20]:
				var q := frame.origin+frame.basis.x*dx
				var xz := Vector2(q.x,q.z)
				_check(_soil(xz) <= rill.surface_height(xz)+0.0001, "The channel and boat strip stay clear")
		# Compare the visible outer cross-section against the original bank.
		var a := 0.0 if side > 0 else PI
		var dir := Vector2(cos(a),sin(a))*RILL.POOL_RADIUS*RILL._pool_wobble(a,side)
		var prev_old := INF
		var prev_new := INF
		var old_slope := 0.0
		var new_slope := 0.0
		for j in 33:
			var r := RILL.POOL_CREST+0.001+float(j)*0.012
			var p := centre+dir*r
			var floor_y := MAP.turf_height(PROFILE.PLACE+p)-PROFILE.ORIGIN.y
			var old := maxf(floor_y,_height(bed,p))
			var raised := maxf(old,_height(soil,p))
			if j > 0:
				var run := dir.length()*0.012
				old_slope = maxf(old_slope,absf(old-prev_old)/run)
				new_slope = maxf(new_slope,absf(raised-prev_new)/run)
			prev_old = old
			prev_new = raised
		_check(new_slope < old_slope*0.95, "The outward bank is gentler in the rendered mesh")
	# The walking route and every named stance remain on their original ground.
	for i in PROFILE.AROUND.size():
		var a: Vector2 = PROFILE.AROUND[i]
		var b: Vector2 = PROFILE.AROUND[(i+1)%PROFILE.AROUND.size()]
		for j in 9:
			var p := a.lerp(b,float(j)/8.0)
			_check(_soil(p) <= RILL.OUTSIDE+0.0001, "The walking route stays clear")
	for p: Vector2 in [PROFILE.LEAF,PROFILE.STONE,PROFILE.LAUNCH,PROFILE.WATCH,PROFILE.LOOK,PROFILE.TURN]:
		_check(_soil(p) <= RILL.OUTSIDE+0.0001, "Named action stances stay clear")
	# The actual stones retain contact with the rendered bank or its new cover.
	var stones := STONES.new()
	root.add_child(stones)
	stones.setup(rill)
	for site: Dictionary in stones.sites:
		var at: Vector3 = site.at
		var size: Vector3 = site["size"]
		var p := Vector2(at.x,at.z)
		var support := maxf(_height(bed,p),_height(soil,p))
		_check(support >= at.y-maxf(0.015,size.y*0.35), "Stone centres meet the rendered bank")
	stones.free()
	rill.free()
	print("Pool skirt: ",checks," checks, ",failures," failures, ",int(float(indices.size())/3.0)," added triangles")
	quit(1 if failures else 0)
