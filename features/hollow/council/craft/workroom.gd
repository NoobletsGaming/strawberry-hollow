extends Node3D
## A workroom in the hollow of the existing trunk. One occupied window,
## a shelf for the old binding and space to pull the measuring cord taut.

const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const BASKET := preload("res://assets/environment/grove_props/woven_basket.glb")
const CUP := preload("res://assets/environment/grove_props/acorn_cup_chipped.glb")
const LOOP := preload("res://assets/environment/grove_props/berry_sling_slack.glb")
const YARN := preload("res://features/hollow/moss/loom.gd")
const FORM := preload("res://features/hollow/art/forms.gd")
const STONE := preload("res://features/hollow/council/craft/hearth_stone.gdshader")
const FLAME := preload("res://features/hollow/council/craft/flame.gdshader")
const BARK := preload("res://features/hollow/council/craft/window_bark.gdshader")
const HEARTH_ITEMS := preload("res://features/hollow/council/craft/hearth_items.gd")
const BENCH_GRAIN := preload("res://features/hollow/council/craft/bench_grain.gdshader")
const HEARTH_AT := Vector3(1.26, 2.81, -35.79)
const HEARTH_SIZE := Vector3(1.30, 1.22, 0.40)
const BENCH_AT := Vector3(2.08, 2.435, -34.45)
const BENCH_SIZE := Vector3(1.06, 0.47, 0.62)
const BENCH_YAW := -0.17
var _kit: KIT

func build(kit: KIT) -> void:
	_kit = kit
	var window := Node3D.new()
	window.name = "OneWindow"
	add_child(window)
	window.position = Vector3(-0.65, 3.84, -35.96)
	# A deep outer rim overlaps the grain. The left half stays in shade.
	_window_housing(window)
	kit.loop(window, Vector3(0, 0, 0.29), 0.693, "81442b")
	kit.loop(window, Vector3(0, 0, 0.42), 0.552, "532d26")
	kit.oval(window, Vector3(0, 0, 0.44), Vector3(0.475, 0.47, 0.042), "ffdf80")
	for x: float in [-0.16, 0.16]:
		kit.rod(window, Vector3(x, -0.46, 0.496), Vector3(x, 0.46, 0.496), 0.022, "845034")
	kit.rod(window, Vector3(-0.478, -0.03, 0.495), Vector3(0.478, -0.03, 0.495), 0.023, "845034")
	kit.oval(window, Vector3(0, -0.455, 0.438), Vector3(0.62, 0.067, 0.21), "9b643d")
	_window_weave(window.position)
	for i in 3:
		var x := -0.39 + i * 0.102
		var site := Vector3(x, -0.315, 0.524)
		kit.oval(window, site, Vector3(0.054, 0.096, 0.057), "ac6132" if i == 0 else "6b4b31")
		kit.oval(window, site + Vector3.UP * 0.084, Vector3(0.053, 0.020, 0.057), "c4955b")
	_glow(Vector3(-0.66, 3.68, -35.12), Color("ffbe6c"), 0.83, 2.31)
	_hearth()
	_contacts()
	# The gaps and empty space on the bench are deliberate. The chipped
	# bowl and the grass loop are the two pieces of unfinished work.
	_bench()
	_cup_mat(Vector3(2.30, 2.464, -34.49))
	_prop(CUP, Vector3(2.30, 2.480, -34.49), 1.07, -0.34)
	_prop(LOOP, Vector3(1.94, 2.47, -34.36), 0.47, 1.25)
	_prop(BASKET, Vector3(-1.76, 2.2, -34.16), 0.71, 0.63)
	for j in 5:
		var berry := Vector3(-1.76 + 0.071 * sin(2.3 * j), 2.424 + 0.019 * j, -34.16 + 0.077 * cos(2.3 * j))
		kit.oval(self, berry, Vector3.ONE * 0.053, "a7364b" if j % 2 else "cf5652")

func _contacts() -> void:
	# The wall bounds the trunk. These two pieces project into the clearing.
	var solid := StaticBody3D.new()
	solid.name = "WorkroomContacts"
	add_child(solid)
	for item: Array in [[HEARTH_AT, HEARTH_SIZE, 0.0], [BENCH_AT, BENCH_SIZE, BENCH_YAW]]:
		var shape := BoxShape3D.new()
		shape.size = item[1]
		var contact := CollisionShape3D.new()
		contact.position = item[0]
		contact.rotation.y = item[2]
		contact.shape = shape
		solid.add_child(contact)

