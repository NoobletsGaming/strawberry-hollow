extends Node3D
## A playable close-up over the meeting props. The caller owns input,
## the camera and the story clock. Everything here lasts for one visit.

const Lace := preload("res://features/hollow/silk/lace.gd")
const Weaver := preload("res://features/hollow/silk/weaver.gd")
const WATER := preload("res://features/hollow/silk/water.gdshader")
const CORNER := Vector3(1.08, 0.95, -0.48)
const SPAN := Vector2(1.28, -0.73)
const EXAMPLE := Vector3(2.21, 0.55, -0.48)
const FIRST := Vector3(1.76, 0.63, -0.48)
# The hand and the book both use the contact and refill times.
const TOUCH := .18
const REFILL := .46
const NEED := 3
const MAX_BEADS := 24
const FALL := 0.16

class Bead:
	var mesh: MeshInstance3D
	var landing: Vector3
	var shift := Vector3.ZERO
	var ties: Vector2i
	var radius: float
	var impact: float
	var thanks := false
	var join_from := Vector3.ZERO
	var remaining := 1.0
	var portion := 1.0

var count := 0
var need := NEED
var satisfied := false

var _camera: Camera3D
var _old_drop: Node3D
var _was_visible := true
var _old_web: Node3D
var _web_visible := true
var _sip: MeshInstance3D
var _lace: Lace
var _spider: Weaver
var _water: SphereMesh
var _drops: Array[Bead] = []
# Optional display layer for the later morning. The first meeting keeps
# its own marks even when another water-carrier adds a fresh pearl.
var _round_water: Array[Bead] = []
var _cursor: Node3D
var _time := 0.0
var _pulse_at := Vector3.ZERO
var _pulse_time := -2.0
var _held: Bead
var _waiting: Bead
var _start := Vector3.ZERO
var _paws := Vector3.ZERO
var _began := 0.0
var _approach := 0.0
var _slide := Vector3.ZERO

func setup(meeting: Node) -> void:
	reset()
	var clearing: Node3D = meeting._web_frame
	global_transform = clearing.global_transform
	_camera = meeting.opening.sequence_camera
	_old_drop = meeting._drop
	_was_visible = _old_drop.visible
	_old_drop.visible = false
	_old_web = clearing.get_node("DewWeb") as Node3D
	_web_visible = _old_web.visible
	_old_web.hide()
	_spider = meeting._weaver
	_paws = meeting._drop.position
	_lace = Lace.new()
	_lace.name = "CatchThreads"
	add_child(_lace)
	_lace.weave(MAX_BEADS)
	_build_water()
	_build_cursor()
	var pip_drop := _bead(EXAMPLE, 0.026, 1.33)
	_begin_tending(pip_drop)
	_approach = 1.38
	advance(0.0)
	show()

func reset() -> void:
	# The meeting owns the spider. It stays in the clearing when we leave.
	_spider = null
	if is_instance_valid(_old_drop):
		_old_drop.visible = _was_visible
	if is_instance_valid(_old_web):
		_old_web.visible = _web_visible
	for child in get_children():
		child.free()
	_drops.clear()
	_round_water.clear()
	_camera = null
	_old_drop = null
	_old_web = null
	_sip = null
	_held = null
	_waiting = null
	_lace = null
	_water = null
	_cursor = null
	_time = 0.0
	_pulse_time = -2.0
	count = 0
	need = NEED
	satisfied = false
	hide()

func camera_pose() -> Transform3D:
	# Preserve a little room on Pip's side on narrow landscape viewports.
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(1.0, size.y)
	var distance := maxf(1.93, 1.07 / (aspect * tan(deg_to_rad(19.0))))
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(1.90, 0.57, CORNER.z + distance))

func target(uv: Vector2) -> Vector3:
	return to_global(CORNER + Vector3(SPAN.x * uv.x, SPAN.y * uv.y, 0.0))

func map_screen(screen: Vector2) -> Vector2:
	if not is_instance_valid(_camera):
		return Vector2(-1, -1)
	var eye := to_local(_camera.project_ray_origin(screen))
	var ray := global_basis.inverse() * _camera.project_ray_normal(screen)
	if is_zero_approx(ray.z):
		return Vector2(-1, -1)
	var distance := (CORNER.z - eye.z) / ray.z
	if distance <= 0.0:
		return Vector2(-1, -1)
	var d := eye + ray * distance - CORNER
	var uv := Vector2(d.x, d.y) / SPAN
	# Round only projection noise at the boundary. Misses must stay misses.
	var edge := uv.clamp(Vector2.ZERO, Vector2.ONE)
	return edge if uv.distance_squared_to(edge) < 0.00000001 else uv

