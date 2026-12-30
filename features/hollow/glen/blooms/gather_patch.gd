extends Node3D
## Rooted gatherables. The caller owns the kind, state and regrowth value.
## All anchors are local to this node. No process callback or save state.

const ART := preload("res://features/hollow/glen/blooms/gather_craft.gd")

var _built := false
var _kind := ""
var _state := "intact"
var _growth := 1.0
var _target := 1.0
var _kick := 0.0
var _kick_time := 0.0
var _ground: MeshInstance3D
var _scar: MeshInstance3D
var _full: MeshInstance3D
var _young: MeshInstance3D


func setup(kind: String, variant := 0) -> void:
	if _built or not ART.valid_kind(kind):
		return
	var meshes: Dictionary = ART.patch(kind, variant)
	if meshes.is_empty():
		return
	_kind = kind
	_built = true
	_ground = _piece("Earth", meshes.ground)
	_scar = _piece("TurnedEarthAndRoots", meshes.scar)
	_full = _piece("MatureGrowth", meshes.full)
	_young = _piece("NewGrowth", meshes.young)
	_apply()


func present(state: String, regrowth := 1.0) -> void:
	if state not in ["intact", "picked", "regrowing"] or not is_finite(regrowth):
		return
	_state = state
	_target = 1.0 if state == "intact" else (0.0 if state == "picked" else clampf(regrowth, 0.0, 1.0))
	if not _built:
		_growth = _target


func respond(verb: String) -> void:
	if verb == "touch" or verb == "gather":
		_kick = 0.52 if verb == "touch" else 1.0
		_kick_time = 0.0


func advance(delta: float, _hour := 12.0) -> void:
	if not _built or not is_finite(delta) or delta < 0.0:
		return
	_growth = move_toward(_growth, _target, delta * 3.2)
	_kick_time += delta
	_kick = move_toward(_kick, 0.0, delta * 2.1)
	_apply()


func gather_anchor() -> Transform3D:
	var height := 0.14 if _kind == "leaves" else (0.072 if _kind == "bark" else 0.066)
	return Transform3D(Basis.IDENTITY, Vector3(0.0, height, 0.035))


func interaction_anchor() -> Vector3:
	return gather_anchor().origin


func camera_anchor() -> Transform3D:
	var eye := Vector3(0.72, 0.53, 0.94)
	var target := Vector3(0.0, 0.105, 0.0)
	return Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)


func _apply() -> void:
	if not _built:
		return
	# The new shoots appear before the mature canopy. Fallen bark returns as
	# a small fresh flake with lichen, rather than growing back as wood.
	var mature := smoothstep(0.30, 0.92, _growth)
	var young := smoothstep(0.0, 0.35, _growth) * (1.0 - smoothstep(0.65, 1.0, _growth))
	var scar := 1.0 - _growth
	_full.visible = mature > 0.001
	_young.visible = young > 0.001
	_scar.visible = scar > 0.025
	_full.scale = Vector3.ONE * maxf(0.001, mature * lerpf(0.68, 1.0, _growth))
	_young.scale = Vector3.ONE * maxf(0.001, young)
	_scar.scale = Vector3.ONE * maxf(0.001, 1.0 - 0.88 * _growth)
	var spring := sin(_kick_time * 15.0) * _kick
	_full.rotation.z = 0.065 * spring
	_young.rotation.z = 0.040 * spring


func _piece(title: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.material_override = ART.material()
	add_child(node)
	return node
