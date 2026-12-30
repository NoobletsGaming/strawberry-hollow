extends "res://tests/sandboxed_test.gd"
## Surface landmarks, mature posture and temporary hand cues for Glade blooms.

const BED := preload("res://features/hollow/glen/blooms/bed.gd")
const KINDS := ["bell", "star", "cup", "lantern", "plume", "moon"]
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _surface_site(bed, arrays: Array, morphs: Array, vertex: int) -> Vector3:
	# Evaluate the vertex shader from the actual mesh attributes, independently
	# of the landmark metadata used by the bed.
	var value: float = bed._growth * 5.0
	if value > 3.0:
		value = 3.0 + (value - 3.0) * lerpf(bed._opening, 1.0, bed._breath)
	var lower := mini(4, floori(value))
	var weight := smoothstep(0.0, 1.0, value - lower)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var a: Vector3 = base[vertex] if lower == 0 else morphs[lower - 1][Mesh.ARRAY_VERTEX][vertex]
	var b: Vector3 = morphs[lower][Mesh.ARRAY_VERTEX][vertex]
	var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][vertex]
	var info: Vector2 = arrays[Mesh.ARRAY_TEX_UV2][vertex]
	var lift: Vector3 = bed._lift
	var p := a.lerp(b, weight) + lift * info.y
	var flutter: Vector2 = bed._flutter_value()
	var tip := sin(PI * uv.y)
	if info.x > 0.5 and info.x < 1.5:
		var leaf_id := floorf((uv.x + 2.0) * 0.25)
		var leaf_u := uv.x - 4.0 * leaf_id
		var selected := 1.0 if absf(leaf_id - 1.0) < 0.5 else 0.0
		var gain := 0.20 if bed._touch_site == 0 else lerpf(0.16, 1.0, selected)
		var roll := -1.0 if bed._touch_site == 2 else 1.0
		p.y += flutter.x * tip * (0.022 + 0.016 * leaf_u * roll) * gain
		p.x += flutter.y * tip * 0.009 * gain
	elif info.x > 2.5 and info.x < 4.5:
		var gain := 1.0 if bed._touch_site == 0 else 0.22
		p.y += flutter.y * tip * 0.013 * sin(p.x * 8.0 + 0.8) * gain
	var lean: Vector2 = bed._bend * info.y
	if lean.length() > 0.00001:
		p = p.rotated(Vector3(lean.y, 0.0, -lean.x).normalized(), lean.length())
	var nod: Vector3 = bed._nod
	p += nod * smoothstep(0.08, 1.0, info.y)
	return bed._flower.transform * p

func _run() -> void:
	var bed := BED.new()
	root.add_child(bed)
	bed.setup(0)
	bed.present({}, 0.0, false, 0, false)
	_check(not bed.breathe(), "Empty beds ignore breath cues")
	for kind in KINDS.size():
		for shape in 3:
			var plant := {"species": KINDS[kind], "form": shape, "seed": 90 + kind * 3 + shape}
			bed.present(plant, 0.4, false, 0, true)
			_check(not bed.breathe(), "Young shoots ignore breath cues")
			bed.open_amount(1.0)
			bed.advance(2.0, 8.0)
			bed.present(plant, 1.0, false, 0, true)
			var head_open: Vector3 = bed._head
			var mesh := bed._flower.mesh as ArrayMesh
			var data: Dictionary = mesh.get_meta(&"glen_tickle_sites")
			var arrays: Array = mesh.surface_get_arrays(0)
			var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var morphs: Array = mesh.surface_get_blend_shape_arrays(0)
			var ids: PackedInt32Array = data.indices
			_check(ids.size() == 3 and morphs.size() == 5, "Three landmarks and five morphs")
			for pose in 6:
				var vertices: PackedVector3Array = base if pose == 0 else morphs[pose - 1][Mesh.ARRAY_VERTEX]
				var sites: PackedVector3Array = data.poses[pose]
				for site in 3:
					_check(sites[site].distance_to(vertices[ids[site]]) < 0.0001,
						"%s form %d pose %d site %d is on the actual mesh" % [KINDS[kind], shape, pose, site])
			bed.open_amount(0.0)
			bed.advance(2.0, 8.0)
			_check(head_open.distance_to(bed._head) < 0.0001,
				"%s form %d keeps its mature stem while closed" % [KINDS[kind], shape])
			var closed_sites := bed.tickle_sites()
			_check(closed_sites.size() == 3 and closed_sites[1].distance_to(closed_sites[2]) > 0.002,
				"Closed flower retains both leaf faces")
			_check(bed.breathe(1.0), "A mature flower accepts a breath cue")
			bed.advance(0.4, 8.0)
			_check(bed._display_opening() > 0.9 and bed._opening == 0.0 and bed._open_target == 0.0,
				"Breath opens the flower without changing the natural opening target")
			_check(head_open.distance_to(bed._head) < 0.0001, "Breathing keeps the mature stem in place")
			var breath_now: float = bed._breath
			bed.breathe(1.0)
			_check(absf(bed._breath - breath_now) < 0.0001, "Repeated cues join the current pose")
			bed.advance(2.0, 8.0)
			_check(bed._display_opening() == 0.0 and bed._breath == 0.0,
				"The temporary opening settles back to the natural pose")
			for site in 3:
				bed.respond_at("tickle", site)
				bed.advance(0.08, 8.0)
				var moving := bed.tickle_sites()
				_check(bed._touch_site == site and moving.size() == 3 and moving[site].is_finite(),
					"Each contact site has a finite moving landmark")
				for mark in 3:
					var surface := _surface_site(bed, arrays, morphs, ids[mark])
					_check(surface.distance_to(moving[mark]) < 0.001,
						"A moving landmark agrees with the deformed mesh vertex")
				bed.advance(2.0, 8.0)
				_check(bed._flutter_value().length() < 0.0001, "Tickle motion settles")
			bed.open_amount(0.43)
			bed.present(plant, 0.91, true, 0, true)
			bed.aim_petal(bed.bloom_point() + Vector3(0.04, -0.16, 0.0), 1.0)
			bed.advance(0.7, 8.0)
			var partial := bed.tickle_sites()
			for mark in 3:
				var surface := _surface_site(bed, arrays, morphs, ids[mark])
				_check(surface.distance_to(partial[mark]) < 0.001,
					"Landmarks track partial opening, thirst and the hand nod")
			bed.aim_petal(Vector3.INF, 0.0)
	bed.free()
	if failures == 0:
		print("PASS: Bloom shapes, surface landmarks and hand cues")
	quit(1 if failures else 0)