func _window_shell_point(t: float, a: float) -> Vector3:
	# The old branch flares into the trunk. Its narrow cut end surrounds the
	# window, while the broad end disappears into the living wood behind it.
	var flare := smoothstep(0.0, 0.88, t)
	var ripple := 1.0 + 0.026 * sin(5.0 * a + t * 2.1) + 0.014 * cos(9.0 * a - t * 3.2)
	var x := (0.673 + 0.31 * flare) * cos(a) * ripple - 0.11 * flare
	var y := (0.652 + 0.25 * flare) * sin(a) * ripple + 0.035 * flare
	return Vector3(x, y, lerpf(0.34, -1.64, t))

func _window_housing(window: Node3D) -> void:
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := ShaderMaterial.new()
	bark.shader = BARK
	body.set_material(bark)
	const SIDES := 48
	for row in 25:
		var t := float(row) / 24.0
		for j in SIDES + 1:
			var a := TAU * float(j) / SIDES
			var at := _window_shell_point(t, a)
			var normal := Vector3(cos(a), sin(a), 0.17).normalized()
			body.set_normal(normal)
			body.set_uv(Vector2(float(j) / SIDES, t))
			body.add_vertex(at)
			if row and j:
				var k := row * (SIDES + 1) + j
				for v: int in [k-SIDES-2, k-SIDES-1, k-1, k-1, k-SIDES-1, k]:
					body.add_index(v)
	# The cut face closes the space between the glass and the bark.
	var face_start := 25 * (SIDES + 1)
	for row in 5:
		var t := float(row) / 4.0
		for j in SIDES + 1:
			var a := TAU * float(j) / SIDES
			var inside := Vector3(0.465 * cos(a), 0.458 * sin(a), 0.421)
			var at := inside.lerp(_window_shell_point(0.0, a), t)
			body.set_normal(Vector3(0.20 * cos(a), 0.20 * sin(a), 1.0).normalized())
			# Negative V marks the exposed cut, with V measuring the growth rings
			# from the glass opening out to the bark.
			body.set_uv(Vector2(float(j) / SIDES, -1.0 - t))
			body.add_vertex(at)
			if row and j:
				var k := face_start + row * (SIDES + 1) + j
				for v: int in [k-SIDES-2, k-1, k-SIDES-1, k-1, k, k-SIDES-1]:
					body.add_index(v)
	var housing := MeshInstance3D.new()
	housing.name = "GraftedWindow"
	housing.mesh = body.commit()
	window.add_child(housing)
	# Raised strands follow the length of the branch and tuck under the lip.
	var ridges := YARN.new()
	for j in 19:
		var pts := []
		for row in 15:
			var t := float(row) / 14.0
			var a := TAU * float(j) / 19.0 + 0.045 * sin(t * 7.0 + j * 1.3)
			pts.append(_window_shell_point(t, a) + Vector3(cos(a), sin(a), 0.0) * 0.002)
		ridges.cord(pts, [0.001, 0.006, 0.009, 0.008, 0.006, 0.003],
			"865237" if j % 3 else "573925", 5)
	ridges.piece(window, "WindowBarkRidges")