func show_cursor(uv: Vector2, enabled: bool) -> void:
	if not is_instance_valid(_cursor):
		return
	_cursor.visible = enabled and _inside(uv)
	if _cursor.visible:
		# A little in front of the bead, on the very same ray.
		_cursor.global_position = target(uv).lerp(_camera.global_position, 0.055)

func _inside(uv: Vector2) -> bool:
	return uv.is_finite() and uv == uv.clamp(Vector2.ZERO, Vector2.ONE)

func restore_water(drops_poured: int, marks: Array) -> void:
	# The stored pattern includes Pip's drop, unless it has already
	# joined a neighbour. Rebuild the silk quietly, without another pour.
	_held = null
	_waiting = null
	while not _drops.is_empty():
		_remove(_drops.back())
	_time = 0.0
	count = drops_poured
	need = maxi(0, NEED - count)
	satisfied = need == 0
	for mark: Array in marks:
		var bead := _bead(Vector3(mark[0], mark[1], CORNER.z), float(mark[2]), -4.0)
		_fall(bead, 4.0)
	advance(0.0)

func place(uv: Vector2) -> bool:
	if not _spider or not _inside(uv):
		return false
	count += 1
	need = maxi(0, need - 1)
	satisfied = need == 0
	var point := to_local(target(uv))
	var radius := 0.031 + 0.002 * sin(count * 2.18)
	var merging := Vector3.ZERO
	# On the same thread, drops can join. Water is still welcome after
	# the spider has enough. Keep a bounded number of visible beads.
	for other in _drops:
		if other != _held and other.mesh.position.distance_to(point) < 0.093:
			merging = other.mesh.position - point
			radius = minf(0.043, other.radius + 0.008)
			_remove(other)
			break
	if _drops.size() == MAX_BEADS:
		_remove(_drops[1] if _drops[0] == _held else _drops[0])
	# The dipper already performed the pour. Contact and sound coincide.
	var bead := _bead(point, radius, _time)
	bead.join_from = merging
	_fall(bead, 0.0)
	# Only the next landing is queued. If a quick fourth drop takes its
	# place, the spider still acknowledges having enough water.
	bead.thanks = count == NEED or (_waiting != null and _waiting.thanks)
	if _held:
		_waiting = bead
	else:
		_begin_tending(bead)
	return true

func _remove(bead: Bead) -> void:
	_drops.erase(bead)
	bead.mesh.free()

func _bead(point: Vector3, radius: float, impact: float, transient := false) -> Bead:
	var bead := Bead.new()
	bead.landing = point
	bead.ties = _lace.catches(point)
	bead.radius = radius
	bead.impact = impact
	bead.mesh = _water_at(point, radius)
	bead.mesh.hide()
	if not transient:
		_drops.append(bead)
	return bead

func advance(delta: float) -> void:
	if not _spider:
		return
	_time += maxf(0.0, delta)
	_cursor.scale = Vector3.ONE * (1.0 + 0.055 * sin(_time * 3.6))
	var on_silk := _round_water if not _round_water.is_empty() else _drops
	for drop in on_silk:
		if drop.impact <= _time and drop.impact > _pulse_time:
			_pulse_at = drop.landing
			_pulse_time = drop.impact
		_fall(drop, _time - drop.impact)
	_tend()
	_spider.plush.blink(_time)
	_lace.flex(_pulse_at, _time - _pulse_time, _spider.body)
	for drop in on_silk:
		if _time >= drop.impact and drop.portion > 0.001:
			_lace.tie(drop.ties, drop.mesh.position + Vector3.UP * drop.radius * 0.58)
	_lace.brace(_spider.feet)

func _fall(drop: Bead, since_impact: float) -> void:
	if drop.portion <= 0.001:
		drop.mesh.hide()
		return
	if since_impact < -FALL:
		return
	drop.mesh.show()
	var fall := smoothstep(-FALL, 0.0, since_impact)
	var t := maxf(0.0, since_impact)
	# Pip's demonstration starts at the lip. Both pours meet the silk
	# at t = 0, then pull it down as the bead quivers.
	var lip := Vector3(-0.037, 0.080, 0.046) * (1.0 - fall)
	var wobble := sin(24.0 * t) * exp(-7.8 * t)
	var weight := drop.radius * (0.70 * smoothstep(0.0, 0.14, t) + 0.97 * wobble)
	drop.mesh.position = drop.landing + drop.shift + lip - Vector3.UP * weight
	var width := 1.0 + wobble * 0.22 - (1.0 - fall) * 0.28
	var size := drop.radius * 2.0 * lerpf(0.32, 1.0, fall) * drop.remaining * drop.portion
	if drop.join_from != Vector3.ZERO and t < 0.33:
		drop.mesh.position += drop.join_from * (1.0 - smoothstep(0.0, 0.19, t))
		size *= 1.0 + 0.27 * sin(PI * t / 0.33)
	drop.mesh.scale = Vector3(width, 1.13 / (width * width), width) * size

