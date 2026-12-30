extends "res://tests/sandboxed_test.gd"
## Geometry stays fixed while the water rolls over the stones. Compare the
## actual indexed outlines with both skiff routes and both moorings.
const ROCK := preload("res://features/hollow/glen/rain/shore_stones.gd")
const R := ROCK.RILL
const TRACK := preload("res://features/hollow/glen/rain/race.gd")
const PAPER := preload("res://features/hollow/glen/rain/fold_boat.gd")
const L := TRACK.L
const W := TRACK.W
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 8:
			push_error("FAIL: " + why)

func _run() -> void:
	var rill := R.new()
	for lane: int in [0,-1,1]:
		rill._paths.append(rill._path(lane))
	root.add_child(rill)
	var stones := ROCK.new()
	rill.add_child(stones)
	var start := Time.get_ticks_usec()
	stones.setup(rill)
	print("Build us ",Time.get_ticks_usec()-start)
	stones.setup(rill)
	_check(stones.footprint!=null and stones.footprint.get_width()==ROCK.SHADE.RES.x,"Baked texture")
	# Only alpha can darken the soil at a root. It must never be
	# mistaken for a water line, even at the highest fill.
	var no_stones: Array[Dictionary] = []
	var shadow := ROCK.SHADE.field(no_stones, rill)
	for side: int in [-1,1]:
		for t: float in [.094,.906]:
			var pt := ROCK.SHADE.ARCH.root_point(side,t)
			var xy := Vector2i(((Vector2(pt.x,pt.z)-ROCK.SHADE.ORIGIN)/ROCK.SHADE.STEP).floor())
			var pixel := shadow.get_pixelv(xy)
			_check(pixel.r+pixel.g+pixel.b==0.0 and pixel.a>.47, "A grounded foot leaves the tide alone")
		var high := ROCK.SHADE.ARCH.root_point(side,.5)
		var mid := Vector2i(((Vector2(high.x,high.z)-ROCK.SHADE.ORIGIN)/ROCK.SHADE.STEP).floor())
		_check(shadow.get_pixelv(mid).a==0.0,"Clear water under the arch")
	var rock := stones.get_child(0) as MeshInstance3D
	_check(stones.get_child_count()==1 and rock.mesh.get_surface_count()==1,"Batch once")
	_check(stones.find_children("*","CollisionObject3D",true,false).is_empty(),"No new obstacles")
	var a := rock.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	_check(pos.size()==norm.size() and indices.size()==3*stones.triangles,"One matched surface")
	_check(stones.triangles>0 and stones.triangles<=ROCK.MAX_FACES,"Stone budget")
	var gap := INF
	var risk := {}
	var rooted := true
	var min_peg := INF
	var min_dock := INF
	var capped := 0
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var blades := 0
	var finite := true
	for i in pos.size():
		var at := pos[i]
		if uv[i].y > 1.5:
			blades += 1
		finite = finite and at.is_finite() and norm[i].is_finite() and absf(norm[i].length()-1.0)<0.001
		var here := Vector2(absf(at.x),at.z)
		var dist := (here-Vector2(L.RAFT_X,L.RAFT_Z)).abs()-L.RAFT_HALF
		min_dock = minf(min_dock,dist.max(Vector2.ZERO).length())
		for z: float in [-5.93,-6.27]:
			min_peg = minf(min_peg,here.distance_to(Vector2(1.92,z)))
	_check(blades >= 70 and blades % 35 == 0,"Folded leaves grow together on the larger caps")
	var complete := true
	for i in range(0,indices.size(),3):
		var u := pos[indices[i+1]] - pos[indices[i]]
		var v := pos[indices[i+2]] - pos[indices[i]]
		complete = complete and u.cross(v).length_squared()>1.0e-19
	_check(complete,"Closed poles and no slivers of zero area")
	print("Moss shoots ",int(blades/7.0))
	_check(finite,"Finite stones and unit normals")
	_check(min_peg>.031 and min_dock>.007,"Leave the pegs and both rafts clear %.4f / %.4f"%[min_peg,min_dock])
	for item: Dictionary in stones.sites:
		var xz := Vector2(item.at.x,item.at.z)
		rooted = rooted and item.at.y < rill.surface_height(xz)
		capped += int(item.cap)
	_check(rooted and capped>10 and capped<stones.sites.size(),"A mixture of buried stones and mossy rims")
	stones.present(.0,1.0)
	_check(stones._state.is_equal_approx(Vector2(R.LEVEL_LOW,R.LEVEL_HIGH)),"The two wet edges follow their own fill")
	stones.present(1.0,.0)
	_check(stones._state.is_equal_approx(Vector2(R.LEVEL_HIGH,R.LEVEL_LOW)),"Reverse the fork")
	for s in 4:
		stones.set_season(s)
		_check(stones._mat.get_shader_parameter(&"season")==s,"Independent seasonal moss")
	for side in 2:
		for fill in range(W.LIFT,W.DEEP+1):
			for i in 121:
				var t := float(i)/120.0
				var boat := TRACK.frame(side,float(fill)/W.DEEP,t,6.0*t)
				for item: Dictionary in stones.sites:
					if boat.origin.distance_squared_to(item.at)>.31:
						continue
					for vertex: Vector3 in PAPER.R:
						var offset: Vector3 = (boat*vertex)-item.at
						var margin := Vector2(offset.x,offset.z).length()-1.24*float(item.r)
						gap = minf(gap,margin)
						if margin<.025:
							risk[item.at] = minf(risk.get(item.at,1.0),margin)
	if not risk.is_empty():
		print("Closest rocks ",risk)
	_check(is_finite(gap) and gap>.006,"Folded bow and stern have room %.5f"%gap)
	print("River stones ",stones.sites.size()," triangles ",stones.triangles,
		" closest paper ",gap," peg ",min_peg," dock ",min_dock," checks ",checks," failures ",failures)
	rill.free()
	quit(1 if failures else 0)
