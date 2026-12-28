@tool
class_name ChibiExpressionTransitionBaker
extends RefCounted
## The old face geometry bake was fitted to the retired runner and outfit rigs.
## Rooftop uses native blend shapes through HeroFace. Existing baked resources
## remain available for historical inspection, but cannot be regenerated here.

func bake(_scene_root: Node, _output_path: String = "") -> Error:
	push_error("Legacy face geometry baking is retired. Use HeroFace with the shared Chibi visual.")
	return ERR_UNAVAILABLE
