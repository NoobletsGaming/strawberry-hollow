extends RefCounted
## The crew's loads are separate from their hands so they can be set down.

const CREW := preload("res://features/act_opening/moving_crew.gd")
const KRAFT := Color("b78955")
const TAPE := Color("dfb879")
const INK := Color("745d42")

static func make(kind: int) -> Node3D:
	var prop := Node3D.new()
	prop.name = "BoxLoad" if kind == CREW.BOX else "BlanketLoad"
	var tool := CREW._tool()
	if kind == CREW.BOX:
		CREW._box(tool, Vector3.ZERO, Vector3(0.52, 0.37, 0.39), KRAFT)
		CREW._box(tool, Vector3(0, 0.188, 0), Vector3(0.055, 0.008, 0.39), TAPE)
		CREW._box(tool, Vector3(0, 0.14, 0.198), Vector3(0.055, 0.10, 0.008), TAPE)
		CREW._box(tool, Vector3(-0.14, 0.035, 0.198), Vector3(0.15, 0.088, 0.008), Color("ead4ad"))
		for i in 3:
			CREW._box(tool, Vector3(-0.14, 0.055 - i * 0.018, 0.204),
				Vector3(0.103 - i * 0.018, 0.005, 0.004), INK)
		# The same sunrise and carton mark appears on the crew's polos.
		CREW._emblem(tool, Vector3(0.115, -0.015, 0.198))
	else:
		# Folded padded moving blanket with bound, contrasting edges.
		for i in 3:
			var y := -0.10 + i * 0.085
			CREW._oval(tool, Vector3(0, y, 0), Vector3(0.285, 0.062, 0.210), Color("66818a"), 16, 7)
			CREW._oval(tool, Vector3(0, y - 0.027, 0.015),
				Vector3(0.274, 0.026, 0.203), Color("a2a99a"), 16, 6)
		for x in [-0.17, -0.085, 0.0, 0.085, 0.17]:
			CREW._box(tool, Vector3(x, 0.104, 0), Vector3(0.012, 0.007, 0.24), Color("a2a99a"))
	CREW._part(prop, tool)
	return prop
