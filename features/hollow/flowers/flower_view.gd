extends Node3D
## A read-only view of one meadow_flower. Set the actor at the soil contact.
## Call setup and sync before the first draw. The caller owns the clock,
## the plant's identity and all changes to the living world.
const FORM := preload("res://features/hollow/flowers/flower_mesh.gd")
const BLOOM := preload("res://features/hollow/flowers/bloom.gdshader")
const MEADOW := preload("res://features/ecology/plants/defs/meadow_flower.tres")
const DRINK_SECONDS := 1.44
const DARK_SOIL := 0.72

static var _shared: ArrayMesh

var flower: MeshInstance3D
var maturity := 0.0
var petal := 0
var thirsty := false
var droop := 0.0
var _definition: PlantDef
var _surface: ShaderMaterial
var _bound := false
var _moisture := 0.0
var _drink := DRINK_SECONDS
var _phase := 0.0
var _elapsed := 0.0
var _lean := Vector2.ZERO
var _brush := Vector2.ZERO
var _head := Vector3.ZERO

func setup(entity_id: int, definition: PlantDef = MEADOW, markings := 0) -> void:
	if flower:
		reset()
	_definition = definition
	_phase = TAU * fposmod(float(entity_id % 104729) * 0.61803398875, 1.0)
	if not _shared:
		_shared = FORM.new().build()
	_surface = ShaderMaterial.new()
	_surface.shader = BLOOM
	petal = clampi(markings,0,2)
	_surface.set_shader_parameter(&"petal",petal)
	flower = MeshInstance3D.new()
	flower.name = "MeadowFlower"
	flower.mesh = _shared
	flower.material_override = _surface
	flower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flower.rotation.y = 0.23 * sin(_phase)
	add_child(flower)
	_pose(0.0)
	_show_motion()

static func pose_for(stage: int, progress: float) -> float:
	# The same bud ends sprout and begins bud. A mature plant stores zero
	# progress indefinitely, even when all its nectar has been taken.
	var t := clampf(progress, 0.0, 1.0)
	if stage <= 0:
		return 3.0 * t
	if stage == 1:
		return 3.0 + 2.0 * t
	return 5.0

func sync(stage: int, progress: float, moisture: float) -> void:
	if not flower:
		return
	var next := pose_for(stage, progress)
	if next != maturity:
		_pose(next)
	var level := clampf(moisture, 0.0, 1.0)
	thirsty = _definition.is_thirsty(level)
	if not _bound:
		# Rebinding a save or returning to a bed must never play a false
		# recovery or force a plant through the poses it missed.
		droop = 1.0 if thirsty else 0.0
		_bound = true
	elif level > _moisture + 0.000001 and _drink >= DRINK_SECONDS:
		# The player can watch a bead hit before the next saved clock tick.
		# Confirming the same pour must not start a second nod.
		watered()
	_moisture = level
	# A settled bead survives returning to wet soil without replaying the nod.
	_surface.set_shader_parameter(&"dew",smoothstep(DARK_SOIL,1.0,level))
	_show_motion()

func _pose(value: float) -> void:
	maturity = value
	var lower := mini(4, floori(value))
	var weight := smoothstep(0.0, 1.0, value - lower)
	# In normalized mode the base is implicit, taking the unused weight.
	for i in 5:
		var strength := 0.0
		if i + 1 == lower:
			strength = 1.0 - weight
		elif i + 1 == lower + 1:
			strength = weight
		flower.set_blend_shape_value(i, strength)
	_head = FORM.spine(lower, 1.0).lerp(FORM.spine(lower + 1, 1.0), weight)

func watered() -> void:
	# Explicit feedback is also possible for a harmless pour on a full plant.
	_drink = 0.0

func advance(delta: float, feet_global := Vector3.INF, sleeve := Vector3.ZERO) -> void:
	if not flower or delta <= 0.0:
		return
	_elapsed += delta
	_drink = minf(_drink + delta, DRINK_SECONDS)
	droop = move_toward(droop, 1.0 if thirsty else 0.0, delta * (0.81 if thirsty else 1.72))
	var away := Vector2.ZERO
	if feet_global.is_finite():
		var feet := flower.to_local(feet_global)
		var gap := Vector2(feet.x, feet.z)
		var reach := (1.0 - smoothstep(0.11, 0.71, gap.length())) * (1.0 - smoothstep(0.11, 0.50, absf(feet.y)))
		away = -gap * (0.29 * reach / maxf(gap.length(), 0.11))
	if sleeve.length_squared() > 0.00001:
		var guide := flower.global_basis.orthonormalized().inverse() * sleeve
		away = Vector2(guide.x,guide.z)
	_brush = _brush.lerp(away, 1.0 - exp(-delta * 8.0))
	_show_motion()

func _show_motion() -> void:
	var breeze := sin(_phase - 1.85 * _elapsed) + 0.38 * sin(0.59 * _phase - 2.66 * _elapsed)
	var bow := smoothstep(0.0, 1.0, droop)
	var wet := 1.0 - smoothstep(0.0, DRINK_SECONDS, _drink)
	var nod := sin(_drink * 9.1) * wet * 0.091
	_lean = Vector2(0.043, 0.021) * breeze + Vector2(0.13 * cos(_phase), 0.51) * bow
	_lean += _brush + Vector2(0.013 * sin(_phase), nod)
	_surface.set_shader_parameter(&"gesture", Vector4(_lean.x, _lean.y, wet, clampf((maturity - 3.0) * 0.5, 0.0, 1.0)))

func crown_global() -> Vector3:
	if not flower:
		return global_position
	var turn := _lean.length()
	var point := _head
	if turn > 0.00001:
		var axis := Vector3(_lean.y, 0.0, -_lean.x) / turn
		point = point.rotated(axis, turn)
	return flower.to_global(point)

func reset() -> void:
	if flower:
		flower.free()
	flower = null
	_definition = null
	_surface = null
	_bound = false
	maturity = 0.0
	thirsty = false
	droop = 0.0
	_lean = Vector2.ZERO
	_brush = Vector2.ZERO
	_drink = DRINK_SECONDS
	_elapsed = 0.0
	_moisture = 0.0
	_head = Vector3.ZERO
