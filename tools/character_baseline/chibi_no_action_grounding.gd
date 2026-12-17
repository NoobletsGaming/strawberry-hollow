extends "res://features/character/chibi_action_grounding.gd"
## Diagnostic control that leaves the existing pose layers running.

func update(_state: ShCharacterSnapshot, _delta: float, _normal: Vector3, _point: Vector3,
		_slide_duration: float, _roll_duration: float) -> void:
	reset()
