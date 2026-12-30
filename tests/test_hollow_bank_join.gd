extends "res://tests/sandboxed_test.gd"
## The two visible skins share a pigment at the landing. This test checks the
## actual bank height and the shader wiring without moving any scene geometry.

const BANK := preload("res://features/act_opening/bank_recovery.gd")
const SLIP := preload("res://levels/act_i/sunlit_hollow/slip.gd")
const JOIN := "res://features/hollow/bank/soil.gdshaderinc"
const FLOOR := "res://levels/act_i/layout/first_clover/loam.gdshader"
const SLOPE := "res://features/act_opening/bank_ground.gdshader"

class WoodFixture extends RefCounted:
	var soil := ShaderMaterial.new()

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

# Extremal noise offsets bound the shader's shared blend for every sample.
func _weight(x: float, z: float, drift: float) -> float:
	return _smooth(-.22, -.051, x + drift) * (1.0 - _smooth(-.024, .052, x + drift)) \
		* (1.0 - _smooth(1.10, 1.52, absf(z + .29) + drift))

func _run() -> void:
	var bank := BANK.new()
	var crossing := -.039
	_check(absf(bank._ground_height(crossing, 0.0) - .001) < .00001,
		"Bank and woodland heights meet at the authored seam")
	_check(bank._ground_height(crossing - .01, 0.0) > .001
		and bank._ground_height(crossing + .01, 0.0) < .001,
		"The sloped skin crosses the level skin in the expected direction")
	var frame := Transform3D(Basis.from_scale(Vector3.ONE * 20.0), Vector3(1200, 0, 1200))
	_check((frame * Vector3(crossing, .001, 0)).distance_to(Vector3(1199.22, .02, 1200)) < .0002,
		"The shared local seam agrees with the twenty-fold world transform")
	bank._thought.free()
	bank._wisp.free()
	bank.free()
	for drift: float in [-.008, .008]:
		for z: float in [-1.30, -.5, 0.0, .72]:
			_check(_weight(crossing, z, drift) > .9999,
				"Both skins receive full shared turf at the join, z=%s drift=%s" % [z, drift])
		_check(is_zero_approx(_weight(-.235, 0.0, drift))
			and is_zero_approx(_weight(.061, 0.0, drift))
			and is_zero_approx(_weight(0.0, 2.0, drift)),
			"The join leaves the surrounding terrain unchanged")
	var common := FileAccess.get_file_as_string(JOIN)
	var floor_shader := FileAccess.get_file_as_string(FLOOR)
	var slope_shader := FileAccess.get_file_as_string(SLOPE)
	_check(common.contains("float bank_join_weight(") and common.contains("vec3 bank_join_turf("),
		"Both skins have one shared pigment definition")
	_check(floor_shader.contains(JOIN) and floor_shader.contains("bank_join_turf(join_pos)")
		and slope_shader.contains(JOIN) and slope_shader.contains("bank_join_turf(local_pos.xz)"),
		"The level and fallback slope shaders sample the same local pigment")
	# The full woodland replaces the fallback slope shader. Exercise that
	# replacement with the same vertex/fragment signatures as the woodland.
	var wood := WoodFixture.new()
	wood.soil.shader = Shader.new()
	wood.soil.shader.code = "shader_type spatial;\nvarying vec2 p;\nvoid vertex(){p=VERTEX.xz;}\nvoid fragment(){vec3 bank_soil=vec3(p,0.); ALBEDO=bank_soil;}"
	var slip := SLIP.new()
	slip.wood = wood
	var slope := MeshInstance3D.new()
	slip.earth(slope)
	var material := slope.material_override as ShaderMaterial
	var code: String = material.shader.code if material and material.shader else ""
	_check(code.contains("#include \"" + JOIN + "\"")
		and code.contains("vec2 join_pos = p - vec2(102., -77.);")
		and code.contains("bank_join_turf(join_pos)")
		and code.contains("vec3 bank_loam=vec3(p,0.);"),
		"The mounted woodland slope uses the same coordinate frame and pigment")
	_check(wood.soil.shader.code.contains("void vertex(){p=VERTEX.xz;}")
		and not wood.soil.shader.code.contains("bank_join_turf"),
		"The original woodland material remains unchanged")
	slope.free()
	print("HOLLOW BANK JOIN ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
