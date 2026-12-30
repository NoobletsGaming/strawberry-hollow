extends "res://tests/sandboxed_test.gd"
## Ground geometry is shared across visits. All animated material state is local.

const BANK := preload("res://features/hollow/immersion/rise.gd")
const TUFTS := preload("res://features/hollow/immersion/tufts.gd")
const UNDER := preload("res://features/hollow/immersion/underfoot/understory.gd")
const HEDGE := preload("res://features/hollow/immersion/verge/hedgerow.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var bank_a := BANK.new()
	var bank_b := BANK.new()
	root.add_child(bank_a)
	root.add_child(bank_b)
	bank_a.setup()
	bank_b.setup()
	_expect(bank_a.mesh == bank_b.mesh, "bank geometry is shared")
	_expect(bank_a.material_override is ShaderMaterial and bank_b.material_override is ShaderMaterial and bank_a.material_override != bank_b.material_override, "bank materials are independent")
	for col in [10, 17, 24, 31]:
		var x := lerpf(-BANK.WIDTH, BANK.WIDTH, float(col) / BANK.SLICES)
		for row in [2, 3, 4]:
			var expected: Vector3 = BANK._point(x, row) - BANK.MARK
			_expect(BANK.sample_surface(expected.x, expected.z).distance_to(expected) < 0.002, "bank sample follows mesh")

	var grass_a := TUFTS.new()
	var grass_b := TUFTS.new()
	root.add_child(grass_a)
	root.add_child(grass_b)
	grass_a.setup()
	grass_b.setup()
	_expect(grass_a.mesh == grass_b.mesh, "tuft geometry is shared")
	_expect(grass_a.material_override != grass_b.material_override, "tuft materials are independent")
	grass_a.advance(2.0, 0.8)
	grass_b.advance(9.0, 0.2)
	var grass_mat_a := grass_a.material_override as ShaderMaterial
	var grass_mat_b := grass_b.material_override as ShaderMaterial
	_expect(is_equal_approx(float(grass_mat_a.get_shader_parameter("wind")), 0.8), "tuft wind remains local")
	_expect(is_equal_approx(float(grass_mat_b.get_shader_parameter("elapsed")), 9.0), "tuft time remains local")

	var under_a := UNDER.new()
	var under_b := UNDER.new()
	root.add_child(under_a)
	root.add_child(under_b)
	under_a.setup()
	under_b.setup()
	for i in range(4):
		var a := under_a.get_child(i) as MeshInstance3D
		var b := under_b.get_child(i) as MeshInstance3D
		_expect(a.mesh == b.mesh, "seasonal geometry is shared")
		_expect(a.material_override != b.material_override, "seasonal materials are independent")
	under_a.season(1, 4)
	under_b.season(3, 17)
	under_a.advance(3.0, 0.9, 8.0)
	under_b.advance(7.0, 0.1, 19.0)
	_expect(under_a.get_child(1).visible and under_b.get_child(3).visible, "season visibility stays local")
	var under_mat_a := (under_a.get_child(1) as MeshInstance3D).material_override as ShaderMaterial
	var under_mat_b := (under_b.get_child(3) as MeshInstance3D).material_override as ShaderMaterial
	_expect(is_equal_approx(float(under_mat_a.get_shader_parameter("progress")), 0.2), "first season progress stays local")
	_expect(is_equal_approx(float(under_mat_b.get_shader_parameter("progress")), 0.85), "second season progress stays local")

	var hedge_a := HEDGE.new()
	var hedge_b := HEDGE.new()
	root.add_child(hedge_a)
	root.add_child(hedge_b)
	hedge_a.setup()
	hedge_b.setup()
	for label in ["HazelTwig", "LeafPocket"]:
		var a := hedge_a.get_node(label) as MeshInstance3D
		var b := hedge_b.get_node(label) as MeshInstance3D
		_expect(a.mesh == b.mesh, "perch geometry is shared")
		_expect(a.material_override != b.material_override, "perch materials are independent")
	hedge_a.set_contacts(0.7, 0.0)
	hedge_b.set_contacts(0.0, 0.9)
	hedge_a.advance(2.0, 0.8, 0.2, 0.0)
	hedge_b.advance(7.0, 0.1, 0.0, 0.3)
	var bark_a := (hedge_a.get_node("HazelTwig") as MeshInstance3D).material_override as ShaderMaterial
	var bark_b := (hedge_b.get_node("HazelTwig") as MeshInstance3D).material_override as ShaderMaterial
	_expect(is_equal_approx(float(bark_a.get_shader_parameter("contact_left")), 0.7), "first contact stays local")
	_expect(is_equal_approx(float(bark_b.get_shader_parameter("contact_right")), 0.9), "second contact stays local")

	var old_mesh: Mesh = (under_a.get_child(0) as MeshInstance3D).mesh
	for node in [bank_a, bank_b, grass_a, grass_b, under_a, under_b, hedge_a, hedge_b]:
		node.free()
	var reloaded := UNDER.new()
	root.add_child(reloaded)
	reloaded.setup()
	_expect((reloaded.get_child(0) as MeshInstance3D).mesh == old_mesh, "reload reuses immutable geometry")
	reloaded.free()
	print("test_immersion_ground_cache: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