func _hearth() -> void:
	# The little seed hearth is set into the root beside the window. The soot
	# stays behind the voussoirs and the kindling rests on the hearthstone.
	var hearth := Node3D.new()
	hearth.name = "SeedHearth"
	hearth.position = Vector3(1.26, 2.20, -35.99)
	add_child(hearth)
	var stone := FORM.new()
	stone.oval(Vector3(0, 0.59, 0.06), Vector3(0.48, 0.53, 0.13), Color("302c29"))
	# A bed of ash covers the hearthstone beneath the embers. The meadow
	# remains outside the firebox, behind the raised stone lip.
	stone.oval(Vector3(0, 0.174, 0.265), Vector3(0.386, 0.021, 0.229),
		Color("51463b"), Basis.IDENTITY, 24, 9, 0.0, 0.26)
	for i in 9:
		var ash := Vector3(-0.32 + 0.079 * i, 0.194 + 0.003 * sin(i * 2.1),
			0.40 + 0.025 * sin(i * 1.7))
		stone.oval(ash, Vector3(0.025, 0.008, 0.018), Color("79685a") if i % 3 else Color("3a332d"),
			Basis(Vector3.UP, i * 0.83), 9, 6, 0.30)
	var tones: Array[Color] = [Color("77766a"), Color("95856b"), Color("706c60"), Color("a49172")]
	var masonry := SurfaceTool.new()
	masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	var finish := ShaderMaterial.new()
	finish.shader = STONE
	masonry.set_material(finish)
	_block(masonry, PackedVector2Array([Vector2(-0.69,0.01), Vector2(0.69,0.01),
		Vector2(0.65,0.16), Vector2(-0.65,0.16)]), 0.55, 0.65, Color("9e7958"))
	for s: float in [-1.0, 1.0]:
		for j in 3:
			var low := 0.165 + j * 0.161
			var high := low + 0.151
			var corner := 0.64 + 0.016 * sin(j * 2.0 + s)
			_block(masonry, PackedVector2Array([Vector2(s*0.355,low), Vector2(s*corner,low+0.012),
				Vector2(s*(corner-0.01),high), Vector2(s*0.36,high-0.005)]),
				0.33+0.012*(j%2), 0.26, tones[(j + (1 if s > 0 else 0)) % 4])
	for j in 9:
		var a := PI * float(j) / 9.0 + 0.012
		var b := PI * float(j + 1) / 9.0 - 0.012
		var outer := 1.06 if j == 4 else 1.0 + 0.023 * sin(j * 2.8)
		var shape := PackedVector2Array([
			Vector2(0.35*cos(a), 0.63+0.34*sin(a)),
			Vector2(0.65*outer*cos(a), 0.63+0.56*outer*sin(a)),
			Vector2(0.65*outer*cos(b), 0.63+0.56*outer*sin(b)),
			Vector2(0.35*cos(b), 0.63+0.34*sin(b))])
		_block(masonry, shape, 0.34 + 0.011 * (j%2), 0.27, tones[(j + 2) % 4])
		if j in [1, 3, 6, 8]:
			var at := Vector3(0.50*cos((a+b)*0.5), 0.63+0.46*sin((a+b)*0.5), 0.345+0.011*(j%2))
			stone.path(at+Vector3(-0.031,0.019,0), at+Vector3(0.003,0.011,0.001),
				at+Vector3(0.014,-0.021,0), 0.0028, 0.0008, Color("615849"), 5, 5)
	var frame := MeshInstance3D.new()
	frame.name = "CutStoneArch"
	frame.mesh = masonry.commit()
	hearth.add_child(frame)
	# Split pieces lie across each other, with pale cut ends facing the room.
	for j in 3:
		var p := Vector3(-0.24 + j * 0.16, 0.23 + 0.027 * (j % 2), 0.25)
		var q := p + Vector3(0.20 if j != 1 else -0.17, 0.075, -0.20)
		stone.path(p, p.lerp(q, 0.5) + Vector3.UP * 0.026, q, 0.034, 0.024, Color("634131"), 6, 8, 0.05)
		stone.oval(p, Vector3(0.029, 0.027, 0.022), Color("d4a473"), Basis.IDENTITY, 10, 7)
	# A creeping shoot catches on one side of the old arch.
	stone.path(Vector3(-0.64,0.26,0.35), Vector3(-0.67,0.86,0.36), Vector3(-0.12,1.22,0.35),
		0.012, 0.004, Color("67743d"), 13, 7)
	for j in 7:
		var t := float(j)/6.0
		var p := Vector3(-0.64+0.46*t*t, 0.49+0.72*t, 0.355)
		var d := Vector3(-0.074 if j%2 else 0.084, 0.083, 0.018)
		var ang := atan2(-d.x,d.y)
		stone.oval(p+d*0.50, Vector3(0.033,0.065,0.014), Color("84984d") if j%2 else Color("74883f"),
			Basis(Vector3.BACK,ang), 10, 7, 0.44)
	stone.finish(hearth, "HearthstoneAndKindling")
	var ember := FORM.new()
	for j in 7:
		var p := Vector3(-0.26 + j * 0.085, 0.23 + 0.016 * sin(j * 2.4), 0.24 + 0.035 * cos(j * 1.7))
		ember.oval(p, Vector3(0.042, 0.022, 0.040), Color("cf7035") if j % 2 else Color("9d3c28"),
			Basis(Vector3.UP, j * 0.71), 9, 6, 0.28)
	_flame(ember, Vector3(-0.20,0.24,0.17), -0.078, 0.36, 0.077, false)
	_flame(ember, Vector3(0.14,0.24,0.16), 0.092, 0.39, 0.070, false)
	_flame(ember, Vector3(-0.042,0.24,0.19), 0.036, 0.60, 0.115, false)
	_flame(ember, Vector3(-0.070,0.25,0.265), -0.021, 0.39, 0.069, true)
	_flame(ember, Vector3(0.082,0.25,0.25), 0.024, 0.27, 0.052, true)
	for j in 3:
		var spark := Vector3(-0.13 + 0.12*j, 0.66 + 0.072*sin(j*2.1), 0.23)
		ember.oval(spark, Vector3(0.008,0.019,0.008), Color("fcb55b"), Basis.IDENTITY, 8, 6, 0.42)
	var glow := ShaderMaterial.new()
	glow.shader = FLAME
	ember.finish(hearth, "BankedEmbers", glow, false)
	HEARTH_ITEMS.new().build(hearth)
	_glow(Vector3(1.26, 2.68, -35.62), Color("ff983f"), 0.58, 2.25)

