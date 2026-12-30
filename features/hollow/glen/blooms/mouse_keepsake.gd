extends Node3D
## A seed-case keepsake on its own little lined leaf pad. Place the root on a
## free shelf or tray. It can also be instanced in a hand using grip().

const ART := preload("res://features/hollow/glen/blooms/gift_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")

var _built := false
var _code := "0000"
var _pad: MeshInstance3D
var _seed: MeshInstance3D
var _down: MeshInstance3D


func setup(code := "0000") -> void:
	if _built:
		present(code)
		return
	_code = code if BOOK.valid(code) else "0000"
	_built = true
	_pad = _piece(self, "LinedLeafPad", ART.keepsake_base(_code))
	var shell := Node3D.new()
	shell.name = "MountedSeed"
	shell.transform = Transform3D(Basis(Vector3.BACK, -1.18), Vector3(-0.020, 0.022, 0.008))
	shell.scale = Vector3.ONE * 0.75
	add_child(shell)
	_seed = _piece(shell, "RibbedShell", ART.seed(_code))
	_down = _piece(shell, "SoftDown", ART.down(_code))
	_down.position = Vector3(0.0, 0.024, 0.0)
	var cup := _piece(self, "AcornCup", ART.marker())
	cup.position = Vector3(0.041, 0.009, -0.012)
	cup.rotation.y = 0.52
	cup.scale = Vector3.ONE * 0.49


func present(code: String) -> void:
	var line := code if BOOK.valid(code) else "0000"
	if line == _code:
		return
	_code = line
	if _built:
		_pad.mesh = ART.keepsake_base(_code)
		_seed.mesh = ART.seed(_code)
		_down.mesh = ART.down(_code)


func grip() -> Transform3D:
	# The grip is under the pad, clear of the seed and cap.
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.002, 0.0))


func _piece(parent: Node3D, title: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	parent.add_child(node)
	return node
