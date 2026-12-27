extends Node3D
## Ask the renderer for the brook and weaving materials before their
## first shared draw. No water volume, hands, physics or story clock.
const SURFACE := preload("res://features/water/scripts/water_surface_mesh_builder.gd")
const WAVE := preload("res://features/water/shaders/water_surface.gdshader")
const LOOM := preload("res://features/hollow/moss/loom.gd")

func prepare() -> void:
	hide()
	var water := MeshInstance3D.new()
	var wave := ShaderMaterial.new()
	wave.shader = WAVE
	var face: Array[Dictionary] = [{"a": Vector3.ZERO, "b": Vector3.BACK * 0.1,
		"c": Vector3.RIGHT * 0.1, "normal": Vector3.UP}]
	water.mesh = SURFACE.build(face, Basis.IDENTITY, func(_position): return 1.0)
	water.material_override = wave
	add_child(water)
	var loom := LOOM.new()
	loom.oval(Vector3.ZERO, Vector3.ONE * 0.02, "df9b53", "fff1bb")
	loom.piece(self, "Fibre")
