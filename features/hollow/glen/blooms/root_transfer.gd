extends Node3D
## Optional world-space cutting transfer. The caller owns the plants and pots
## at both ends, visibility of their static models, timing, and all game state.
## Mounts are the soil frames returned by plant_mount(), not pot bases.

const POT := preload("res://features/hollow/glen/blooms/river_yoke_craft.gd")
const SPROUT := preload("res://features/hollow/glen/blooms/river_sprout.gd")
const SOIL := 0.165
const BASE_RADIUS := 0.205
const DEFAULT_POT_SCALE := 0.30

static var _pot_mesh: ArrayMesh
var _pot: MeshInstance3D
var _shoot: SPROUT
var _active := false
var _shown := false
var _pot_sizes := Vector2.ONE * DEFAULT_POT_SCALE
var _point := Vector3.INF
var _pot_frame := Transform3D(Basis.IDENTITY, Vector3.INF)

## Builds one matching pot and one inherited cutting, initially hidden.
func setup() -> void:
	if is_instance_valid(_pot):
		return
	if _pot_mesh == null:
		_pot_mesh = POT.pot()
	_pot = MeshInstance3D.new()
	_pot.name = "TwigPot"
	_pot.mesh = _pot_mesh
	add_child(_pot)
	_shoot = SPROUT.new()
	_shoot.name = "Cutting"
	add_child(_shoot)
	_shoot.setup(0)
	hide()

## The yoke uses 0.30 and the raft uses 1.0. Set these to the actual
## endpoint pottery scales before transferring between different mounts.
## A bare-soil endpoint does not use its scale.
func pot_scales(start_scale: float, end_scale: float) -> void:
	if is_finite(start_scale) and is_finite(end_scale) and start_scale > 0.0 and end_scale > 0.0:
		_pot_sizes = Vector2(start_scale, end_scale)

## Start with the same look dictionary used by river_sprout.present().
## The first valid pose() reveals the model, avoiding a flash at the origin.
func start(plant: Dictionary, growth: float, season: int) -> bool:
	if plant.is_empty() or not is_finite(growth):
		end()
		return false
	setup()
	_active = true
	_shown = false
	_point = Vector3.INF
	_pot_frame = Transform3D(Basis.IDENTITY, Vector3.INF)
	hide()
	_shoot.present(plant, clampf(growth, 0.0, 1.0), false, season)
	return true

static func _valid_mount(mount: Transform3D) -> bool:
	return (mount.origin.is_finite() and mount.basis.x.is_finite() and mount.basis.y.is_finite()
		and mount.basis.z.is_finite() and mount.basis.determinant() > 0.000000001)

static func _rotation(frame: Transform3D) -> Basis:
	return frame.basis.orthonormalized()

static func _size(frame: Transform3D) -> float:
	return frame.basis.get_scale().abs().length() / sqrt(3.0)

## Frame of the pot base when its soil lies at the supplied world frame.
## Useful for matching the host's idle pot to the temporary model.
static func pot_at_soil(soil: Transform3D, size: float) -> Transform3D:
	var axes := _rotation(soil)
	return Transform3D(axes * Basis.from_scale(Vector3.ONE * size), soil.origin - axes.y * SOIL * size)

## Interpolate world-space soil frames. When both ends have pots, the pot
## accompanies the cutting. When only one end has a pot, it stays at that
## endpoint and tips gently as the cutting leaves or enters. With neither
## pot the root travels directly between the two soil patches.
func pose(delta: float, hour: float, start_mount: Transform3D, end_mount: Transform3D,
		t: float, start_pot: bool, end_pot: bool) -> void:
	if not _active:
		return
	if not is_finite(t) or not _valid_mount(start_mount) or not _valid_mount(end_mount):
		_shown = false
		_point = Vector3.INF
		_pot_frame = Transform3D(Basis.IDENTITY, Vector3.INF)
		hide()
		return
	var phase := clampf(t, 0.0, 1.0)
	var u := smoothstep(0.0, 1.0, phase)
	var a := _rotation(start_mount)
	var b := _rotation(end_mount)
	var axes := Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), u))
	var distance := start_mount.origin.distance_to(end_mount.origin)
	var height := clampf(distance * 0.23, 0.085, 0.30)
	var rise := sin(PI * u)
	var soil := start_mount.origin.lerp(end_mount.origin, u) + Vector3.UP * height * rise
	var size := lerpf(_size(start_mount), _size(end_mount), u)
	_pot_frame = Transform3D(Basis.IDENTITY, Vector3.INF)
	_shown = start_pot or end_pot
	if start_pot and end_pot:
		# The soil and pot share the same tilt and remain attached throughout.
		axes = axes * Basis(Vector3.RIGHT, 0.30 * rise)
		_pot_frame = pot_at_soil(Transform3D(axes, soil), lerpf(_pot_sizes.x, _pot_sizes.y, u))
	elif start_pot or end_pot:
		# Tip about the pot's base and lift its low edge no more than needed to
		# keep it above the support. Blend the root along with the soil while
		# it is still in the pot, then let it follow the free arc.
		var at := start_mount if start_pot else end_mount
		var pot_size := _pot_sizes.x if start_pot else _pot_sizes.y
		var tip_phase := clampf(phase / 0.40, 0.0, 1.0) if start_pot else clampf((1.0 - phase) / 0.40, 0.0, 1.0)
		var angle := 0.26 * sin(PI * tip_phase)
		var fixed_axes := _rotation(at)
		var base := pot_at_soil(at, pot_size)
		var tipped := fixed_axes * Basis(Vector3.RIGHT, angle)
		var lift := BASE_RADIUS * pot_size * absf(sin(angle))
		_pot_frame = Transform3D(tipped * Basis.from_scale(Vector3.ONE * pot_size), base.origin + fixed_axes.y * lift)
		var tipped_soil := _pot_frame * Vector3(0.0, SOIL, 0.0)
		var follow := 1.0 - smoothstep(0.08, 0.42, phase) if start_pot else smoothstep(0.58, 0.92, phase)
		soil += (tipped_soil - at.origin) * follow
		axes = axes * Basis(Vector3.RIGHT, angle * follow)
	_point = soil
	_shoot.global_transform = Transform3D(axes * Basis.from_scale(Vector3.ONE * size), soil)
	_pot.visible = _shown
	if _shown:
		_pot.global_transform = _pot_frame
	_shoot.advance(delta, hour)
	show()

## World-space soil contact of the travelling cutting, or INF when inactive.
func point() -> Vector3:
	return _point

## World-space base frame of the temporary pot, or an INF origin if absent.
func pot_frame() -> Transform3D:
	return _pot_frame

func pot_visible() -> bool:
	return _active and _shown

## Safe on cancel, reentry, or when setup() has not yet been called.
func end() -> void:
	_active = false
	_shown = false
	_point = Vector3.INF
	_pot_frame = Transform3D(Basis.IDENTITY, Vector3.INF)
	hide()