func _flame(form, base: Vector3, bend: float, height: float, width: float, core: bool) -> void:
	# Rounded curling volumes, with a deep orange edge and a pale inner face.
	var around := 12
	for i in 15:
		var t := float(i) / 14.0
		var fullness := maxf(0.008, pow(maxf(0.0, sin(PI * pow(t, 0.65))), 0.72))
		var p := base + Vector3(bend * sin(t * PI * 0.72) * t, height*t, -0.017*t)
		for j in around + 1:
			var a := TAU*j/around
			var n := Vector3(cos(a), 0.20, sin(a)).normalized()
			var front := maxf(0.0, sin(a))
			var edge := Color("d55421") if not core else Color("f49130")
			var hot := Color("ffae3d") if not core else Color("ffe69a")
			var tone := edge.lerp(hot, clampf(0.20 + 0.57*front + 0.23*(1.0-t), 0.0, 1.0))
			form.put(p + Vector3(cos(a)*width*fullness, 0, sin(a)*width*0.37*fullness), n, tone.srgb_to_linear())
		if i:
			form.connect_strip(form.vertices.size() - 2*(around+1), around, true)

func _facet(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, tint: Color) -> void:
	for point: Vector3 in [a, b, c]:
		surface.set_normal(normal)
		surface.set_color(tint.srgb_to_linear())
		surface.add_vertex(point)

func _block(surface: SurfaceTool, shape: PackedVector2Array, front: float, depth: float, tint: Color) -> void:
	# A bevel at each cut edge catches the firelight without rounding the
	# stones into identical pebbles. The front remains a broad, flat face.
	var centre := Vector2.ZERO
	for point: Vector2 in shape:
		centre += point
	centre /= float(shape.size())
	var inset := PackedVector3Array()
	var rim := PackedVector3Array()
	for point: Vector2 in shape:
		var inner := point.lerp(centre, 0.15)
		inset.append(Vector3(inner.x,inner.y,front))
		rim.append(Vector3(point.x,point.y,front-0.028))
	for i in range(1, shape.size()-1):
		_facet(surface,inset[0],inset[i],inset[i+1],Vector3.BACK,tint)
	for i in shape.size():
		var j := (i+1) % shape.size()
		var edge := (rim[j]-rim[i]).normalized()
		var midpoint := (rim[i]+rim[j])*0.5
		var out := midpoint - Vector3(centre.x,centre.y,midpoint.z)
		out = (out - edge*out.dot(edge)).normalized()
		var bevel := (out + Vector3.BACK*1.15).normalized()
		_facet(surface,inset[i],rim[i],rim[j],bevel,tint.lightened(0.06))
		_facet(surface,inset[i],rim[j],inset[j],bevel,tint.lightened(0.06))
		var shift := Vector3.FORWARD * depth
		_facet(surface,rim[i],rim[i]+shift,rim[j]+shift,out,tint.darkened(0.24))
		_facet(surface,rim[i],rim[j]+shift,rim[j],out,tint.darkened(0.24))