func _begin_tending(drop: Bead) -> void:
	_held = drop
	_start = _paws
	_began = _time
	_approach = 0.45 + 0.36 * minf(1.0, _paws.distance_to(drop.landing))
	var side := 1.0 if drop.landing.x < FIRST.x else -1.0
	_slide = Vector3(side * 0.048, 0.008, 0.0)

func _tend() -> void:
	var breath := sin(_time * 3.15)
	var pitch := 0.31 + 0.035 * breath
	var roll := sin(_time * 2.3) * 0.056
	_sip.hide()
	if not _held:
		_spider.pose(_paws, pitch, roll, 0.0, 0.031)
		return
	var elapsed := _time - _began
	var travel := smoothstep(_approach * 0.22, _approach, elapsed)
	var t := elapsed - _approach
	var grip := smoothstep(-0.15, 0.01, t) * (1.0 - smoothstep(0.44, 0.62, t))
	var shift := _slide * smoothstep(0.035, 0.39, t)
	_held.mesh.position += shift - _held.shift
	_held.shift = shift
	var arc := sin(PI * travel)
	_paws = _start.lerp(_held.mesh.position, travel) + Vector3(0, 0.065, -0.016) * arc
	roll += clampf(_held.landing.x - _start.x, -0.39, 0.39) * arc
	pitch += sin(arc * 12.0) * arc * 0.062 + 0.28 * grip
	var release := smoothstep(0.45, 0.91, t)
	_paws += Vector3(_slide.x * 1.65, 0.030, 0.008) * release
	if _held.thanks:
		# A first, small sip. A pearl separates from the water between the
		# paws. Follow it to the mouth and lift the eyes back toward Chibi.
		var sip := smoothstep(0.11, 0.25, t) * (1.0 - smoothstep(0.31, 0.46, t))
		var lift := Vector3(0.0, 0.021, 0.007) * sip
		pitch += 0.28 * sip - 0.23 * sin(PI * release)
		roll += 0.23 * sin(PI * release)
		_held.mesh.position += lift
		_paws += lift
		_held.remaining = 1.0 - 0.15 * smoothstep(0.15, 0.36, t)
	_spider.pose(_paws, pitch, roll, grip, _held.radius * _held.remaining)
	if _held.thanks and t > 0.10 and t < 0.51:
		var drink := smoothstep(0.10, 0.51, t)
		_sip.position = _held.mesh.position.lerp(_spider.mouth, drink)
		_sip.scale = Vector3(0.028, 0.064, 0.028) * maxf(0.001, sin(PI * drink))
		_sip.show()
	if t >= 0.91:
		_held = null
		if _waiting:
			_begin_tending(_waiting)
			_waiting = null

func _build_water() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WATER
	_water = SphereMesh.new()
	_water.radial_segments = 24
	_water.rings = 14
	_water.material = mat
	# The original dew is water too. Absorb it into a player drop placed
	# near the hub instead of leaving two blue spheres intersecting.
	_bead(FIRST + Vector3.UP * 0.0252, 0.036, -2.0)
	_sip = _water_at(FIRST, 0.01)
	_sip.hide()

func _water_at(point: Vector3, radius: float) -> MeshInstance3D:
	var drop := MeshInstance3D.new()
	drop.mesh = _water
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drop)
	drop.position = point
	drop.scale = Vector3(1.0, 1.13, 1.0) * radius * 2.0
	return drop

func _build_cursor() -> void:
	_cursor = Node3D.new()
	_cursor.name = "DropGuide"
	add_child(_cursor)
	_cursor.hide()
	for i in 2:
		var rim := MeshInstance3D.new()
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.051 if i == 0 else 0.053
		hoop.outer_radius = 0.061 if i == 0 else 0.059
		hoop.rings = 40
		hoop.ring_segments = 6
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("704536") if i == 0 else Color("ffebae")
		hoop.material = mat
		rim.mesh = hoop
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cursor.add_child(rim)
		rim.rotation.x = PI * 0.5
		rim.position.z = float(i) * 0.005
