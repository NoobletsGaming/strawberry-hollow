extends Node3D
## A small seed and a few grains at the hand. Coordinates are local to the
## rill. The caller supplies the gesture time and actual fingertip each frame.

const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const CASE := preload("res://features/hollow/glen/blooms/seed_case.gd")
const DARK := [Color("bb443f"), Color("b56a15"), Color("7552a4"),
	Color("bb8547"), Color("a84472"), Color("388460")]
const LIGHT := [Color("ffb09c"), Color("ffda76"), Color("d2b1ff"),
	Color("fff0c7"), Color("f7add1"), Color("b4ebbf")]
const HONEY := Color("edbb62")
const CREAM := Color("ffdfa0")
const CONTACT := 0.58
const RELEASE := 1.24
const COUNT := 7
## Distance from the grip origin to the bristle tip of the case's real brush.
const BRUSH_REACH := 0.315

static var _seed_mesh: ArrayMesh
static var _mote_mesh: ArrayMesh

var _seed: MeshInstance3D
var _motes: MultiMeshInstance3D
var _brush: Node3D
var poses: Array[Transform3D] = []
var _seed_paint: StandardMaterial3D
var _built := false
var _line := ""

func _init() -> void:
	visible = false

func setup() -> void:
	if _built:
		return
	if _seed_mesh == null:
		_seed_mesh = _grain_mesh(true)
		_mote_mesh = _grain_mesh(false)
	_seed_paint = _paint()
	_seed = MeshInstance3D.new()
	_seed.name = "HeldSeed"
	_seed.mesh = _seed_mesh
	_seed.material_override = _seed_paint
	_seed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_seed)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = _mote_mesh
	batch.instance_count = COUNT
	poses.resize(COUNT)
	batch.visible_instance_count = 0
	_motes = MultiMeshInstance3D.new()
	_motes.name = "PassingGrains"
	_motes.multimesh = batch
	_motes.material_override = _paint()
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)
	_built = true
	stop()

func show_at(kind: String, line: String, t: float, fingertip: Vector3, target: Vector3, season: int) -> void:
	if not _built:
		return
	if kind not in ["sow", "pollen", "print", "cross"] or not is_finite(t) or t < 0.0 or t > RELEASE \
			or not fingertip.is_finite() or not target.is_finite():
		stop()
		return
	visible = true
	_seed.visible = false
	_motes.multimesh.visible_instance_count = 0
	if _brush != null:
		_brush.hide()
	var code := line if BOOK.valid(line) else "0000"
	var marks := BOOK.gene(code, BOOK.MARKS)
	if code != _line:
		_line = code
		# The husk stays brown. Only a little of the inherited pigment catches
		# the light along its coat.
		_seed_paint.albedo_color = Color.WHITE.lerp(LIGHT[marks], 0.12)
	if kind == "sow":
		_sow(t, fingertip, target)
	elif kind == "cross":
		_cross(marks, t, fingertip, target, season)
	else:
		_dust(kind, code, marks, t, fingertip, target, season)

## The hand's grip sits one brush length behind the open flower. `approach`
## is a stable point on the hand's side of the flower in rill space.
static func cross_grip(target: Vector3, approach: Vector3) -> Vector3:
	if not target.is_finite() or not approach.is_finite():
		return Vector3.INF
	var direction := target-approach
	if direction.length_squared() < 0.0001:
		direction = Vector3.DOWN
	return target-direction.normalized()*BRUSH_REACH

func stop() -> void:
	if not _built:
		return
	visible = false
	_seed.visible = false
	_motes.multimesh.visible_instance_count = 0
	if _brush != null:
		_brush.hide()

## The brush is the same carved twig and bound grass used in the seed case.
## Its grip follows the solved hand. The caller aims that hand at cross_grip().
func _cross(marks: int, t: float, fingertip: Vector3, target: Vector3, season: int) -> void:
	if _brush == null:
		_brush = CASE.make_brush()
		_brush.name = "CrossingBrush"
		add_child(_brush)
	var direction := target-fingertip
	if direction.length_squared() < 0.0036:
		direction = Vector3.DOWN
	direction = direction.normalized()
	# Lift the tip over the petals while the wrist travels in or out.
	# The hand can be closer than one brush length to the bloom at rest.
	var stroke := smoothstep(.12,.54,t)*(1.0-smoothstep(.66,1.12,t))
	var resting := Vector3(.0,.54,1.0).normalized()
	if direction.dot(resting)<-.9999:
		resting = Vector3(.12,.54,1.0).normalized()
	direction = resting.slerp(direction,stroke).normalized()
	var up := Vector3.BACK if absf(direction.dot(Vector3.UP)) > 0.94 else Vector3.UP
	_brush.transform = Transform3D(Basis.looking_at(direction,up),fingertip)
	_brush.show()
	if t <= CONTACT:
		return
	var tip := _brush.transform * CASE.brush_tip()
	# Once the wrist withdraws, the pollen stays at the corolla.
	var start := target+(tip-target).limit_length(0.035)
	var batch := _motes.multimesh
	var count := 0
	var colour := HONEY.lerp(LIGHT[marks],0.22)
	if season == 2:
		colour = colour.lerp(HONEY,0.12)
	for i in COUNT:
		var u := (t-CONTACT-float(i)*0.015)/0.30
		if u <= 0.0 or u >= 1.0:
			continue
		var a := float(i)*2.39996
		var radial := Vector3(cos(a),0.0,sin(a))
		var p := start.lerp(target+radial*0.012,smoothstep(0.0,1.0,u))
		p += Vector3.UP * sin(PI*u)*(0.009+0.001*float(i))
		var radius := (0.0023+0.0003*float(i%3))*sin(PI*u)
		poses[count] = Transform3D(Basis.from_scale(Vector3.ONE*radius),p)
		batch.set_instance_transform(count,poses[count])
		batch.set_instance_color(count,colour.lerp(CREAM,0.12*float(i%3)))
		count += 1
	batch.visible_instance_count = count

