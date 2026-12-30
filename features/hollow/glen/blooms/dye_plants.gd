extends Node3D
## Rooted dye plants with one detachable sprig. The caller owns gathering,
## inventory and regrowth. All transforms returned here are plant-local.

const ART := preload("res://features/hollow/glen/blooms/dye_botany.gd")
const SEASONS := [Vector3(1.00, 1.00, 0.96), Vector3(1.00, 0.99, 0.94),
	Vector3(1.05, 0.96, 0.89), Vector3(0.92, 0.97, 1.03)]

var _kind := ""
var _pick := 0.0
var _hour := 12.0
var _season := 0
var _rooted: MeshInstance3D
var _picked: MeshInstance3D
var _mat: ShaderMaterial


## Repeated setup is safe. Unknown kinds leave the current plant unchanged.
func setup(kind: String) -> void:
	if not ART.valid_kind(kind):
		return
	var meshes := ART.assets(kind)
	if _rooted == null:
		_mat = ART.material()
		_rooted = _piece("RootedGrowth")
		_picked = _piece("PickableSprig")
	_kind = kind
	_rooted.mesh = meshes.root as Mesh
	_picked.mesh = meshes.sprig as Mesh
	_apply()


func _piece(label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.material_override = _mat
	add_child(node)
	return node


## At one, the lifted sprig is no longer on the plant. A detached copy can be
## placed at sprig() to continue the same motion into the player's hand.
func present(pick_progress: float, hour: float, season: int) -> void:
	_pick = clampf(pick_progress, 0.0, 1.0) if is_finite(pick_progress) else 0.0
	_hour = fposmod(hour, 24.0) if is_finite(hour) else 12.0
	_season = clampi(season, 0, SEASONS.size() - 1)
	if _rooted != null:
		_apply()


func _apply() -> void:
	var lift := smoothstep(0.0, 1.0, _pick)
	var light_turn := 0.012 * sin((_hour - 6.0) * TAU / 24.0)
	var bend := Basis(Vector3.BACK, -0.16 * lift + light_turn) * Basis(Vector3.RIGHT, 0.12 * lift)
	_picked.transform = Transform3D(bend, ART.CUT + Vector3(0.025, 0.15, 0.045) * lift)
	_picked.visible = _pick < 1.0
	_mat.set_shader_parameter("season_tint", SEASONS[_season])


## The moving cut frame, in this plant's local coordinates.
func sprig() -> Transform3D:
	return _picked.transform if _picked != null else Transform3D(Basis.IDENTITY, ART.CUT)


## An unparented sprig with its origin at the cut. The caller owns this node.
## Assign its transform from sprig() when transferring it out of the plant.
func loose() -> Node3D:
	if _picked == null:
		return null
	var node := MeshInstance3D.new()
	node.name = "LooseSprig"
	node.mesh = _picked.mesh
	node.material_override = _mat
	return node