func _window_weave(at: Vector3) -> void:
	# Leaves are folded over the rim, and three grass wraps hold the frame.
	# The veins and bindings are one mesh, following the round opening.
	var weave := YARN.new()
	for i in 7:
		var a := 0.30 + 0.405 * i
		var radial := Vector3(cos(a), sin(a), 0)
		var tip := Vector3(cos(a + 0.37), sin(a + 0.37), 0)
		var stem := at + radial * 0.54 + Vector3.BACK * 0.46
		weave.leaf(stem, at + tip * (0.72 + 0.025 * sin(i * 1.9)) + Vector3.BACK * 0.43,
			radial * 0.087, Vector3.BACK * 0.039, "768d39" if i % 2 else "94a64d", 3)
	for a: float in [0.36, 2.79, 4.74]:
		var radial := Vector3(cos(a), sin(a), 0)
		var tangent := Vector3(-sin(a), cos(a), 0)
		for k in 3:
			var p := at + radial * 0.65 + tangent * (k - 1) * 0.021 + Vector3.BACK * 0.49
			weave.loop(p, radial * 0.074, Vector3.BACK * 0.042, 0.008, "d2a55b")
	weave.piece(self, "FoldedWindowLeaves")

func _bench() -> void:
	# A split branch with its bark left on. The cup and the loop share the
	# cut plane at local y=0.26. Splay the legs just beyond the bindings.
	var table := Node3D.new()
	table.name = "SplitHazel"
	add_child(table)
	table.position = Vector3(2.08, 2.20, -34.45)
	table.rotation.y = -0.17
	for i in 3:
		var angle := TAU * i / 3.0 + 0.71
		var seat := Vector3(0.31 * sin(angle), 0.207, 0.145 * cos(angle))
		var foot := Vector3(seat.x * 1.22, 0, seat.z * 1.24)
		_kit.rod(table, foot, seat, 0.047, "6f3c29")
		_kit.rod(table, foot.lerp(seat, 0.58), foot.lerp(seat, 0.61), 0.052, "d4984a")
	var bark := _kit.rod(table, Vector3(0, 0.197, 0), Vector3(0, 0.239, 0), 0.01, "81472a")
	bark.scale = Vector3(0.534, 0.067, 0.31)
	var side_finish := ShaderMaterial.new()
	side_finish.shader = BENCH_GRAIN
	side_finish.set_shader_parameter(&"bark_surface", true)
	(bark as MeshInstance3D).material_override = side_finish
	# Keep the two upper faces at different heights. Their edges overlap
	# slightly, while the pale surface is clear of the bark in depth.
	var cut := _kit.rod(table, Vector3(0, 0.25, 0), Vector3(0, 0.264, 0), 0.01, "c08851")
	cut.scale = Vector3(0.51, 0.014, 0.29)
	var top_finish := ShaderMaterial.new()
	top_finish.shader = BENCH_GRAIN
	(cut as MeshInstance3D).material_override = top_finish

func _cup_mat(at: Vector3) -> void:
	# A stitched rush mat keeps the cup off the freshly split wood.
	var mat := FORM.new()
	mat.oval(at + Vector3.UP * 0.005, Vector3(0.136, 0.008, 0.113),
		Color("9b713f"), Basis.IDENTITY, 24, 9)
	for ring in 3:
		var line := PackedVector3Array()
		var width := PackedFloat32Array()
		var size := 0.88 - 0.14 * ring
		for i in 49:
			var a := TAU * float(i) / 48.0
			line.append(at + Vector3(0.135 * size * cos(a), 0.012 + 0.0015 * cos(12.0*a),
				0.111 * size * sin(a)))
			width.append(0.0028)
		mat.twig(line, width, Color("d4a962") if ring % 2 else Color("bb8c4d"), 5)
	mat.finish(self, "CupRushMat")

func _prop(template: PackedScene, at: Vector3, size: float, yaw: float) -> void:
	var item := template.instantiate() as Node3D
	item.position = at
	item.scale = Vector3.ONE * size
	item.rotation.y = yaw
	add_child(item)

func _glow(at: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.55
	add_child(lamp)