func _sow(t: float, fingertip: Vector3, target: Vector3) -> void:
	if t > 0.67:
		return
	var p := fingertip + Vector3.DOWN * 0.002
	var tilt := 0.38
	if t >= 0.43 and t < CONTACT:
		# Horizontal easing follows the hand, then gravity takes the seed down.
		var u := clampf((t - 0.43) / (CONTACT - 0.43), 0.0, 1.0)
		p = fingertip.lerp(target, smoothstep(0.0, 1.0, u))
		p.y = lerpf(fingertip.y - 0.002, target.y + 0.002, u * u)
		tilt = lerpf(0.38, 1.35, u)
	elif t >= CONTACT:
		var sink := smoothstep(CONTACT, 0.67, t)
		p = target + Vector3.UP * lerpf(0.002, -0.010, sink)
		tilt = 1.35
	_seed.transform = Transform3D(Basis(Vector3.BACK, tilt) * Basis(Vector3.UP, 0.35), p)
	_seed.visible = true

func _dust(kind: String, code: String, marks: int, t: float, fingertip: Vector3,
		target: Vector3, season: int) -> void:
	if t <= CONTACT:
		return
	var batch := _motes.multimesh
	var count := 0
	var salt := float(BOOK.gene(code, BOOK.SHAPE) * 7 + marks) * 0.43
	var pigment: Color = LIGHT[marks]
	var colour := HONEY if kind == "pollen" else pigment.lerp(CREAM, 0.26)
	if season == 2:
		colour = colour.lerp(HONEY, 0.12)
	elif season == 3:
		colour = colour.lerp(CREAM, 0.10)
	for i in range(COUNT):
		var duration := 0.30 if kind == "pollen" else 0.40
		var u := (t - CONTACT - float(i) * 0.017) / duration
		if u <= 0.0 or u >= 1.0:
			continue
		var a := float(i) * 2.39996 + salt
		var radial := Vector3(cos(a), 0.0, sin(a))
		var p: Vector3
		var size: Vector3
		if kind == "pollen":
			# Keep the short flight near the flower even if the hand has already
			# withdrawn. While in reach, the end follows the actual fingertip.
			var end := target + (fingertip - target).limit_length(0.16)
			p = (target + radial * 0.004).lerp(end, smoothstep(0.0, 1.0, u))
			p += Vector3.UP * sin(PI * u) * (0.012 + 0.002 * float(i))
			p += radial * sin(PI * u) * 0.004
			var r := (0.0026 + 0.00035 * float(i % 3)) * sin(PI * u)
			size = Vector3.ONE * r
		else:
			p = target + radial * (0.004 + 0.032 * u)
			p.y += 0.027 * sin(PI * u) - 0.014 * u * u
			var fade := sin(PI * u)
			size = Vector3(0.0035, 0.008 if i < 3 else 0.0045, 0.0028) * fade
		var turn := Basis(Vector3.UP, a + u * 0.8) * Basis(Vector3.BACK, 0.5 + u * 1.5)
		poses[count] = Transform3D(turn.scaled_local(size), p)
		batch.set_instance_transform(count, poses[count])
		batch.set_instance_color(count, colour.lerp(CREAM, 0.12 * float(i % 3)))
		count += 1
	batch.visible_instance_count = count

static func _paint() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.66
	mat.metallic = 0.0
	mat.metallic_specular = 0.20
	return mat

static func _grain_mesh(seed: bool) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var rows := 11 if seed else 7
	var sides := 14 if seed else 8
	var umber := Color("81512d")
	var gold := Color("d9a354")
	for i in range(rows):
		var t := float(i) / float(rows - 1)
		var arch := pow(maxf(0.00001, sin(PI * t)), 0.71) * (0.83 + 0.21 * t)
		for j in range(sides):
			var a := TAU * float(j) / float(sides)
			var n := Vector3(cos(a), 0.0, sin(a))
			if seed:
				var ridge := 1.0 + 0.036 * cos(5.0 * a + 1.3 * t) * arch
				points.append(Vector3(0.0011 * sin(PI * t) * t + n.x * 0.0042 * arch * ridge,
					lerpf(-0.006, 0.006, t), n.z * 0.0033 * arch * ridge))
				normals.append(Vector3(n.x, (t - 0.5) * 1.35, n.z * 1.22).normalized())
				var seam := pow(absf(cos(a + 0.16 * t)), 18.0)
				colours.append(umber.lerp(gold, clampf(0.21 + 0.43 * t + 0.19 * seam, 0.0, 1.0)))
			else:
				points.append(Vector3(n.x * 0.47 * arch + 0.07 * sin(PI * t), t - 0.5, n.z * 0.42 * arch))
				normals.append(Vector3(n.x, (t - 0.5) * 1.4, n.z).normalized())
				colours.append(Color.WHITE.lerp(CREAM, 0.10 * (1.0 - t)))
	for i in range(rows - 1):
		for j in range(sides):
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			indices.append_array(PackedInt32Array([a, b, a + sides, a + sides, b, b + sides]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
