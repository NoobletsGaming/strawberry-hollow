extends RefCounted

const CUP := Vector3(0.23, 0.025, 0.0)

## The meeting's little bowl remains at the core. A fluted nut shell, rolled
## edge and a dark hollow read against both the sunlit petals and the silk.
static func carve(meeting: Node, dipper: Node3D) -> Node3D:
	var profile := [
		Vector2(0.001, -0.036), Vector2(0.029, -0.034), Vector2(0.055, -0.020),
		Vector2(0.075, 0.003), Vector2(0.081, 0.020), Vector2(0.079, 0.027),
		Vector2(0.070, 0.030), Vector2(0.064, 0.024), Vector2(0.058, 0.006),
		Vector2(0.001, -0.017)
	]
	var colors := ["704029", "90512e", "ad6336", "c77b3c", "764128",
		"f6bd66", "ffe092", "a46133", "7e492a", "68341f"]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size():
		var point: Vector2 = profile[i]
		var slope: Vector2 = profile[mini(i+1, profile.size()-1)] - profile[maxi(0, i-1)]
		for j in 32:
			var a := TAU * j / 32.0
			var groove := cos(8.0 * a + 0.26 * i)
			var r := point.x * (1.0 + 0.037 * groove)
			var x := cos(a)
			var z := sin(a)
			var tone := Color(colors[i]).lightened(0.085 * groove)
			surface.set_color(tone)
			surface.set_normal(Vector3(x * slope.y, -slope.x, z * slope.y / 0.79).normalized())
			surface.add_vertex(CUP + Vector3(x*r, point.y + r*0.045*cos(3*a), z*r*0.79))
			if i:
				var a0 := (i-1)*32 + j
				var a1 := (i-1)*32 + (j+1)%32
				for index in [a0, a1, a0+32, a0+32, a1, a1+32]:
					surface.add_index(index)
	var shell := MeshInstance3D.new()
	shell.mesh = surface.commit()
	var grain := StandardMaterial3D.new()
	grain.vertex_color_use_as_albedo = true
	grain.vertex_color_is_srgb = true
	grain.roughness = 0.55
	grain.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.material_override = grain
	dipper.add_child(shell)
	# A whittled lug gives Pip a place for her thumb on the far side of the cup.
	meeting._rod(dipper, Vector3(0.271, 0.01, 0), Vector3(0.333, 0.019, 0), 0.018, Color("8d502d"))
	for x in [0.106, 0.123, 0.14]:
		meeting._ball(dipper, Vector3(x, x*0.09, 0), Vector3(0.012, 0.031, 0.031),
			Color("f3ba5e") if x != 0.123 else Color("77985a"))
	var gleam := Node3D.new()
	dipper.add_child(gleam)
	meeting._ball(gleam, Vector3.ZERO, Vector3(0.122, 0.024, 0.094), Color("7dcdda"))
	meeting._ball(gleam, Vector3(-0.017, 0.011, 0.017), Vector3(0.039, 0.005, 0.011), Color("e4fcff"))
	meeting._ball(gleam, Vector3(0.025, 0.010, 0.003), Vector3(0.011, 0.006, 0.011), Color("ffffff"))
	gleam.position = CUP + Vector3(0, 0.026, 0)
	return gleam
