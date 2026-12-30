extends MeshInstance3D
## A narrow jet of water and beads sprung from its impact. The destination
## stays on the receiving surface as the bowl and leaf tip back and forth.
const JET := preload("res://features/hollow/glen/rain/pour.gdshader")
const STEPS := 21
const SIDES := 14
static var _shared: ArrayMesh
var _water: ShaderMaterial
var source_point := Vector3.ZERO
var hit_point := Vector3.ZERO

static func _geometry() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for j in STEPS+1:
		for i in SIDES+1:
			s.set_normal(Vector3.RIGHT)
			s.set_uv(Vector2(float(j)/STEPS,TAU*i/SIDES))
			s.set_uv2(Vector2.ZERO)
			s.add_vertex(Vector3(float(i)/SIDES,-float(j)/STEPS,0))
			if j > 0 and i > 0:
				var a := count-SIDES-2
				for k: int in [a,a+1,count,count,count-1,a]:
					s.add_index(k)
			count += 1
	for dot in 12:
		for j in 7:
			var y := PI*(j/6.0-.5)
			for i in 10:
				var a := TAU*i/9.0
				var n := Vector3(cos(y)*cos(a),sin(y),cos(y)*sin(a))
				s.set_normal(n)
				s.set_uv(Vector2.ZERO)
				s.set_uv2(Vector2(float(dot+1),0))
				s.add_vertex(n*Vector3(.8,1.32,.8))
				if j > 0 and i > 0:
					var at := count-11
					for k: int in [at,count-1,count,count,at+1,at]:
						s.add_index(k)
				count += 1
	return s.commit()

func setup() -> void:
	if not _shared:
		_shared = _geometry()
	mesh = _shared
	_water = ShaderMaterial.new()
	_water.shader = JET
	material_override = _water
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2,-.2,-2.5),Vector3(4,2.6,4))
	hide()

func flow(start: Vector3, finish: Vector3, elapsed: float, force: float, width := .036,
		front := 1.0, back := 0.0) -> void:
	source_point = start
	hit_point = finish
	visible = force > .001 and start.is_finite() and finish.is_finite() and front > back \
		and start.distance_squared_to(finish) > .00001
	if not visible:
		return
	_water.set_shader_parameter(&"mouth",start)
	_water.set_shader_parameter(&"target",finish)
	_water.set_shader_parameter(&"pressure",clampf(force,0,1))
	_water.set_shader_parameter(&"width",width)
	_water.set_shader_parameter(&"phase",fposmod(elapsed,420.0))
	_water.set_shader_parameter(&"advance",clampf(front,0.0,1.0))
	_water.set_shader_parameter(&"retreat",clampf(back,0.0,1.0))
